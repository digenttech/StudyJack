import express from 'express';
import { prisma } from '../config/db.js';
import { asyncHandler } from '../utils/crudFactory.js';
import { getAprMarFyFromDate, getSessionContext, sessionDateFilter } from '../utils/sessionFilter.js';

const router = express.Router();

const GRADE_LEGEND = [
  { grade: 'S', hindi: 'अति उत्तम', min: 85, max: 100 },
  { grade: 'A', hindi: 'उत्तम', min: 75, max: 84 },
  { grade: 'B', hindi: 'अच्छा', min: 65, max: 74 },
  { grade: 'C', hindi: 'संतोषजनक', min: 55, max: 64 },
  { grade: 'D', hindi: 'उत्तीर्ण', min: 50, max: 54 },
  { grade: 'F', hindi: 'अनुत्तीर्ण', min: 0, max: 49 },
];

router.get('/course-wise', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const [courses, enquiries, studentFees, feeGroups] = await Promise.all([
    prisma.course.findMany({ where: { isActive: true }, select: { id: true, name: true }, orderBy: { name: 'asc' } }),
    prisma.enquiry.findMany({
      where: { isActive: true, ...sessionDateFilter(ctx, 'enquiryDate') },
      relationLoadStrategy: 'join',
      select: { isDead: true, courses: { select: { id: true } } },
    }),
    prisma.studentCourseFee.findMany({
      where: { student: { isActive: true, ...sessionDateFilter(ctx, 'admissionDate') } },
      relationLoadStrategy: 'join',
      select: { courseId: true, student: { select: { isDropped: true } } },
    }),
    prisma.feePayment.groupBy({ by: ['courseId'], where: sessionDateFilter(ctx, 'receivedDate'), _sum: { totalAmount: true } }),
  ]);

  const enqStats = new Map();
  for (const e of enquiries) {
    for (const ec of e.courses || []) {
      const s = enqStats.get(ec.id) || { total: 0, dead: 0, active: 0 };
      s.total += 1;
      if (e.isDead) s.dead += 1;
      else s.active += 1;
      enqStats.set(ec.id, s);
    }
  }

  const stuStats = new Map();
  for (const sf of studentFees) {
    const s = stuStats.get(sf.courseId) || { active: 0, drop: 0 };
    if (sf.student?.isDropped) s.drop += 1;
    else s.active += 1;
    stuStats.set(sf.courseId, s);
  }

  const feeByCourse = new Map(feeGroups.map((g) => [g.courseId, Number(g._sum.totalAmount || 0)]));

  const rows = courses.map((c) => {
    const eStat = enqStats.get(c.id) || { total: 0, dead: 0, active: 0 };
    const sStat = stuStats.get(c.id) || { active: 0, drop: 0 };
    return {
      courseId: c.id,
      courseName: c.name,
      totalEnquiry: eStat.total,
      deadEnquiry: eStat.dead,
      activeEnquiry: eStat.active,
      totalAdmission: sStat.active,
      totalDrop: sStat.drop,
      totalCollection: feeByCourse.get(c.id) || 0,
    };
  });
  res.json(rows);
}));

router.get('/month-wise', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  // When a specific FY session is active, report runs April -> March; when ALL, use requested calendar year
  let slots;
  let rangeStart;
  let rangeEnd;
  if (!ctx.isAll && ctx.startYear && ctx.endYear) {
    slots = [3, 4, 5, 6, 7, 8, 9, 10, 11, 0, 1, 2].map((mIdx) => ({
      mIdx,
      yr: mIdx >= 3 ? ctx.startYear : ctx.endYear,
    }));
    rangeStart = ctx.start;
    rangeEnd = ctx.end;
  } else {
    const calYear = Number(req.query.year || new Date().getFullYear());
    slots = Array.from({ length: 12 }, (_, mIdx) => ({ mIdx, yr: calYear }));
    rangeStart = new Date(Date.UTC(calYear, 0, 1, 0, 0, 0, 0));
    rangeEnd = new Date(Date.UTC(calYear, 11, 31, 23, 59, 59, 999));
  }

  const [enquiries, students, fees] = await Promise.all([
    prisma.enquiry.findMany({
      where: { isActive: true, enquiryDate: { gte: rangeStart, lte: rangeEnd } },
      select: { enquiryDate: true, isDead: true },
    }),
    prisma.student.findMany({
      where: { isActive: true, admissionDate: { gte: rangeStart, lte: rangeEnd } },
      select: { admissionDate: true, isDropped: true },
    }),
    prisma.feePayment.findMany({
      where: { receivedDate: { gte: rangeStart, lte: rangeEnd } },
      select: { receivedDate: true, feeType: true, totalAmount: true },
    }),
  ]);

  const rows = slots.map(({ mIdx, yr }, seq) => {
    const inMonth = (dt) => {
      if (!dt) return false;
      const d = new Date(dt);
      return d.getUTCFullYear() === yr && d.getUTCMonth() === mIdx;
    };
    const mEnq = enquiries.filter((e) => inMonth(e.enquiryDate));
    const mStu = students.filter((s) => inMonth(s.admissionDate));
    const mFee = fees.filter((f) => inMonth(f.receivedDate));
    return {
      monthNumber: seq + 1,
      monthName: `${MONTHS[mIdx]} ${yr}`,
      totalEnquiry: mEnq.length,
      deadEnquiry: mEnq.filter((e) => e.isDead).length,
      totalAdmission: mStu.filter((s) => !s.isDropped).length,
      totalDrop: mStu.filter((s) => s.isDropped).length,
      downPayment: mFee.filter((f) => f.feeType === 'DownPayment').reduce((s, f) => s + Number(f.totalAmount || 0), 0),
      installment: mFee.filter((f) => f.feeType === 'InstallmentAmount').reduce((s, f) => s + Number(f.totalAmount || 0), 0),
      otherFee: mFee.filter((f) => !['DownPayment', 'InstallmentAmount'].includes(f.feeType)).reduce((s, f) => s + Number(f.totalAmount || 0), 0),
      totalCollection: mFee.reduce((s, f) => s + Number(f.totalAmount || 0), 0),
    };
  });
  res.json(rows);
}));

router.get('/daily-collection', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const where = {};
  if (req.query.from && req.query.to) {
    where.receivedDate = {
      gte: new Date(req.query.from),
      lte: new Date(`${req.query.to}T23:59:59.999Z`),
    };
  } else {
    Object.assign(where, sessionDateFilter(ctx, 'receivedDate'));
  }
  const payments = await prisma.feePayment.findMany({
    where,
    select: { receiptNo: true, feeType: true, totalAmount: true, receivedDate: true },
    orderBy: { receivedDate: 'desc' },
  });
  const grouped = {};
  for (const p of payments) {
    const key = new Date(p.receivedDate).toISOString().slice(0, 10);
    if (!grouped[key]) grouped[key] = { date: key, count: 0, receiptFrom: p.receiptNo, receiptTo: p.receiptNo, downPayment: 0, installment: 0, examReg: 0, totalFee: 0 };
    grouped[key].count += 1;
    grouped[key].receiptFrom = p.receiptNo < grouped[key].receiptFrom ? p.receiptNo : grouped[key].receiptFrom;
    grouped[key].receiptTo = p.receiptNo > grouped[key].receiptTo ? p.receiptNo : grouped[key].receiptTo;
    if (p.feeType === 'DownPayment') grouped[key].downPayment += p.totalAmount;
    else if (p.feeType === 'InstallmentAmount' || p.feeType === 'Settlement') grouped[key].installment += p.totalAmount;
    else grouped[key].examReg += p.totalAmount;
    grouped[key].totalFee += p.totalAmount;
  }
  res.json(Object.values(grouped));
}));

router.get('/yearly-collection', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const payments = await prisma.feePayment.findMany({
    where: sessionDateFilter(ctx, 'receivedDate'),
    select: { receivedDate: true, amountPaid: true, taxAmount: true, totalAmount: true },
    orderBy: { receivedDate: 'desc' },
  });
  const grouped = {};
  for (const p of payments) {
    const key = getAprMarFyFromDate(p.receivedDate);
    if (!grouped[key]) grouped[key] = { session: key, transactions: 0, amountPaid: 0, taxAmount: 0, totalBusiness: 0 };
    grouped[key].transactions += 1;
    grouped[key].amountPaid += Number(p.amountPaid || 0);
    grouped[key].taxAmount += Number(p.taxAmount || 0);
    grouped[key].totalBusiness += Number(p.totalAmount || 0);
  }
  res.json(Object.values(grouped));
}));

router.get('/certificate/:studentCode', asyncHandler(async (req, res) => {
  const student = await prisma.student.findFirst({
    where: { studentCode: { equals: req.params.studentCode.trim(), mode: 'insensitive' } },
    relationLoadStrategy: 'join',
    include: {
      courseFees: { include: { course: { select: { id: true, name: true, fullName: true, duration: true, noOfSemester: true } } } },
      centre: { select: { id: true, name: true, branchCode: true, address: true } },
    },
  });
  if (!student) return res.status(404).json({ message: 'Student not found' });

  const details = await prisma.examDetail.findMany({
    where: { studentId: student.id },
    orderBy: { semester: 'asc' },
  });
  const primaryCourse = student.courseFees?.[0]?.course;
  const totalSem = Number(primaryCourse?.noOfSemester || 1);
  const avgPct = details.length ? Math.round(details.reduce((s, d) => s + Number(d.percentage || 0), 0) / Math.max(1, details.length)) : 75;
  const legend = GRADE_LEGEND.find((g) => avgPct >= g.min && avgPct <= g.max) || GRADE_LEGEND[GRADE_LEGEND.length - 1];

  res.json({
    studentCode: student.studentCode,
    studentName: student.name,
    fatherName: student.fatherName,
    motherName: student.motherName,
    branchCode: student.centre?.branchCode || 'OJD01',
    branchName: student.centre?.name || 'Head Office',
    courseFullName: primaryCourse?.fullName || primaryCourse?.name || 'Diploma Course',
    duration: primaryCourse?.duration || '1 Year',
    totalSemester: totalSem,
    module: details.map((d) => d.module).filter(Boolean).join(', ') || primaryCourse?.name || 'All Modules',
    examDate: details[details.length - 1]?.examDate || student.admissionDate,
    issueDate: new Date(),
    percentage: avgPct,
    grade: legend.grade,
    gradeInHindi: legend.hindi,
  });
}));

export default router;
