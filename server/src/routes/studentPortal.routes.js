import express from 'express';
import { prisma } from '../config/db.js';
import { env } from '../config/env.js';
import { asyncHandler } from '../utils/crudFactory.js';
import { formatApi } from '../utils/prismaFormat.js';
import { getOrSetCache } from '../utils/cache.js';
import { findEnquiryForUser, findStudentForUser, normalizeStudentLogin } from '../utils/studentPortalAuth.js';
import { formatCourseStructure, loadCourseStructure } from '../utils/courseStructure.js';
import { isRazorpayConfigured } from '../utils/razorpay.js';
import { buildEmiSchedule } from './fee.routes.js';
import { gradeFromPct, loadSchedulePaper, submitScheduleExam } from './examPlacement.routes.js';

const router = express.Router();

const CATALOG_COURSE_INCLUDE = {
  offerType: { select: { id: true, name: true } },
  modules: {
    select: { id: true, name: true, moduleNumber: true },
    orderBy: { moduleNumber: 'asc' },
  },
};

const getCachedCatalogCourses = () =>
  getOrSetCache('catalog:courses:light', 60_000, async () => {
    const rows = await prisma.course.findMany({
      where: { isActive: true },
      include: CATALOG_COURSE_INCLUDE,
      orderBy: [{ category: 'asc' }, { name: 'asc' }],
    });
    const formatted = await Promise.all(rows.map((c) => formatCourseStructure(c)));
    return formatted.map((c) => ({
      ...c,
      category: c.category || 'General',
    }));
  });

const requireStudent = asyncHandler(async (req, res, next) => {
  if (!req.user || req.user.roleType !== 'Student') {
    return res.status(403).json({ message: 'Student portal access is restricted to student accounts' });
  }
  const cacheKey = `student-auth:${req.user.id || req.user.studentId || req.user.loginName}`;
  const resolved = await getOrSetCache(cacheKey, 20_000, async () => {
    const student = await findStudentForUser(req.user);
    if (student) return { kind: 'student', student, enquiry: null };
    const enquiry = await findEnquiryForUser(req.user, {
      centre: { select: { id: true, name: true, branchCode: true, address: true, contact: true, email: true } },
      courses: { select: { id: true, name: true } },
    });
    return { kind: 'enquiry', student: null, enquiry };
  });

  if (resolved.kind === 'student' && resolved.student) {
    if (!resolved.student.isActive || resolved.student.isDropped) {
      return res.status(403).json({ message: 'Student account is inactive or dropped. Please contact branch office.' });
    }
    req.student = resolved.student;
    req.enquiry = null;
    return next();
  }
  const enquiry = resolved.enquiry;
  if (!enquiry || !enquiry.isActive || enquiry.isDead) {
    return res.status(403).json({ message: 'Account is inactive or dropped. Please contact branch office.' });
  }
  req.student = null;
  req.enquiry = enquiry;
  return next();
});

router.use(requireStudent);

router.get('/dashboard', asyncHandler(async (req, res) => {
  if (!req.student && req.enquiry) {
    const enq = req.enquiry;
    const catalogBase = await getCachedCatalogCourses();
    const catalogCourses = catalogBase.map((c) => ({ ...c, isEnrolled: false }));
    const courseCategories = Array.from(new Set(catalogCourses.map((c) => c.category || 'General')));

    return res.json({
      hasPurchasedCourse: false,
      student: {
        _id: null,
        enquiryId: enq.id,
        enquiryNo: enq.enquiryNo,
        studentCode: enq.enquiryNo,
        name: enq.name,
        fatherName: enq.fatherName || '',
        mobile: enq.mobile,
        email: enq.email || '',
        addressLine1: enq.address || '',
        session: enq.session,
        batchMode: enq.batchMode || 'Offline',
        centre: formatApi(enq.centre || null),
        interestedCourses: formatApi(enq.courses || []),
        admissionDate: enq.enquiryDate,
        isDropped: false,
        isEnquiryOnly: true,
        loginName: req.user?.loginName || enq.mobile,
      },
      feeSummary: {
        totalCourseFee: 0,
        totalDiscount: 0,
        totalActualFee: 0,
        totalFeePaid: 0,
        totalOutstanding: 0,
        downPaymentTotal: 0,
        downPaymentPaid: 0,
        examFeeTotal: 0,
        examFeePaid: 0,
        registrationFeeTotal: 0,
        registrationFeePaid: 0,
        totalInstallments: 0,
        installmentsPaidCount: 0,
        totalFeeAttempts: 0,
        paidPercent: 0,
      },
      courseSchedules: [],
      allCourses: catalogCourses,
      courseCategories,
      feePayments: [],
      paymentTransactions: [],
      razorpay: {
        configured: isRazorpayConfigured(),
        keyId: env.razorpay.keyId,
        currency: env.razorpay.currency || 'INR',
        mode: env.razorpay.keyId?.startsWith('rzp_test_') ? 'test' : 'live',
      },
      batches: [],
      attendance: {
        summary: { total: 0, present: 0, lab: 0, absent: 0, leave: 0, holiday: 0, notClass: 0, percentage: 0 },
        entries: [],
      },
      examSummary: { totalScheduled: 0, completedCount: 0, activeCount: 0, averagePct: 0 },
      examSchedules: [],
      examDetails: [],
      placements: [],
      interviewTrainings: [],
    });
  }

  const sid = req.student.id;
  const payload = await getOrSetCache(`student-dash:${sid}`, 15_000, async () => {
  const [
    student,
    batchEnrollments,
    attendanceEntries,
    feePayments,
    examSchedules,
    examDetails,
    placements,
    interviewTrainings,
    catalogBase,
    paymentTransactions,
  ] = await Promise.all([
    prisma.student.findUnique({
      where: { id: sid },
      include: {
        centre: { select: { id: true, name: true, branchCode: true, address: true, contact: true, email: true } },
        courseFees: {
          include: {
            course: {
              include: {
                modules: {
                  orderBy: { moduleNumber: 'asc' },
                  include: { syllabus: { select: { id: true, name: true } } },
                },
              },
            },
          },
        },
      },
    }),
    prisma.batchStudent.findMany({
      where: { studentId: sid, isActive: true },
      include: {
        course: { select: { id: true, name: true, fullName: true } },
        batch: {
          include: {
            batchDays: { select: { id: true, name: true } },
            timeSchedule: { select: { id: true, label: true, startTime: true, endTime: true } },
            classRoom: { select: { id: true, name: true } },
            faculty: { select: { id: true, name: true, mobile: true, backColor: true } },
            courses: { select: { id: true, name: true } },
            syllabusProgress: { orderBy: { date: 'desc' }, take: 15 },
          },
        },
      },
      orderBy: { createdAt: 'desc' },
    }),
    prisma.attendanceEntry.findMany({
      where: { studentId: sid },
      include: {
        attendance: {
          select: {
            id: true,
            date: true,
            dateKey: true,
            batch: { select: { id: true, name: true } },
          },
        },
      },
      take: 90,
    }),
    prisma.feePayment.findMany({
      where: { studentId: sid },
      include: {
        course: { select: { id: true, name: true, fullName: true } },
        centre: { select: { id: true, name: true, branchCode: true } },
      },
      orderBy: [{ receivedDate: 'desc' }, { createdAt: 'desc' }],
    }),
    prisma.examSchedule.findMany({
      where: { studentId: sid },
      include: {
        course: { select: { id: true, name: true, fullName: true } },
        centre: { select: { id: true, name: true } },
      },
      orderBy: [{ examDate: 'desc' }, { createdAt: 'desc' }],
    }),
    prisma.examDetail.findMany({
      where: { studentId: sid, isDropped: false },
      include: { course: { select: { id: true, name: true, fullName: true } } },
      orderBy: [{ semester: 'asc' }, { createdAt: 'desc' }],
    }),
    prisma.placement.findMany({
      where: { studentId: sid, isActive: true },
      include: { course: { select: { id: true, name: true } } },
      orderBy: { dateOfJoining: 'desc' },
    }),
    prisma.interviewTraining.findMany({
      where: { studentId: sid, isActive: true },
      include: { course: { select: { id: true, name: true } } },
      orderBy: { trainingDate: 'desc' },
    }),
    getCachedCatalogCourses(),
    prisma.paymentTransaction.findMany({
      where: { studentId: sid },
      include: {
        course: { select: { id: true, name: true } },
        feePayment: { select: { id: true, receiptNo: true, feeType: true, outstandingAfter: true } },
      },
      orderBy: { createdAt: 'desc' },
      take: 100,
    }),
  ]);

  if (!student) return null;

  const courseSchedules = (student.courseFees || []).map((cf) => ({
    ...formatApi(cf),
    courseName: cf.course?.name || 'Course',
    courseFullName: cf.course?.fullName || cf.course?.name || 'Course',
    category: cf.course?.category || 'General',
    thumbnailUrl: cf.course?.thumbnailUrl || '',
    duration: cf.course?.duration || '',
    noOfSemester: cf.course?.noOfSemester || 1,
    modules: formatApi(cf.course?.modules || []),
    emiSchedule: buildEmiSchedule(student, cf),
  }));

  const enrolledCourseIds = new Set(courseSchedules.map((cs) => cs.courseId));
  const catalogCourses = catalogBase.map((c) => ({
    ...c,
    isEnrolled: enrolledCourseIds.has(c._id),
  }));
  const courseCategories = Array.from(new Set(catalogCourses.map((c) => c.category || 'General')));

  const feeSummary = courseSchedules.reduce(
    (acc, cs) => {
      acc.totalCourseFee += Number(cs.courseFee || 0);
      acc.totalDiscount += Number(cs.discount || 0);
      acc.totalActualFee += Number(cs.actualFee || 0);
      acc.totalFeePaid += Number(cs.totalAmountPaid || 0);
      acc.totalOutstanding += Number(cs.outstandingAmt || 0);
      acc.downPaymentTotal += Number(cs.downPayment || 0);
      acc.downPaymentPaid += Number(cs.downPaymentPaid || 0);
      acc.examFeeTotal += Number(cs.examFee || 0);
      acc.examFeePaid += Number(cs.examFeePaid || 0);
      acc.registrationFeeTotal += Number(cs.registrationFee || 0);
      acc.registrationFeePaid += Number(cs.registrationFeePaid || 0);
      acc.totalInstallments += Number(cs.noOfInst || 0);
      acc.installmentsPaidCount += Number(cs.installmentsPaidCount || 0);
      return acc;
    },
    {
      totalCourseFee: 0,
      totalDiscount: 0,
      totalActualFee: 0,
      totalFeePaid: 0,
      totalOutstanding: 0,
      downPaymentTotal: 0,
      downPaymentPaid: 0,
      examFeeTotal: 0,
      examFeePaid: 0,
      registrationFeeTotal: 0,
      registrationFeePaid: 0,
      totalInstallments: 0,
      installmentsPaidCount: 0,
      totalFeeAttempts: feePayments.length,
    }
  );
  feeSummary.paidPercent = feeSummary.totalActualFee > 0
    ? Math.min(100, Math.round((feeSummary.totalFeePaid / feeSummary.totalActualFee) * 100))
    : 0;

  const attendanceCounts = attendanceEntries.reduce(
    (acc, entry) => {
      acc.total += 1;
      if (entry.status === 'Present') acc.present += 1;
      else if (entry.status === 'Lab') acc.lab += 1;
      else if (entry.status === 'Absent') acc.absent += 1;
      else if (entry.status === 'Leave') acc.leave += 1;
      else if (entry.status === 'Holiday') acc.holiday += 1;
      else if (entry.status === 'NotClass') acc.notClass += 1;
      return acc;
    },
    { total: 0, present: 0, lab: 0, absent: 0, leave: 0, holiday: 0, notClass: 0 }
  );
  const workingDays = attendanceCounts.present + attendanceCounts.lab + attendanceCounts.absent + attendanceCounts.leave;
  attendanceCounts.percentage = workingDays > 0
    ? Math.round(((attendanceCounts.present + attendanceCounts.lab) / workingDays) * 100)
    : 0;

  const formattedSchedules = examSchedules.map((s) => {
    const base = formatApi(s);
    const { password, ...safeSchedule } = base;
    return {
      ...safeSchedule,
      ...(s.isActive && !s.isCompleted ? { pin: password } : {}),
      grade: s.isCompleted ? gradeFromPct(s.percentage || 0) : '',
      statusLabel: s.isCompleted ? 'Completed' : s.isActive ? 'Active' : 'Scheduled',
    };
  });

  const completedExams = formattedSchedules.filter((s) => s.isCompleted);
  const activeExams = formattedSchedules.filter((s) => s.isActive && !s.isCompleted);
  const examSummary = {
    totalScheduled: formattedSchedules.length,
    completedCount: completedExams.length,
    activeCount: activeExams.length,
    averagePct: completedExams.length
      ? Math.round(completedExams.reduce((sum, x) => sum + Number(x.percentage || 0), 0) / completedExams.length)
      : 0,
  };

  const batches = batchEnrollments.map((be) => ({
    _id: be.id,
    enrollmentStatus: be.status,
    remark: be.remark,
    enrolledCourse: be.course?.name || '',
    batch: formatApi(be.batch),
  }));

  return {
    hasPurchasedCourse: courseSchedules.length > 0,
    student: {
      ...formatApi(student),
      isEnquiryOnly: false,
      loginName: normalizeStudentLogin(student.studentCode),
    },
    feeSummary,
    courseSchedules,
    allCourses: catalogCourses,
    courseCategories,
    feePayments: formatApi(feePayments),
    paymentTransactions: formatApi(paymentTransactions),
    razorpay: {
      configured: isRazorpayConfigured(),
      keyId: env.razorpay.keyId,
      currency: env.razorpay.currency || 'INR',
      mode: env.razorpay.keyId?.startsWith('rzp_test_') ? 'test' : 'live',
    },
    batches,
    attendance: {
      summary: attendanceCounts,
      entries: attendanceEntries
        .map((e) => ({
          _id: e.id,
          date: e.attendance?.date,
          dateKey: e.attendance?.dateKey,
          batchName: e.attendance?.batch?.name || '—',
          status: e.status,
          remark: e.remark || '',
        }))
        .sort((a, b) => new Date(b.date || 0) - new Date(a.date || 0)),
    },
    examSummary,
    examSchedules: formattedSchedules,
    examDetails: formatApi(examDetails),
    placements: formatApi(placements),
    interviewTrainings: formatApi(interviewTrainings),
  };
  });

  if (!payload) return res.status(404).json({ message: 'Student profile not found' });
  res.json(payload);
}));

router.get('/exam/:scheduleId', asyncHandler(async (req, res) => {
  if (!req.student) return res.status(404).json({ message: 'Scheduled exam not found' });
  const schedule = await prisma.examSchedule.findUnique({
    where: { id: req.params.scheduleId },
    select: { id: true, studentId: true, isActive: true, isCompleted: true },
  });
  if (!schedule || schedule.studentId !== req.student.id) {
    return res.status(404).json({ message: 'Scheduled exam not found' });
  }
  if (!schedule.isActive && !schedule.isCompleted) {
    return res.status(403).json({ message: 'This exam is not activated by your branch yet.' });
  }
  const payload = await loadSchedulePaper(schedule.id);
  res.json(payload);
}));

router.post('/exam/:scheduleId/submit', asyncHandler(async (req, res) => {
  if (!req.student) return res.status(404).json({ message: 'Scheduled exam not found' });
  const schedule = await prisma.examSchedule.findUnique({ where: { id: req.params.scheduleId } });
  if (!schedule || schedule.studentId !== req.student.id) {
    return res.status(404).json({ message: 'Scheduled exam not found' });
  }
  if (!schedule.isActive && !schedule.isCompleted) {
    return res.status(403).json({ message: 'This exam is not activated by your branch yet.' });
  }
  if (schedule.isCompleted) {
    return res.status(409).json({ message: 'Exam already submitted', schedule: formatApi(schedule) });
  }
  res.json(await submitScheduleExam(schedule, req.body.answers));
}));

// Student-Facing Complete Course Details endpoint (modules, topics, materials, lectures, faculty, fees)
router.get('/courses/:courseId', asyncHandler(async (req, res) => {
  const [structured, courseFeeRow, batchEnrollments] = await Promise.all([
    loadCourseStructure(req.params.courseId),
    req.student
      ? prisma.studentCourseFee.findFirst({
          where: { studentId: req.student.id, courseId: req.params.courseId },
        })
      : Promise.resolve(null),
    req.student
      ? prisma.batchStudent.findMany({
          where: { studentId: req.student.id, courseId: req.params.courseId, isActive: true },
          include: {
            batch: {
              include: {
                batchDays: { select: { name: true } },
                timeSchedule: { select: { label: true, startTime: true, endTime: true } },
                classRoom: { select: { name: true } },
                faculty: { select: { id: true, name: true, mobile: true } },
                syllabusProgress: { orderBy: { date: 'desc' }, take: 25 },
              },
            },
          },
        })
      : Promise.resolve([]),
  ]);

  if (!structured || (!structured.isActive && !courseFeeRow)) {
    return res.status(404).json({ message: 'Course not found' });
  }

  res.json({
    ...structured,
    isEnrolled: Boolean(courseFeeRow),
    enrollmentFee: courseFeeRow ? formatApi(courseFeeRow) : null,
    razorpayConfigured: isRazorpayConfigured(),
    enrolledBatches: batchEnrollments.map((be) => ({
      _id: be.id,
      status: be.status,
      batch: formatApi(be.batch),
    })),
  });
}));

export default router;

