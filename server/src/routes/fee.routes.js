import express from 'express';
import { prisma } from '../config/db.js';
import { asyncHandler, buildPaginatedResponse, parsePagination } from '../utils/crudFactory.js';
import { formatApi, toNum } from '../utils/prismaFormat.js';
import { invalidateCache } from '../utils/cache.js';
import { findStudentForUser } from '../utils/studentPortalAuth.js';
import { recordFeePaymentInTx } from '../utils/paymentRecorder.js';
import { getAprMarFyFromDate, getSessionContext, sessionDateFilter } from '../utils/sessionFilter.js';

const router = express.Router();
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

export const buildEmiSchedule = (student, courseFeeEntry) => {
  const count = Math.max(1, Number(courseFeeEntry.noOfInst || 1));
  const instAmt = Number(courseFeeEntry.installmentAmt || 0);
  const start = new Date(courseFeeEntry.instStartDate || student.admissionDate || Date.now());
  let remaining = Math.max(0, Number(courseFeeEntry.actualFee || 0) - Number(courseFeeEntry.downPayment || 0));
  const paidInstallments = Number(courseFeeEntry.installmentsPaidCount || 0);
  const isSettled = Number(courseFeeEntry.outstandingAmt || 0) <= 0;

  return Array.from({ length: count }, (_, idx) => {
    const dt = new Date(start);
    dt.setMonth(dt.getMonth() + idx + 1);
    const due = idx === count - 1 ? remaining : Math.min(instAmt || Math.round(remaining / (count - idx)), remaining);
    remaining = Math.max(0, remaining - due);
    return {
      emiNo: idx + 1,
      month: MONTHS[dt.getMonth()],
      year: dt.getFullYear(),
      instAmt: due,
      balanceAmt: remaining,
      status: isSettled || idx < paidInstallments ? 'Paid' : 'Pending',
    };
  });
};

router.get('/', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const where = { ...sessionDateFilter(ctx, 'receivedDate') };
  if (req.query.studentCode) where.studentCode = req.query.studentCode.trim();
  if (req.query.feeType) where.feeType = String(req.query.feeType);
  if (req.query.search) {
    const q = req.query.search.trim();
    where.OR = [
      { receiptNo: { contains: q, mode: 'insensitive' } },
      { studentCode: { contains: q, mode: 'insensitive' } },
      { studentName: { contains: q, mode: 'insensitive' } },
      { mobile: { contains: q, mode: 'insensitive' } },
    ];
  }
  const pg = parsePagination(req);
  const queryOpts = {
    where,
    relationLoadStrategy: 'join',
    include: {
      course: { select: { id: true, name: true } },
      centre: { select: { id: true, name: true, branchCode: true, address: true } },
    },
    orderBy: [{ receivedDate: 'desc' }, { createdAt: 'desc' }],
  };
  if (pg.paginated) {
    const [total, rows] = await Promise.all([
      prisma.feePayment.count({ where }),
      prisma.feePayment.findMany({ ...queryOpts, skip: pg.offset, take: pg.limit }),
    ]);
    return res.json(buildPaginatedResponse(rows, total, pg));
  }
  const rows = await prisma.feePayment.findMany({
    ...queryOpts,
    take: pg.hasLimit ? pg.limit : 200,
    ...(pg.hasLimit ? { skip: pg.offset } : {}),
  });
  res.json(formatApi(rows));
}));

router.get('/pending', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const search = (req.query.search || '').trim();
  const pg = parsePagination(req);
  const where = {
    outstandingAmt: { gt: 0 },
    student: {
      isActive: true,
      isDropped: false,
      ...sessionDateFilter(ctx, 'admissionDate'),
      ...(search
        ? {
            OR: [
              { name: { contains: search, mode: 'insensitive' } },
              { studentCode: { contains: search, mode: 'insensitive' } },
              { mobile: { contains: search, mode: 'insensitive' } },
            ],
          }
        : {}),
    },
  };
  const select = {
    courseId: true,
    actualFee: true,
    downPayment: true,
    downPaymentPaid: true,
    installmentAmt: true,
    noOfInst: true,
    totalAmountPaid: true,
    outstandingAmt: true,
    course: { select: { id: true, name: true, duration: true } },
    student: {
      select: {
        id: true,
        studentCode: true,
        name: true,
        fatherName: true,
        mobile: true,
        admissionDate: true,
        createdAt: true,
        centre: { select: { id: true, name: true, branchCode: true } },
      },
    },
  };
  const mapPending = (cf) => ({
    studentId: cf.student.id,
    studentCode: cf.student.studentCode,
    studentName: cf.student.name,
    fatherName: cf.student.fatherName,
    mobile: cf.student.mobile,
    centre: formatApi(cf.student.centre),
    admissionDate: cf.student.admissionDate,
    courseId: cf.course?.id || cf.courseId,
    courseName: cf.course?.name || 'Course',
    actualFee: cf.actualFee || 0,
    downPayment: cf.downPayment || 0,
    downPaymentPaid: cf.downPaymentPaid || 0,
    installmentAmt: cf.installmentAmt || 0,
    noOfInst: cf.noOfInst || 1,
    totalAmountPaid: cf.totalAmountPaid || 0,
    outstandingAmt: cf.outstandingAmt || 0,
  });

  if (pg.paginated) {
    const [total, feeEntries] = await Promise.all([
      prisma.studentCourseFee.count({ where }),
      prisma.studentCourseFee.findMany({
        where,
        relationLoadStrategy: 'join',
        select,
        orderBy: { student: { createdAt: 'desc' } },
        skip: pg.offset,
        take: pg.limit,
      }),
    ]);
    const valid = feeEntries.filter((cf) => cf.student);
    return res.json({
      items: valid.map(mapPending),
      total,
      limit: pg.limit,
      offset: pg.offset,
      hasMore: pg.offset + feeEntries.length < total,
    });
  }

  const feeEntries = await prisma.studentCourseFee.findMany({
    where,
    relationLoadStrategy: 'join',
    select,
    orderBy: { student: { createdAt: 'desc' } },
    ...(pg.hasLimit ? { skip: pg.offset, take: pg.limit } : {}),
  });
  res.json(feeEntries.filter((cf) => cf.student).map(mapPending));
}));

router.get('/fee-watch', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const [feeEntries, payments] = await Promise.all([
    prisma.studentCourseFee.findMany({
      where: { student: { isActive: true, isDropped: false, ...sessionDateFilter(ctx, 'admissionDate') } },
      relationLoadStrategy: 'join',
      select: {
        courseId: true,
        actualFee: true,
        downPayment: true,
        totalAmountPaid: true,
        outstandingAmt: true,
        course: { select: { id: true, name: true } },
        student: { select: { studentCode: true, name: true, mobile: true } },
      },
      orderBy: { student: { studentCode: 'asc' } },
    }),
    prisma.feePayment.findMany({
      where: { feeType: { in: ['InstallmentAmount', 'Settlement'] } },
      select: { studentCode: true, courseId: true, amountPaid: true },
      orderBy: { receivedDate: 'asc' },
    }),
  ]);

  const byKey = {};
  for (const p of payments) {
    const k = `${p.studentCode}_${p.courseId}`;
    (byKey[k] ||= []).push(p.amountPaid);
  }

  const rows = feeEntries.filter((cf) => cf.student).map((cf) => {
    const k = `${cf.student.studentCode}_${cf.courseId}`;
    const instPaid = byKey[k] || [];
    const row = {
      studentCode: cf.student.studentCode,
      studentName: cf.student.name,
      mobile: cf.student.mobile,
      courseName: cf.course?.name || 'Course',
      actualFee: cf.actualFee || 0,
      downPayment: cf.downPayment || 0,
      totalAmountPaid: cf.totalAmountPaid || 0,
      outstandingAmt: cf.outstandingAmt || 0,
    };
    for (let i = 1; i <= 18; i += 1) {
      row[`INS_${i}`] = instPaid[i - 1] || 0;
    }
    return row;
  });
  res.json(rows);
}));

router.get('/student/:code', asyncHandler(async (req, res) => {
  const student = await prisma.student.findFirst({
    where: { studentCode: { equals: req.params.code.trim(), mode: 'insensitive' } },
    relationLoadStrategy: 'join',
    include: {
      courseFees: {
        include: {
          course: {
            select: {
              id: true,
              name: true,
              fullName: true,
              noOfSemester: true,
              fee: true,
              discount: true,
              actualFee: true,
              admissionFee: true,
              noOfInstallment: true,
              examFee: true,
              registrationFee: true,
              modules: {
                where: { isActive: true },
                orderBy: [{ sortOrder: 'asc' }, { moduleNumber: 'asc' }],
                select: { id: true, name: true, code: true, moduleNumber: true },
              },
            },
          },
        },
      },
      centre: { select: { id: true, name: true, branchCode: true, address: true } },
      batchEnrollments: {
        include: {
          batch: {
            select: {
              id: true,
              name: true,
              status: true,
              batchDays: { select: { id: true, name: true } },
              timeSchedule: { select: { id: true, label: true } },
            },
          },
          course: { select: { id: true, name: true } },
        },
        orderBy: { createdAt: 'desc' },
      },
    },
  });
  if (!student) return res.status(404).json({ message: 'Student not found' });

  const courseSchedules = (student.courseFees || []).map((cf) => ({
    ...formatApi(cf),
    courseName: cf.course?.name || 'Course',
    emiSchedule: buildEmiSchedule(student, cf),
  }));

  const payments = await prisma.feePayment.findMany({
    where: { studentId: student.id },
    relationLoadStrategy: 'join',
    include: { course: { select: { id: true, name: true } } },
    orderBy: { receivedDate: 'desc' },
  });

  res.json({
    student: formatApi(student),
    courseSchedules,
    payments: formatApi(payments),
  });
}));

router.get('/receipt/:id', asyncHandler(async (req, res) => {
  const receipt = await prisma.feePayment.findUnique({
    where: { id: req.params.id },
    relationLoadStrategy: 'join',
    include: {
      student: { select: { id: true, name: true, fatherName: true, mobile: true, studentCode: true, addressLine1: true, city: true } },
      course: { select: { id: true, name: true, fullName: true } },
      centre: { select: { id: true, name: true, branchCode: true, address: true, contact: true } },
    },
  });
  if (!receipt) return res.status(404).json({ message: 'Receipt not found' });
  if (req.user?.roleType === 'Student') {
    const stu = await findStudentForUser(req.user);
    if (!stu || stu.id !== receipt.studentId) {
      return res.status(403).json({ message: 'Access denied to this fee receipt' });
    }
  }
  res.json(formatApi(receipt));
}));

router.post('/', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const result = await prisma.$transaction(
    async (tx) =>
      recordFeePaymentInTx(tx, {
        ...req.body,
        session: req.body.session || (!ctx.isAll ? ctx.key : getAprMarFyFromDate(req.body.receivedDate)),
        paymentMode: req.body.paymentMode || 'Cash',
        settlementStatus: req.body.settlementStatus || 'Settled',
        createdById: req.user?.id || null,
        createdByName: req.user?.name || 'Admin',
      }),
    { maxWait: 15000, timeout: 30000 }
  );

  invalidateCache('dashboard', 'student-portal', 'students');
  res.status(201).json(formatApi(result.feePayment));
}));

// Sync a student's course fee entry with the latest Course fee/discount (only when no payments exist or keeping paid intact)
router.patch('/student-course/:id/sync', asyncHandler(async (req, res) => {
  const cf = await prisma.studentCourseFee.findUnique({
    where: { id: req.params.id },
    include: { course: true },
  });
  if (!cf || !cf.course) return res.status(404).json({ message: 'Student course fee record not found' });

  const c = cf.course;
  const courseFee = toNum(c.fee, 0);
  const discount = toNum(c.discount, 0);
  const actualFee = Math.max(0, courseFee - discount);
  const downPayment = toNum(c.admissionFee, 0);
  const noOfInst = Math.max(1, Math.round(toNum(c.noOfInstallment, 1)));
  const remainingForEmi = Math.max(0, actualFee - downPayment);
  const outstandingAmt = Math.max(0, actualFee - toNum(cf.totalAmountPaid, 0));

  const updated = await prisma.studentCourseFee.update({
    where: { id: cf.id },
    data: {
      courseFee,
      discount,
      actualFee,
      downPayment,
      noOfInst,
      installmentAmt: Math.round(remainingForEmi / noOfInst),
      outstandingAmt,
      examFee: toNum(c.examFee, 0),
      registrationFee: toNum(c.registrationFee, 0),
    },
  });
  invalidateCache('dashboard', 'student-portal');
  res.json(formatApi(updated));
}));

export default router;
