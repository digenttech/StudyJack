import express from 'express';
import { prisma } from '../config/db.js';
import { env } from '../config/env.js';
import { asyncHandler, parsePagination } from '../utils/crudFactory.js';
import { formatApi, nextSeqSuffix, toDate, toNum } from '../utils/prismaFormat.js';
import { invalidateCache } from '../utils/cache.js';
import {
  buildUserSessionResponse,
  findEnquiryForUser,
  findStudentForUser,
  getStudentAllowedKeys,
} from '../utils/studentPortalAuth.js';
import {
  autoAssignStudentToBatchInTx,
  convertEnquiryToStudentInTx,
  normalizeBatchMode,
} from '../utils/batchAssignment.js';
import {
  createRazorpayOrder,
  fetchAndEnsureCapturedPayment,
  fetchRazorpaySettlements,
  isRazorpayConfigured,
  verifyRazorpaySignature,
} from '../utils/razorpay.js';
import { recordFeePaymentInTx } from '../utils/paymentRecorder.js';
import { buildBatchSettlementPdfBuffer, buildSingleSettlementPdfBuffer } from '../utils/settlementPdf.js';
import { evaluateCoupon } from '../utils/couponHelper.js';
import { getSessionContext } from '../utils/sessionFilter.js';

const router = express.Router();
const round2 = (n) => Math.round(Number(n || 0) * 100) / 100;

const TXN_INCLUDE = {
  course: { select: { id: true, name: true, fullName: true } },
  centre: { select: { id: true, name: true, branchCode: true, address: true } },
  feePayment: {
    select: {
      id: true,
      receiptNo: true,
      feeType: true,
      outstandingAfter: true,
      receivedDate: true,
    },
  },
};

const buildTxnFilter = async (req) => {
  const where = {};
  if (req.user?.roleType === 'Student') {
    const stu = await findStudentForUser(req.user);
    if (stu) {
      where.studentId = stu.id;
    } else {
      const enq = await findEnquiryForUser(req.user);
      if (!enq) {
        const err = new Error('Student or enquiry profile not found');
        err.statusCode = 403;
        throw err;
      }
      where.enquiryId = enq.id;
    }
  } else {
    if (req.query.studentId) where.studentId = String(req.query.studentId);
    if (req.query.studentCode) where.studentCode = { equals: req.query.studentCode.trim(), mode: 'insensitive' };
  }

  if (req.query.status) where.status = String(req.query.status);
  if (req.query.paymentMode) where.paymentMode = String(req.query.paymentMode);
  if (req.query.settlementStatus) where.settlementStatus = String(req.query.settlementStatus);

  if (req.query.from || req.query.to) {
    where.createdAt = {};
    if (req.query.from) where.createdAt.gte = new Date(req.query.from);         
    if (req.query.to) where.createdAt.lte = new Date(`${req.query.to}T23:59:59.999Z`);         
  } else if (req.user?.roleType !== 'Student') {         
    const ctx = getSessionContext(req);         
    if (ctx.start && ctx.end) {         
      where.OR = [         
        { paidAt: { gte: ctx.start, lte: ctx.end } },         
        { paidAt: null, createdAt: { gte: ctx.start, lte: ctx.end } },         
      ];         
    }         
  }         
         
  if (req.query.search) {         
    const q = req.query.search.trim();         
    const searchOr = [         
      { txnRef: { contains: q, mode: 'insensitive' } },         
      { receiptNo: { contains: q, mode: 'insensitive' } },         
      { transactionId: { contains: q, mode: 'insensitive' } },         
      { razorpayOrderId: { contains: q, mode: 'insensitive' } },         
      { razorpayPaymentId: { contains: q, mode: 'insensitive' } },         
      { settlementId: { contains: q, mode: 'insensitive' } },         
      { settlementUtr: { contains: q, mode: 'insensitive' } },         
      { studentCode: { contains: q, mode: 'insensitive' } },         
      { studentName: { contains: q, mode: 'insensitive' } },         
      { courseName: { contains: q, mode: 'insensitive' } },         
    ];         
    if (where.OR) {         
      where.AND = [...(where.AND || []), { OR: where.OR }, { OR: searchOr }];         
      delete where.OR;         
    } else {         
      where.OR = searchOr;         
    }         
  }         
  return where;         
};         

const summarizeTxns = (rows = []) =>
  rows.reduce(
    (acc, t) => {
      acc.totalCount += 1;
      if (t.status === 'Paid') {
        acc.paidCount += 1;
        const gross = Number(t.totalAmount || 0);
        const gwFee = Number(t.gatewayFee || 0);
        const gwTax = Number(t.gatewayTax || 0);
        const net = Number(t.settledAmount || Math.max(0, gross - gwFee - gwTax));
        acc.grossTotal = round2(acc.grossTotal + gross);
        acc.gatewayFeeTotal = round2(acc.gatewayFeeTotal + gwFee);
        acc.gatewayTaxTotal = round2(acc.gatewayTaxTotal + gwTax);
        acc.netSettledTotal = round2(acc.netSettledTotal + net);
        if (t.paymentMode === 'Razorpay') acc.onlineTotal = round2(acc.onlineTotal + gross);
        else acc.offlineTotal = round2(acc.offlineTotal + gross);
      } else if (t.status === 'Failed') {
        acc.failedCount += 1;
      }
      return acc;
    },
    {
      totalCount: 0,
      paidCount: 0,
      failedCount: 0,
      grossTotal: 0,
      gatewayFeeTotal: 0,
      gatewayTaxTotal: 0,
      netSettledTotal: 0,
      onlineTotal: 0,
      offlineTotal: 0,
    }
  );

// Public gateway config for logged-in users (keyId only, never secret)
router.get('/config', (_req, res) => {
  res.json({
    configured: isRazorpayConfigured(),
    keyId: env.razorpay.keyId,
    currency: env.razorpay.currency || 'INR',
    mode: env.razorpay.keyId?.startsWith('rzp_test_') ? 'test' : 'live',
  });
});

// List payment transaction history + settlement metrics
router.get('/', asyncHandler(async (req, res) => {
  const where = await buildTxnFilter(req);
  const pg = parsePagination(req);
  const rows = await prisma.paymentTransaction.findMany({
    where,
    relationLoadStrategy: 'join',
    include: TXN_INCLUDE,
    orderBy: { createdAt: 'desc' },
    skip: pg.offset,
    take: pg.hasLimit ? pg.limit : 300,
  });
  if (pg.paginated) {
    const total = await prisma.paymentTransaction.count({ where });
    return res.json({
      transactions: formatApi(rows),
      summary: summarizeTxns(rows),
      total,
      limit: pg.limit,
      offset: pg.offset,
      hasMore: pg.offset + rows.length < total,
    });
  }
  res.json({
    transactions: formatApi(rows),
    summary: summarizeTxns(rows),
  });
}));

// Download Batch Settlement Summary PDF
router.get('/settlement-pdf', asyncHandler(async (req, res) => {
  const where = await buildTxnFilter(req);
  if (!req.query.status) where.status = 'Paid';

  const rows = await prisma.paymentTransaction.findMany({
    where,
    relationLoadStrategy: 'join',
    include: TXN_INCLUDE,
    orderBy: { createdAt: 'desc' },
    take: 500,
  });

  const pdfBuffer = await buildBatchSettlementPdfBuffer({
    transactions: rows,
    filters: {
      from: req.query.from,
      to: req.query.to,
      paymentMode: req.query.paymentMode,
      settlementStatus: req.query.settlementStatus,
      studentCode: req.user?.roleType === 'Student' ? rows[0]?.studentCode : req.query.studentCode,
    },
    generatedBy: req.user?.name || 'Admin',
    title:
      req.user?.roleType === 'Student'
        ? 'STUDENT PAYMENT & SETTLEMENT STATEMENT'
        : 'FEE SETTLEMENT & TRANSACTION SUMMARY REPORT',
  });

  const stamp = new Date().toISOString().slice(0, 10);
  res.setHeader('Content-Type', 'application/pdf');
  res.setHeader('Content-Disposition', `attachment; filename="OJD-Settlement-Report-${stamp}.pdf"`);
  res.send(pdfBuffer);
}));

// Download Single Transaction / Receipt Settlement PDF (accepts PaymentTransaction.id or FeePayment.id)
router.get('/settlement-pdf/:id', asyncHandler(async (req, res) => {
  const lookupId = String(req.params.id);
  let txn = await prisma.paymentTransaction.findFirst({
    where: { OR: [{ id: lookupId }, { feePaymentId: lookupId }] },
    relationLoadStrategy: 'join',
    include: {
      centre: { select: { id: true, name: true, branchCode: true, address: true } },
      course: { select: { id: true, name: true, fullName: true } },
    },
  });

  let fp = await prisma.feePayment.findUnique({
    where: { id: txn?.feePaymentId || lookupId },
    relationLoadStrategy: 'join',
    include: {
      student: { select: { id: true, name: true, fatherName: true, mobile: true, studentCode: true } },
      course: { select: { id: true, name: true, fullName: true } },
      centre: { select: { id: true, name: true, branchCode: true, address: true } },
    },
  });

  if (!txn && !fp) {
    return res.status(404).json({ message: 'Payment or settlement record not found' });
  }

  if (req.user?.roleType === 'Student') {
    const stu = await findStudentForUser(req.user);
    const ownerStudentId = txn?.studentId || fp?.studentId;
    if (!stu || stu.id !== ownerStudentId) {
      return res.status(403).json({ message: 'Access denied to this settlement document' });
    }
  }

  const pdfBuffer = await buildSingleSettlementPdfBuffer({ transaction: txn, feePayment: fp });
  const fileRef = (fp?.receiptNo || txn?.receiptNo || txn?.txnRef || lookupId).replace(/[^A-Za-z0-9_-]/g, '');
  res.setHeader('Content-Type', 'application/pdf');
  res.setHeader('Content-Disposition', `attachment; filename="OJD-Settlement-${fileRef}.pdf"`);
  res.send(pdfBuffer);
}));

// Create Razorpay Order for either Student Course Purchase or Fee Payment (Student or Staff)
router.post('/razorpay/order', asyncHandler(async (req, res) => {
  if (!isRazorpayConfigured()) {
    return res.status(503).json({ message: 'Razorpay payment gateway is not configured on this server' });
  }

  const {
    purpose = 'FeePayment', // 'FeePayment' | 'CoursePurchase'
    studentId: bodyStudentId,
    studentCode: bodyStudentCode,
    courseId,
    plan = 'admission', // For CoursePurchase: 'admission' | 'full' | 'custom'
    feeType: requestedFeeType,
    amountPaid,
    cautionFee = 0,
    bookFee = 0,
    serviceTaxRate = 0,
    couponCode = '',
    session,
    semester,
    moduleName,
    examMonth,
    examYear,
    examCentre,
    batchMode: requestedBatchMode,
    remark = '',
  } = req.body;

  if (!courseId) return res.status(400).json({ message: 'Course selection is required' });

  let student = null;
  let enquiry = null;
  if (req.user?.roleType === 'Student') {
    student = await findStudentForUser(req.user, {
      courseFees: { include: { course: { select: { id: true, name: true } } } },
    });
    if (!student) {
      enquiry = await findEnquiryForUser(req.user);
    }
  } else if (bodyStudentId) {
    student = await prisma.student.findUnique({
      where: { id: String(bodyStudentId) },
      include: { courseFees: { include: { course: { select: { id: true, name: true } } } } },
    });
  } else if (bodyStudentCode) {
    student = await prisma.student.findFirst({
      where: { studentCode: { equals: String(bodyStudentCode).trim(), mode: 'insensitive' } },
      include: { courseFees: { include: { course: { select: { id: true, name: true } } } } },
    });
  }

  if (student && (!student.isActive || student.isDropped)) {
    return res.status(403).json({ message: 'Student account is inactive or dropped.' });
  }
  if (!student && (!enquiry || !enquiry.isActive || enquiry.isDead)) {
    return res.status(404).json({ message: 'Active student or enquiry profile not found' });
  }

  const course = await prisma.course.findUnique({ where: { id: String(courseId) } });
  if (!course) return res.status(404).json({ message: 'Course not found' });

  const existingCf = (student?.courseFees || []).find((cf) => cf.courseId === course.id);
  let resolvedPurpose = purpose === 'CoursePurchase' ? 'CoursePurchase' : 'FeePayment';
  if (!student && resolvedPurpose !== 'CoursePurchase') {
    return res.status(400).json({ message: 'Please purchase the course first to enroll.' });
  }
  const selectedBatchMode = normalizeBatchMode(requestedBatchMode || student?.batchMode || enquiry?.batchMode || 'Offline');
  let feeType = requestedFeeType || 'InstallmentAmount';
  let principalAmount = Number(amountPaid || 0);

  if (resolvedPurpose === 'CoursePurchase') {
    if (existingCf) {
      return res.status(400).json({
        message: 'You are already enrolled in this course. Pay pending dues from the Fees tab.',
      });
    }
    const courseActual = Math.max(0, toNum(course.actualFee, toNum(course.fee, 0) - toNum(course.discount, 0)));
    const admissionAmt = toNum(course.admissionFee, 0);
    if (plan === 'full' || admissionAmt <= 0 || admissionAmt >= courseActual) {
      feeType = 'Settlement';
      principalAmount = courseActual;
    } else if (plan === 'custom' && principalAmount >= admissionAmt && principalAmount <= courseActual) {
      feeType = principalAmount >= courseActual ? 'Settlement' : 'DownPayment';
    } else {
      feeType = 'DownPayment';
      principalAmount = admissionAmt;
    }

    if (principalAmount < 1) {
      return res.status(400).json({ message: 'This course is free (Rs. 0). Use Free Enrollment instead.' });
    }
  } else {
    if (!existingCf) {
      return res.status(400).json({ message: 'Course is not enrolled for this student yet.' });
    }
    if (!principalAmount || principalAmount < 1) {
      return res.status(400).json({ message: 'Payment amount must be at least Rs. 1' });
    }
  }

  const couponEval = await evaluateCoupon({
    code: couponCode,
    courseId: course.id,
    purpose: resolvedPurpose,
    baseAmount: principalAmount,
  });
  const finalPrincipal = couponEval.finalAmount;

  if (finalPrincipal < 1) {
    return res.status(400).json({
      message:
        resolvedPurpose === 'CoursePurchase'
          ? 'This coupon covers 100% of the payable amount! Use Free Enrollment instead.'
          : 'Minimum online Razorpay payment is Rs. 1 after coupon discount.',
    });
  }

  const caution = toNum(cautionFee, 0);
  const book = toNum(bookFee, 0);
  const taxRate = toNum(serviceTaxRate, 0);
  const taxAmount = round2((finalPrincipal * taxRate) / 100);
  const totalAmount = round2(finalPrincipal + caution + book + taxAmount);

  const nextNum = await nextSeqSuffix(prisma.paymentTransaction, 'txnRef', /(\d+)$/, 10000);
  const txnRef = `TXN-${String(nextNum).padStart(5, '0')}`;

  const payerCode = student?.studentCode || enquiry?.enquiryNo || 'ENQ';
  const payerName = student?.name || enquiry?.name || 'Student';
  const payerMobile = student?.mobile || enquiry?.mobile || '';
  const payerEmail = student?.email || enquiry?.email || '';
  const payerCentreId = student?.centreId || enquiry?.centreId || null;
  const payerSession = session || student?.session || enquiry?.session;

  const order = await createRazorpayOrder({
    amountInr: totalAmount,
    receipt: txnRef,
    notes: {
      txnRef,
      purpose: resolvedPurpose,
      ...(student?.id ? { studentId: student.id } : {}),
      ...(enquiry?.id ? { enquiryId: enquiry.id } : {}),
      studentCode: payerCode,
      courseId: course.id,
      courseName: course.name,
      batchMode: selectedBatchMode,
      feeType,
      couponCode: couponEval.couponCode,
    },
  });

  const txn = await prisma.paymentTransaction.create({
    data: {
      txnRef,
      purpose: resolvedPurpose,
      studentId: student?.id || null,
      enquiryId: enquiry?.id || student?.enquiryId || null,
      studentCode: payerCode,
      studentName: payerName,
      mobile: payerMobile,
      courseId: course.id,
      courseName: course.name,
      centreId: payerCentreId,
      feeType,
      amount: finalPrincipal,
      cautionFee: caution,
      bookFee: book,
      taxAmount,
      couponCode: couponEval.couponCode,
      couponDiscount: couponEval.couponDiscount,
      totalAmount,
      currency: env.razorpay.currency || 'INR',
      paymentMode: 'Razorpay',
      razorpayOrderId: order.id,
      status: 'Created',
      settlementStatus: 'Pending',
      notes: {
        plan,
        batchMode: selectedBatchMode,
        enquiryId: enquiry?.id || student?.enquiryId || null,
        originalAmount: principalAmount,
        serviceTaxRate: taxRate,
        session: payerSession,
        semester: semester ? Math.round(Number(semester)) : null,
        moduleName: moduleName || '',
        examMonth: examMonth || '',
        examYear: examYear ? Math.round(Number(examYear)) : null,
        examCentre: examCentre || '',
        remark: remark || (resolvedPurpose === 'CoursePurchase' ? `Online Course Purchase (${selectedBatchMode} · ${plan})` : 'Online Fee Payment'),
      },
      createdById: req.user?.id || null,
      createdByName: req.user?.name || payerName,
    },
  });

  res.status(201).json({
    keyId: env.razorpay.keyId,
    currency: order.currency || env.razorpay.currency || 'INR',
    order,
    transaction: formatApi(txn),
    prefill: {
      name: payerName,
      email: payerEmail,
      contact: payerMobile,
    },
  });
}));

// Verify Razorpay Signature + Capture/Confirm + Record Fee Receipt & History atomically
router.post('/razorpay/verify', asyncHandler(async (req, res) => {
  const { transactionId, razorpay_order_id, razorpay_payment_id, razorpay_signature } = req.body;
  if (!razorpay_order_id || !razorpay_payment_id || !razorpay_signature) {
    return res.status(400).json({ message: 'Incomplete Razorpay payment verification payload' });
  }

  const txn = await prisma.paymentTransaction.findFirst({
    where: transactionId
      ? { OR: [{ id: String(transactionId) }, { razorpayOrderId: String(razorpay_order_id) }] }
      : { razorpayOrderId: String(razorpay_order_id) },
  });
  if (!txn) return res.status(404).json({ message: 'Payment order transaction not found' });

  if (req.user?.roleType === 'Student') {
    const stu = await findStudentForUser(req.user);
    const enq = stu ? null : await findEnquiryForUser(req.user);
    const ownsAsStudent = Boolean(stu && txn.studentId && stu.id === txn.studentId);
    const ownsAsEnquiry = Boolean(enq && txn.enquiryId && enq.id === txn.enquiryId);
    if (!ownsAsStudent && !ownsAsEnquiry) {
      return res.status(403).json({ message: 'Access denied to verify this payment' });
    }
  }

  // Idempotent return if already verified and recorded
  if (txn.status === 'Paid' && txn.feePaymentId) {
    const existingFp = await prisma.feePayment.findUnique({ where: { id: txn.feePaymentId } });
    return res.json({
      verified: true,
      alreadyRecorded: true,
      transaction: formatApi(txn),
      feePayment: formatApi(existingFp),
    });
  }

  const orderIdToCheck = txn.razorpayOrderId || razorpay_order_id;
  const sigValid = verifyRazorpaySignature({
    orderId: orderIdToCheck,
    paymentId: razorpay_payment_id,
    signature: razorpay_signature,
  });

  if (!sigValid) {
    await prisma.paymentTransaction.update({
      where: { id: txn.id },
      data: { status: 'Failed', failureReason: 'Invalid Razorpay signature' },
    });
    return res.status(400).json({ message: 'Payment signature verification failed' });
  }

  const rzpPayment = await fetchAndEnsureCapturedPayment(razorpay_payment_id, txn.totalAmount);
  if (rzpPayment.orderId && rzpPayment.orderId !== orderIdToCheck) {
    return res.status(400).json({ message: 'Order ID mismatch during Razorpay payment verification' });
  }
  if (!['captured', 'authorized'].includes(rzpPayment.status)) {
    await prisma.paymentTransaction.update({
      where: { id: txn.id },
      data: { status: 'Failed', failureReason: `Gateway status: ${rzpPayment.status}` },
    });
    return res.status(400).json({ message: `Payment was not captured (status: ${rzpPayment.status})` });
  }

  const meta = (txn.notes && typeof txn.notes === 'object') ? txn.notes : {};
  const isSettledNow = Boolean(rzpPayment.settlementId);
  const methodDesc = [rzpPayment.method, rzpPayment.vpa || (rzpPayment.cardLast4 ? `****${rzpPayment.cardLast4}` : rzpPayment.bank)]
    .filter(Boolean)
    .join(' · ');

  const result = await prisma.$transaction(
    async (tx) => {
      let targetStudent = null;
      const desiredMode = meta.batchMode ? normalizeBatchMode(meta.batchMode) : null;

      if (txn.studentId) {
        targetStudent = await tx.student.findUnique({
          where: { id: txn.studentId },
          include: { courseFees: { select: { id: true } } },
        });
        if (targetStudent && txn.purpose === 'CoursePurchase' && desiredMode && targetStudent.courseFees.length === 0 && targetStudent.batchMode !== desiredMode) {
          targetStudent = await tx.student.update({
            where: { id: targetStudent.id },
            data: { batchMode: desiredMode },
          });
        }
      } else if (txn.enquiryId || meta.enquiryId) {
        const enq = await tx.enquiry.findUnique({ where: { id: String(txn.enquiryId || meta.enquiryId) } });
        if (!enq) {
          const err = new Error('Associated enquiry record not found');
          err.statusCode = 404;
          throw err;
        }
        targetStudent = await convertEnquiryToStudentInTx(tx, {
          enquiry: enq,
          batchMode: desiredMode || enq.batchMode,
          centreId: enq.centreId || null,
          createdById: req.user?.id || txn.createdById || null,
        });
      }

      if (!targetStudent) {
        const err = new Error('Student profile not found for payment verification');
        err.statusCode = 404;
        throw err;
      }

      const recorded = await recordFeePaymentInTx(tx, {
        studentId: targetStudent.id,
        courseId: txn.courseId,
        purpose: txn.purpose,
        feeType: txn.feeType,
        amountPaid: txn.amount,
        cautionFee: txn.cautionFee,
        bookFee: txn.bookFee,
        serviceTaxRate: meta.serviceTaxRate || 0,
        couponCode: txn.couponCode || '',
        couponDiscount: txn.couponDiscount || 0,
        receivedDate: new Date(),
        session: meta.session || targetStudent.session,
        semester: meta.semester,
        moduleName: meta.moduleName,
        examMonth: meta.examMonth,
        examYear: meta.examYear,
        examCentre: meta.examCentre,
        remark: [meta.remark, methodDesc ? `Razorpay (${methodDesc})` : 'Razorpay Online'].filter(Boolean).join(' · '),
        paymentMode: 'Razorpay',
        transactionId: rzpPayment.id,
        razorpayOrderId: orderIdToCheck,
        razorpayPaymentId: rzpPayment.id,
        razorpaySignature: razorpay_signature,
        gatewayMethod: rzpPayment.method,
        paymentStatus: 'Captured',
        gatewayFee: rzpPayment.gatewayFee,
        gatewayTax: rzpPayment.gatewayTax,
        settlementId: rzpPayment.settlementId || '',
        settlementUtr: rzpPayment.acquirerRef || '',
        settlementStatus: isSettledNow ? 'Settled' : 'Processed',
        settledAt: isSettledNow ? new Date() : null,
        existingTxnId: txn.id,
        createdById: req.user?.id || txn.createdById || null,
        createdByName: req.user?.name || targetStudent.name,
      });

      let batchAssignment = null;
      if (txn.purpose === 'CoursePurchase') {
        batchAssignment = await autoAssignStudentToBatchInTx(tx, {
          student: targetStudent,
          courseId: txn.courseId,
          batchMode: desiredMode || targetStudent.batchMode,
          createdById: req.user?.id || txn.createdById || null,
        });
      }

      return { ...recorded, student: targetStudent, batchAssignment };
    },
    { maxWait: 15000, timeout: 30000 }
  );

  let authSession = null;
  if (req.user?.roleType === 'Student' && req.user?.id) {
    const [freshUser, allowedKeys] = await Promise.all([
      prisma.user.findUnique({
        where: { id: String(req.user.id) },
        include: { centre: { select: { id: true, name: true, branchCode: true } } },
      }),
      getStudentAllowedKeys('Student'),
    ]);
    if (freshUser) {
      authSession = buildUserSessionResponse({
        user: freshUser,
        studentRecord: result.student,
        enquiryRecord: null,
        session: meta.session || result.student.session,
        allowedKeys,
      });
    }
  }

  invalidateCache('dashboard', 'student-portal', 'students', 'enquiries', 'onlineEnquiries', 'batches', 'lookups');
  res.json({
    verified: true,
    transaction: formatApi(result.transaction),
    feePayment: formatApi(result.feePayment),
    studentCourseFee: formatApi(result.studentCourseFee),
    student: formatApi(result.student),
    assignedBatch: result.batchAssignment?.batchEnrollment ? formatApi(result.batchAssignment.batchEnrollment) : null,
    ...(authSession ? { token: authSession.token, user: authSession.user } : {}),
  });
}));

// Mark abandoned/failed Razorpay checkout attempt without touching balances
router.post('/razorpay/fail', asyncHandler(async (req, res) => {
  const { transactionId, razorpay_order_id, razorpay_payment_id, reason = 'Payment cancelled or failed' } = req.body;
  const txn = await prisma.paymentTransaction.findFirst({
    where: transactionId
      ? { id: String(transactionId) }
      : razorpay_order_id
        ? { razorpayOrderId: String(razorpay_order_id) }
        : { id: '__none__' },
  });
  if (!txn) return res.status(404).json({ message: 'Transaction not found' });

  if (req.user?.roleType === 'Student') {
    const stu = await findStudentForUser(req.user);
    const enq = stu ? null : await findEnquiryForUser(req.user);
    const ownsAsStudent = Boolean(stu && txn.studentId && stu.id === txn.studentId);
    const ownsAsEnquiry = Boolean(enq && txn.enquiryId && enq.id === txn.enquiryId);
    if (!ownsAsStudent && !ownsAsEnquiry) return res.status(403).json({ message: 'Access denied' });
  }

  if (txn.status === 'Paid') return res.json(formatApi(txn));

  const updated = await prisma.paymentTransaction.update({
    where: { id: txn.id },
    data: {
      status: 'Failed',
      razorpayPaymentId: String(razorpay_payment_id || txn.razorpayPaymentId || ''),
      transactionId: String(razorpay_payment_id || txn.transactionId || ''),
      failureReason: String(reason).slice(0, 300),
      settlementStatus: 'Failed',
    },
  });
  res.json(formatApi(updated));
}));

// Free (Rs. 0 or 100%-coupon) Course Self-Enrollment for Students / Registered Enquiries
router.post('/enroll-free', asyncHandler(async (req, res) => {
  const { courseId, couponCode = '', plan = 'admission', batchMode: requestedBatchMode } = req.body;
  if (!courseId) return res.status(400).json({ message: 'Course ID is required' });

  let student = await findStudentForUser(req.user, { courseFees: true });
  const enquiry = student ? null : await findEnquiryForUser(req.user);
  if (!student && !enquiry) return res.status(403).json({ message: 'Student account required' });

  const course = await prisma.course.findUnique({ where: { id: String(courseId) } });
  if (!course || !course.isActive) return res.status(404).json({ message: 'Course not found' });

  if (student && (student.courseFees || []).some((cf) => cf.courseId === course.id)) {
    return res.status(400).json({ message: 'You are already enrolled in this course.' });
  }

  const courseActual = Math.max(0, toNum(course.actualFee, toNum(course.fee, 0) - toNum(course.discount, 0)));
  const admissionAmt = toNum(course.admissionFee, 0);
  const basePayable = plan === 'admission' && admissionAmt > 0 && admissionAmt < courseActual ? admissionAmt : courseActual;

  const couponEval = await evaluateCoupon({
    code: couponCode,
    courseId: course.id,
    purpose: 'CoursePurchase',
    baseAmount: basePayable,
  });

  if (couponEval.finalAmount > 0) {
    return res.status(400).json({ message: 'This course requires online fee payment via Razorpay.' });
  }

  const selectedBatchMode = normalizeBatchMode(requestedBatchMode || student?.batchMode || enquiry?.batchMode || 'Offline');

  const result = await prisma.$transaction(
    async (tx) => {
      let targetStudent = student;
      if (!targetStudent && enquiry) {
        targetStudent = await convertEnquiryToStudentInTx(tx, {
          enquiry,
          batchMode: selectedBatchMode,
          centreId: enquiry.centreId || null,
          createdById: req.user?.id || null,
        });
      } else if (targetStudent && requestedBatchMode && (targetStudent.courseFees || []).length === 0 && targetStudent.batchMode !== selectedBatchMode) {
        targetStudent = await tx.student.update({
          where: { id: targetStudent.id },
          data: { batchMode: selectedBatchMode },
        });
      }

      const recorded = await recordFeePaymentInTx(tx, {
        studentId: targetStudent.id,
        courseId: course.id,
        purpose: 'CoursePurchase',
        feeType: plan === 'admission' && admissionAmt > 0 && admissionAmt < courseActual ? 'DownPayment' : 'Settlement',
        amountPaid: 0,
        couponCode: couponEval.couponCode,
        couponDiscount: couponEval.couponDiscount,
        paymentMode: couponEval.couponCode ? 'Coupon' : 'Free',
        transactionId: couponEval.couponCode ? `COUPON-${couponEval.couponCode}` : `FREE-${Date.now()}`,
        settlementStatus: 'Settled',
        remark: couponEval.couponCode
          ? `100% covered by coupon ${couponEval.couponCode} (${selectedBatchMode} Batch)`
          : `Free course self-enrollment (${selectedBatchMode} Batch)`,
        createdById: req.user?.id || null,
        createdByName: req.user?.name || targetStudent.name,
      });

      const batchAssignment = await autoAssignStudentToBatchInTx(tx, {
        student: targetStudent,
        courseId: course.id,
        batchMode: selectedBatchMode,
        createdById: req.user?.id || null,
      });

      return { ...recorded, student: targetStudent, batchAssignment };
    },
    { maxWait: 15000, timeout: 30000 }
  );

  let authSession = null;
  if (req.user?.roleType === 'Student' && req.user?.id) {
    const [freshUser, allowedKeys] = await Promise.all([
      prisma.user.findUnique({
        where: { id: String(req.user.id) },
        include: { centre: { select: { id: true, name: true, branchCode: true } } },
      }),
      getStudentAllowedKeys('Student'),
    ]);
    if (freshUser) {
      authSession = buildUserSessionResponse({
        user: freshUser,
        studentRecord: result.student,
        enquiryRecord: null,
        session: result.student.session,
        allowedKeys,
      });
    }
  }

  invalidateCache('dashboard', 'student-portal', 'students', 'enquiries', 'onlineEnquiries', 'batches', 'lookups');
  res.status(201).json({
    enrolled: true,
    feePayment: formatApi(result.feePayment),
    transaction: formatApi(result.transaction),
    studentCourseFee: formatApi(result.studentCourseFee),
    student: formatApi(result.student),
    assignedBatch: result.batchAssignment?.batchEnrollment ? formatApi(result.batchAssignment.batchEnrollment) : null,
    ...(authSession ? { token: authSession.token, user: authSession.user } : {}),
  });
}));

// Staff/Admin: Add a Payment / Course Purchase / Manual Transaction with Transaction ID & Settlement Info
router.post('/manual', asyncHandler(async (req, res) => {
  if (req.user?.roleType === 'Student') {
    return res.status(403).json({ message: 'Only staff/admin can add offline or manual settlement records' });
  }
  const result = await prisma.$transaction(
    async (tx) =>
      recordFeePaymentInTx(tx, {
        ...req.body,
        createdById: req.user?.id || null,
        createdByName: req.user?.name || 'Admin',
      }),
    { maxWait: 15000, timeout: 30000 }
  );
  invalidateCache('dashboard', 'student-portal', 'students');
  res.status(201).json({
    feePayment: formatApi(result.feePayment),
    transaction: formatApi(result.transaction),
    studentCourseFee: formatApi(result.studentCourseFee),
  });
}));

// Staff/Admin: Update / Add Settlement UTR, Status, Gateway Fee on any existing transaction
router.patch('/:id/settlement', asyncHandler(async (req, res) => {
  if (req.user?.roleType === 'Student') {
    return res.status(403).json({ message: 'Only staff/admin can update settlement details' });
  }
  const txn = await prisma.paymentTransaction.findUnique({ where: { id: req.params.id } });
  if (!txn) return res.status(404).json({ message: 'Transaction not found' });

  const {
    settlementStatus = txn.settlementStatus,
    settlementId = txn.settlementId,
    settlementUtr = txn.settlementUtr,
    settledAt = req.body.settlementStatus === 'Settled' ? txn.settledAt || new Date() : txn.settledAt,
    gatewayFee = txn.gatewayFee,
    gatewayTax = txn.gatewayTax,
    transactionId = txn.transactionId,
  } = req.body;

  const gwFee = round2(gatewayFee);
  const gwTax = round2(gatewayTax);
  const settledAmount = round2(Math.max(0, Number(txn.totalAmount || 0) - gwFee - gwTax));
  const parsedSettledAt = settledAt ? toDate(settledAt, null) : null;

  const updated = await prisma.$transaction(async (tx) => {
    const uTxn = await tx.paymentTransaction.update({
      where: { id: txn.id },
      data: {
        transactionId: String(transactionId || ''),
        gatewayFee: gwFee,
        gatewayTax: gwTax,
        settledAmount,
        settlementId: String(settlementId || ''),
        settlementUtr: String(settlementUtr || ''),
        settlementStatus: String(settlementStatus || 'Settled'),
        settledAt: parsedSettledAt,
      },
      include: TXN_INCLUDE,
    });
    if (txn.feePaymentId) {
      await tx.feePayment.update({
        where: { id: txn.feePaymentId },
        data: {
          transactionId: String(transactionId || ''),
          gatewayFee: gwFee,
          gatewayTax: gwTax,
          settledAmount,
          settlementId: String(settlementId || ''),
          settlementUtr: String(settlementUtr || ''),
          settlementStatus: String(settlementStatus || 'Settled'),
          settledAt: parsedSettledAt,
        },
      });
    }
    return uTxn;
  });

  invalidateCache('dashboard', 'student-portal');
  res.json(formatApi(updated));
}));

// Staff/Admin: Sync Settlements directly from Razorpay API
router.post('/razorpay/sync-settlements', asyncHandler(async (req, res) => {
  if (req.user?.roleType === 'Student') {
    return res.status(403).json({ message: 'Access denied' });
  }
  if (!isRazorpayConfigured()) {
    return res.status(503).json({ message: 'Razorpay credentials not configured' });
  }

  const { settlements, payments } = await fetchRazorpaySettlements({ count: 30 });
  const stlById = new Map(settlements.map((s) => [s.id, s]));
  let updatedCount = 0;

  for (const p of payments) {
    if (!p.id) continue;
    const matched = await prisma.paymentTransaction.findFirst({
      where: { OR: [{ razorpayPaymentId: p.id }, { transactionId: p.id }] },
    });
    if (!matched) continue;

    const gwFee = round2((p.fee || 0) / 100);
    const gwTax = round2((p.tax || 0) / 100);
    const settledAmt = round2(Math.max(0, Number(matched.totalAmount || 0) - gwFee - gwTax));
    const stl = p.settlement_id ? stlById.get(p.settlement_id) : null;
    const settlementStatus = stl?.status === 'processed' ? 'Settled' : p.settlement_id ? 'Settled' : matched.settlementStatus;
    const settledAt = stl?.created_at ? new Date(stl.created_at * 1000) : matched.settledAt;

    await prisma.$transaction(async (tx) => {
      await tx.paymentTransaction.update({
        where: { id: matched.id },
        data: {
          gatewayFee: gwFee,
          gatewayTax: gwTax,
          settledAmount: settledAmt,
          settlementId: p.settlement_id || matched.settlementId,
          settlementUtr: stl?.utr || matched.settlementUtr,
          settlementStatus,
          settledAt,
        },
      });
      if (matched.feePaymentId) {
        await tx.feePayment.update({
          where: { id: matched.feePaymentId },
          data: {
            gatewayFee: gwFee,
            gatewayTax: gwTax,
            settledAmount: settledAmt,
            settlementId: p.settlement_id || matched.settlementId,
            settlementUtr: stl?.utr || matched.settlementUtr,
            settlementStatus,
            settledAt,
          },
        });
      }
    });
    updatedCount += 1;
  }

  res.json({
    synced: true,
    checkedSettlements: settlements.length,
    checkedPayments: payments.length,
    updatedCount,
    settlements: settlements.map((s) => ({
      id: s.id,
      amount: round2((s.amount || 0) / 100),
      fees: round2((s.fees || 0) / 100),
      tax: round2((s.tax || 0) / 100),
      utr: s.utr || '',
      status: s.status || '',
      createdAt: s.created_at ? new Date(s.created_at * 1000) : null,
    })),
  });
}));

export default router;
