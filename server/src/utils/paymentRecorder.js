import { mapCourseCategoryToDb, nextSeqSuffix, toDate, toNum } from './prismaFormat.js';

const round2 = (n) => Math.round(Number(n || 0) * 100) / 100;

export const recordFeePaymentInTx = async (tx, input) => {
  const {
    studentId,
    courseId,
    purpose = 'FeePayment',
    feeType = 'InstallmentAmount',
    amountPaid,
    cautionFee = 0,
    bookFee = 0,
    serviceTaxRate = 0,
    cess1Rate = 0,
    cess2Rate = 0,
    couponCode = '',
    couponDiscount = 0,
    receivedDate,
    session,
    semester,
    moduleName,
    moduleNo,
    examMonth,
    examYear,
    examCentre,
    remark = '',
    paymentMode = 'Cash',
    transactionId = '',
    razorpayOrderId = '',
    razorpayPaymentId = '',
    razorpaySignature = '',
    gatewayMethod = '',
    paymentStatus = 'Paid',
    gatewayFee = 0,
    gatewayTax = 0,
    settlementId = '',
    settlementUtr = '',
    settlementStatus = 'Settled',
    settledAt = null,
    existingTxnId = null,
    createdById = null,
    createdByName = 'Admin',
  } = input;

  const amount = Number(amountPaid);
  if (!studentId || !courseId || !feeType || Number.isNaN(amount) || amount < 0) {
    const err = new Error('Student, course, fee type, and valid amount are required');
    err.statusCode = 400;
    throw err;
  }
  if (amount === 0 && purpose !== 'CoursePurchase') {
    const err = new Error('Positive payment amount is required');
    err.statusCode = 400;
    throw err;
  }

  const student = await tx.student.findUnique({
    where: { id: String(studentId) },
    include: { courseFees: { include: { course: { select: { id: true, name: true } } } } },
  });
  if (!student) {
    const err = new Error('Student not found');
    err.statusCode = 404;
    throw err;
  }

  let cf = student.courseFees.find((c) => c.courseId === String(courseId));
  let courseName = cf?.course?.name || '';
  const extraCouponDisc = round2(Math.max(0, toNum(couponDiscount, 0)));
  let createdNewCourseEnrollment = false;

  if (!cf) {
    if (purpose !== 'CoursePurchase') {
      const err = new Error('Course not linked to selected student');
      err.statusCode = 400;
      throw err;
    }

    const course = await tx.course.findUnique({ where: { id: String(courseId) } });
    if (!course) {
      const err = new Error('Course not found');
      err.statusCode = 404;
      throw err;
    }
    courseName = course.name;
    const courseFee = toNum(course.fee, 0);
    const baseCourseDiscount = toNum(course.discount, 0);
    const discount = Math.min(courseFee, baseCourseDiscount + extraCouponDisc);
    const actualFee = Math.max(0, courseFee - discount);
    const downPayment = Math.min(actualFee, Math.max(0, toNum(course.admissionFee, 0) - extraCouponDisc));
    const noOfInst = Math.max(1, Math.round(toNum(course.noOfInstallment, 1)));
    const remainingForEmi = Math.max(0, actualFee - downPayment);
    const installmentAmt = Math.round(remainingForEmi / noOfInst);
    createdNewCourseEnrollment = true;

    cf = await tx.studentCourseFee.create({
      data: {
        studentId: student.id,
        courseId: course.id,
        courseFee,
        discount,
        actualFee,
        downPayment,
        downPaymentPaid: 0,
        noOfInst,
        installmentAmt,
        installmentsPaidCount: 0,
        totalAmountPaid: 0,
        outstandingAmt: actualFee,
        examFee: toNum(course.examFee, 0),
        examFeePaid: 0,
        registrationFee: toNum(course.registrationFee, 0),
        registrationFeePaid: 0,
        isFeeScheduled: true,
        instStartDate: new Date(),
      },
      include: { course: { select: { id: true, name: true } } },
    });
  }

  const isTuitionFee = ['DownPayment', 'InstallmentAmount', 'Settlement'].includes(feeType);
  // On subsequent FeePayment, apply coupon discount onto student's effective discount/actualFee without distorting real cash paid
  let updatedCourseFee = cf.courseFee;
  let updatedDiscount = cf.discount;
  let updatedActualFee = cf.actualFee;
  if (!createdNewCourseEnrollment && extraCouponDisc > 0 && isTuitionFee) {
    updatedDiscount = Math.min(cf.courseFee, cf.discount + extraCouponDisc);
    updatedActualFee = Math.max(0, updatedCourseFee - updatedDiscount);
  }

  const downPaymentPaid = feeType === 'DownPayment' ? cf.downPaymentPaid + amount : cf.downPaymentPaid;
  const examFeePaid = feeType === 'ExamFee' ? cf.examFeePaid + amount : cf.examFeePaid;
  const registrationFeePaid = feeType === 'Registration' ? cf.registrationFeePaid + amount : cf.registrationFeePaid;
  // Keep totalAmountPaid aligned with real cash/Razorpay Tuition payments
  const totalAmountPaid = isTuitionFee ? cf.totalAmountPaid + amount : cf.totalAmountPaid;
  const outstandingAmt = Math.max(0, updatedActualFee - totalAmountPaid);

  let installmentsPaidCount = cf.installmentsPaidCount;
  if (feeType === 'InstallmentAmount') {
    installmentsPaidCount = Math.min(Math.max(1, cf.noOfInst || 1), (cf.installmentsPaidCount || 0) + 1);
  }
  if (isTuitionFee && outstandingAmt <= 0) {
    installmentsPaidCount = Math.max(1, cf.noOfInst || 1);
  }

  const updatedCf = await tx.studentCourseFee.update({
    where: { id: cf.id },
    data: {
      discount: updatedDiscount,
      actualFee: updatedActualFee,
      downPaymentPaid,
      examFeePaid,
      registrationFeePaid,
      installmentsPaidCount,
      outstandingAmt,
      totalAmountPaid,
    },
  });

  const caution = toNum(cautionFee, 0);
  const book = toNum(bookFee, 0);
  const taxPct = toNum(serviceTaxRate, 0) + toNum(cess1Rate, 0) + toNum(cess2Rate, 0);
  const taxAmount = round2((amount * taxPct) / 100);
  const totalAmount = round2(amount + caution + book + taxAmount);

  const gwFee = round2(gatewayFee);
  const gwTax = round2(gatewayTax);
  const settledAmount = round2(Math.max(0, totalAmount - gwFee - gwTax));
  const paidDate = toDate(receivedDate, new Date()) || new Date();

  const nextReceiptNum = await nextSeqSuffix(tx.feePayment, 'receiptNo', /(\d+)$/, 10000);
  const receiptNo = `REC-${String(nextReceiptNum).padStart(5, '0')}`;
  const finalTxnId = String(transactionId || razorpayPaymentId || receiptNo).trim();

  const createdPayment = await tx.feePayment.create({
    data: {
      receiptNo,
      studentId: student.id,
      studentCode: student.studentCode,
      studentName: student.name,
      mobile: student.mobile,
      courseId: cf.courseId,
      courseName,
      centreId: student.centreId || null,
      feeType,
      amountPaid: amount,
      cautionFee: caution,
      bookFee: book,
      serviceTaxRate: toNum(serviceTaxRate, 0),
      cess1Rate: toNum(cess1Rate, 0),
      cess2Rate: toNum(cess2Rate, 0),
      taxAmount,
      couponCode: String(couponCode || ''),
      couponDiscount: extraCouponDisc,
      totalAmount,
      outstandingAfter: outstandingAmt,
      receivedDate: paidDate,
      session: session || student.session,
      semester: semester ? Math.round(Number(semester)) : null,
      moduleName: moduleName || '',
      moduleNo: moduleNo ? Math.round(Number(moduleNo)) : null,
      examMonth: examMonth || '',
      examYear: examYear ? Math.round(Number(examYear)) : null,
      examCentre: examCentre || '',
      remark: remark || '',
      paymentMode: String(paymentMode || 'Cash'),
      transactionId: finalTxnId,
      razorpayOrderId: String(razorpayOrderId || ''),
      razorpayPaymentId: String(razorpayPaymentId || ''),
      razorpaySignature: String(razorpaySignature || ''),
      gatewayMethod: String(gatewayMethod || ''),
      paymentStatus: String(paymentStatus || 'Paid'),
      gatewayFee: gwFee,
      gatewayTax: gwTax,
      settledAmount,
      settlementId: String(settlementId || ''),
      settlementUtr: String(settlementUtr || ''),
      settlementStatus: String(settlementStatus || 'Settled'),
      settledAt: settledAt || (settlementStatus === 'Settled' ? paidDate : null),
      createdById,
      createdByName,
    },
    include: {
      course: { select: { id: true, name: true, fullName: true } },
      centre: { select: { id: true, name: true, branchCode: true, address: true } },
    },
  });

  if (feeType === 'ExamFee') {
    const cname = (courseName || '').toLowerCase();
    const rawCat = cname.includes('ccc') ? 'CCC' : cname.includes('o level') ? 'O Level' : 'Other';
    await tx.examDetail.create({
      data: {
        studentId: student.id,
        studentCode: student.studentCode,
        studentName: student.name,
        courseId: cf.courseId,
        courseName,
        courseCategory: mapCourseCategoryToDb(rawCat),
        centreId: student.centreId || null,
        semester: Math.round(toNum(semester, 1)),
        module: moduleName || '',
        moduleNo: moduleNo ? Math.round(Number(moduleNo)) : null,
        examMonth: examMonth || '',
        examYear: examYear ? Math.round(Number(examYear)) : null,
        examCentre: examCentre || student.examCentre || '',
        cccRegNo: student.cccRegNo || '',
        oLevelRegNo: student.oLevelRegNo || '',
        feeReceiptId: createdPayment.id,
      },
    });
  }

  if (couponCode) {
    await tx.coupon.updateMany({
      where: { code: String(couponCode).trim().toUpperCase() },
      data: { usedCount: { increment: 1 } },
    });
  }

  let txnRecord;
  if (existingTxnId) {
    txnRecord = await tx.paymentTransaction.update({
      where: { id: existingTxnId },
      data: {
        studentId: student.id,
        studentCode: student.studentCode,
        studentName: student.name,
        mobile: student.mobile,
        centreId: student.centreId || null,
        feePaymentId: createdPayment.id,
        receiptNo,
        couponCode: String(couponCode || ''),
        couponDiscount: extraCouponDisc,
        status: 'Paid',
        paymentMode: String(paymentMode || 'Razorpay'),
        gatewayMethod: String(gatewayMethod || ''),
        transactionId: finalTxnId,
        razorpayOrderId: String(razorpayOrderId || ''),
        razorpayPaymentId: String(razorpayPaymentId || ''),
        gatewayFee: gwFee,
        gatewayTax: gwTax,
        settledAmount,
        settlementId: String(settlementId || ''),
        settlementUtr: String(settlementUtr || ''),
        settlementStatus: String(settlementStatus || 'Processed'),
        settledAt: settledAt || null,
        paidAt: paidDate,
      },
    });
  } else {
    const nextTxnNum = await nextSeqSuffix(tx.paymentTransaction, 'txnRef', /(\d+)$/, 10000);
    const txnRef = `TXN-${String(nextTxnNum).padStart(5, '0')}`;
    txnRecord = await tx.paymentTransaction.create({
      data: {
        txnRef,
        purpose,
        studentId: student.id,
        studentCode: student.studentCode,
        studentName: student.name,
        mobile: student.mobile,
        courseId: cf.courseId,
        courseName,
        centreId: student.centreId || null,
        feeType,
        feePaymentId: createdPayment.id,
        receiptNo,
        amount,
        cautionFee: caution,
        bookFee: book,
        taxAmount,
        couponCode: String(couponCode || ''),
        couponDiscount: extraCouponDisc,
        totalAmount,
        currency: 'INR',
        paymentMode: String(paymentMode || 'Cash'),
        gatewayMethod: String(gatewayMethod || ''),
        transactionId: finalTxnId,
        razorpayOrderId: String(razorpayOrderId || ''),
        razorpayPaymentId: String(razorpayPaymentId || ''),
        status: 'Paid',
        gatewayFee: gwFee,
        gatewayTax: gwTax,
        settledAmount,
        settlementId: String(settlementId || ''),
        settlementUtr: String(settlementUtr || ''),
        settlementStatus: String(settlementStatus || 'Settled'),
        settledAt: settledAt || (settlementStatus === 'Settled' ? paidDate : null),
        notes: remark ? { remark } : undefined,
        paidAt: paidDate,
        createdById,
        createdByName,
      },
    });
  }

  return {
    feePayment: createdPayment,
    transaction: txnRecord,
    studentCourseFee: updatedCf,
  };
};

