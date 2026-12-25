import express from 'express';
import { prisma } from '../config/db.js';
import { createCrudRouter, asyncHandler } from '../utils/crudFactory.js';
import { assignFk, formatApi, mapCourseCategoryToDb, pickFields, toDate, toNum } from '../utils/prismaFormat.js';
import { invalidateCache } from '../utils/cache.js';
import { getSessionContext, sessionDateFilter } from '../utils/sessionFilter.js';

const getFacultyCourseIds = async (userId) => {
  const uid = String(userId || '');
  if (!uid) return [];
  const courses = await prisma.course.findMany({
    select: { id: true, leadFacultyId: true, modules: { select: { facultyId: true } } },
  });
  return courses
    .filter(
      (c) =>
        String(c.leadFacultyId || '') === uid ||
        (c.modules || []).some((m) => String(m.facultyId || '') === uid)
    )
    .map((c) => c.id);
};

export const centreRouter = createCrudRouter(prisma.centre, {
  searchFields: ['name', 'branchCode', 'ownerName', 'contact'],
  orderBy: { name: 'asc' },
  cachePrefix: 'centres',
  invalidateKeys: ['auth:ctx'],
  mapInput: (body) => pickFields(body, ['name', 'branchCode', 'ownerName', 'address', 'contact', 'email', 'isActive']),
});

export const questionRouter = createCrudRouter(prisma.question, {
  searchFields: ['text', 'option1', 'option2', 'option3', 'option4'],
  include: {
    application: { select: { id: true, name: true } },
    course: { select: { id: true, name: true } },
  },
  buildFilter: async (req) => {
    const f = {};
    if (req.user?.roleType === 'Faculty') {
      const allowed = await getFacultyCourseIds(req.user.id);
      if (req.query.course) {
        f.courseId = allowed.includes(String(req.query.course)) ? String(req.query.course) : '__none__';
      } else {
        f.courseId = { in: allowed.length ? allowed : ['__none__'] };
      }
    } else if (req.query.course) {
      f.courseId = String(req.query.course);
    }
    if (req.query.application) f.applicationId = String(req.query.application);
    if (req.query.semester) f.semester = Number(req.query.semester);
    return f;
  },
  beforeSave: async (data, req, _isNew, existing) => {
    if (req.user?.roleType === 'Faculty') {
      const allowed = await getFacultyCourseIds(req.user.id);
      const targetCourseId = data.courseId ?? existing?.courseId;
      if (!targetCourseId || !allowed.includes(String(targetCourseId))) {
        const err = new Error('You can only create or edit questions for your allotted courses.');
        err.statusCode = 403;
        throw err;
      }
    }
    return data;
  },
  mapInput: (body) => {
    const data = pickFields(body, ['text', 'option1', 'option2', 'option3', 'option4', 'isActive']);
    if (body.correctOption !== undefined) data.correctOption = Math.round(toNum(body.correctOption, 1));
    if (body.marks !== undefined) data.marks = Math.round(toNum(body.marks, 1));
    if (body.semester !== undefined) data.semester = Math.round(toNum(body.semester, 1));
    assignFk(data, body, 'application');
    assignFk(data, body, 'course');
    return data;
  },
});

export const gradeFromPct = (pct) => {
  if (pct >= 85) return 'S';
  if (pct >= 75) return 'A';
  if (pct >= 65) return 'B';
  if (pct >= 55) return 'C';
  if (pct >= 50) return 'D';
  return 'F';
};

export const examScheduleRouter = express.Router();

examScheduleRouter.get('/eligible', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  let courseFilter = req.query.course ? { courseId: String(req.query.course) } : {};
  if (req.user?.roleType === 'Faculty') {
    const allowed = await getFacultyCourseIds(req.user.id);
    if (req.query.course) {
      courseFilter = { courseId: allowed.includes(String(req.query.course)) ? String(req.query.course) : '__none__' };
    } else {
      courseFilter = { courseId: { in: allowed.length ? allowed : ['__none__'] } };
    }
  }
  const courseFees = await prisma.studentCourseFee.findMany({
    where: {
      ...courseFilter,
      ...(req.query.category ? { course: { category: String(req.query.category) } } : {}),
      student: { isActive: true, isDropped: false, ...sessionDateFilter(ctx, 'admissionDate') },
    },
    relationLoadStrategy: 'join',
    select: {
      courseId: true,
      examFeePaid: true,
      student: {
        select: { id: true, studentCode: true, name: true, mobile: true, centreId: true },
      },
      course: {
        select: { id: true, name: true, category: true, noOfSemester: true },
      },
    },
    orderBy: [{ course: { name: 'asc' } }, { student: { studentCode: 'asc' } }],
  });
  const rows = courseFees.map((cf) => ({
    student: cf.student.id,
    studentCode: cf.student.studentCode,
    studentName: cf.student.name,
    mobile: cf.student.mobile,
    centre: cf.student.centreId,
    course: cf.courseId,
    courseName: cf.course?.name || '',
    courseCategory: cf.course?.category || 'General',
    maxSemester: cf.course?.noOfSemester || 1,
    examFeePaid: cf.examFeePaid || 0,
  }));
  res.json(rows);
}));

examScheduleRouter.post('/bulk-schedule', asyncHandler(async (req, res) => {
  const {
    filterMode = 'course',
    courseId = '',
    category = '',
    studentIds = [],
    semester = 1,
    examDate,
    examTime = '10:00 AM',
    pinMode = 'unique',
    sharedPin = '',
    isActive = true,
    skipAlreadyScheduled = true,
  } = req.body;

  if (filterMode === 'course' && !courseId) {
    return res.status(400).json({ message: 'Please select a course (e.g. ADCA)' });
  }
  if (filterMode === 'category' && !category) {
    return res.status(400).json({ message: 'Please select a course category' });
  }
  if (pinMode === 'shared' && !String(sharedPin || '').trim()) {
    return res.status(400).json({ message: 'Please enter a shared Exam PIN' });
  }

  let courseWhere =
    filterMode === 'course'
      ? { courseId: String(courseId) }
      : { course: { category: String(category), isActive: true } };

  if (req.user?.roleType === 'Faculty') {
    const allowed = await getFacultyCourseIds(req.user.id);
    if (filterMode === 'course') {
      if (!allowed.includes(String(courseId))) {
        return res.status(403).json({ message: 'You can only schedule exams for your allotted courses.' });
      }
    } else {
      courseWhere = {
        ...courseWhere,
        courseId: { in: allowed.length ? allowed : ['__none__'] },
      };
    }
  }

  const ctx = getSessionContext(req);
  const enrolled = await prisma.studentCourseFee.findMany({
    where: {
      ...courseWhere,
      student: {
        isActive: true,
        isDropped: false,
        ...sessionDateFilter(ctx, 'admissionDate'),
        ...(Array.isArray(studentIds) && studentIds.length ? { id: { in: studentIds.map(String) } } : {}),
      },
    },
    relationLoadStrategy: 'join',
    select: {
      courseId: true,
      student: {
        select: { id: true, studentCode: true, name: true, mobile: true, centreId: true },
      },
      course: {
        select: { id: true, name: true, category: true },
      },
    },
    orderBy: [{ course: { name: 'asc' } }, { student: { studentCode: 'asc' } }],
  });

  if (!enrolled.length) {
    return res.status(400).json({ message: 'No active enrolled students found for the selected course or category.' });
  }

  const semNum = Math.max(1, Math.round(toNum(semester, 1)));
  const parsedDate = toDate(examDate, new Date()) || new Date();
  const dayStart = new Date(parsedDate);
  dayStart.setUTCHours(0, 0, 0, 0);
  const dayEnd = new Date(parsedDate);
  dayEnd.setUTCHours(23, 59, 59, 999);

  let existingPending = [];
  if (skipAlreadyScheduled) {
    existingPending = await prisma.examSchedule.findMany({
      where: {
        courseId: { in: Array.from(new Set(enrolled.map((e) => e.courseId))) },
        semester: semNum,
        isCompleted: false,
        examDate: { gte: dayStart, lte: dayEnd },
      },
      select: { studentId: true, courseId: true },
    });
  }
  const existingSet = new Set(existingPending.map((e) => `${e.studentId}_${e.courseId}`));

  const toCreate = enrolled.filter((row) => !existingSet.has(`${row.student.id}_${row.courseId}`));
  const skippedCount = enrolled.length - toCreate.length;

  const createdRows = await prisma.$transaction(
    toCreate.map((item) => {
      const pin =
        pinMode === 'shared'
          ? String(sharedPin).trim()
          : String(Math.floor(100000 + Math.random() * 900000));
      return prisma.examSchedule.create({
        data: {
          studentId: item.student.id,
          studentCode: item.student.studentCode,
          studentName: item.student.name,
          mobile: item.student.mobile,
          centreId: item.student.centreId || null,
          courseId: item.courseId,
          courseName: item.course?.name || '',
          semester: semNum,
          examDate: parsedDate,
          examTime: String(examTime || '10:00 AM'),
          password: pin,
          isActive: Boolean(isActive),
          createdById: req.user?.id || null,
        },
        include: {
          course: { select: { id: true, name: true, category: true } },
        },
      });
    })
  );

  const courseIds = Array.from(new Set(enrolled.map((e) => e.courseId)));
  const questionCount = await prisma.question.count({
    where: { courseId: { in: courseIds }, semester: semNum, isActive: true },
  });

  invalidateCache('exams', 'candidate-portal', 'student-portal', 'dashboard');

  res.status(201).json({
    createdCount: createdRows.length,
    skippedCount,
    questionCount,
    credentials: createdRows.map((row) => ({
      _id: row.id,
      studentCode: row.studentCode,
      studentName: row.studentName,
      mobile: row.mobile,
      courseName: row.courseName,
      courseCategory: row.course?.category || 'General',
      semester: row.semester,
      examDate: row.examDate,
      examTime: row.examTime,
      examPin: row.password,
      isActive: row.isActive,
    })),
  });
}));

examScheduleRouter.use('/', createCrudRouter(prisma.examSchedule, {
  searchFields: ['studentCode', 'studentName', 'courseName', 'mobile'],
  include: {
    course: { select: { id: true, name: true, category: true } },
    centre: { select: { id: true, name: true } },
  },
  orderBy: [{ examDate: 'desc' }, { createdAt: 'desc' }],
  trackAudit: 'create',
  invalidateKeys: ['candidate-portal', 'student-portal'],
  buildFilter: async (req) => {
    const f = { ...sessionDateFilter(getSessionContext(req), 'examDate') };
    if (req.user?.roleType === 'Faculty') {
      const allowed = await getFacultyCourseIds(req.user.id);
      f.courseId = { in: allowed.length ? allowed : ['__none__'] };
    }
    return f;
  },
  beforeSave: async (data, req, _isNew, existing) => {
    if (req.user?.roleType === 'Faculty') {
      const allowed = await getFacultyCourseIds(req.user.id);
      const targetCourseId = data.courseId ?? existing?.courseId;
      if (!targetCourseId || !allowed.includes(String(targetCourseId))) {
        const err = new Error('You can only create or edit exams for your allotted courses.');
        err.statusCode = 403;
        throw err;
      }
    }
    return data;
  },
  mapInput: (body, _req, isNew) => {
    const data = pickFields(body, [
      'studentCode',
      'studentName',
      'mobile',
      'courseName',
      'examTime',
      'password',
      'isActive',
      'isCompleted',
      'attendance',
    ]);
    assignFk(data, body, 'student');
    assignFk(data, body, 'course');
    assignFk(data, body, 'centre');
    assignFk(data, body, 'feeReceipt');
    if (body.semester !== undefined) data.semester = Math.round(toNum(body.semester, 1));
    if (body.examDate !== undefined) data.examDate = toDate(body.examDate, new Date());
    if (body.submittedAt !== undefined) data.submittedAt = toDate(body.submittedAt, null);
    if (body.marksObtained !== undefined) data.marksObtained = toNum(body.marksObtained, 0);
    if (body.totalMarks !== undefined) data.totalMarks = toNum(body.totalMarks, 0);
    if (body.percentage !== undefined) data.percentage = toNum(body.percentage, 0);
    if (isNew && !data.password) {
      data.password = String(Math.floor(100000 + Math.random() * 900000));
    }
    return data;
  },
}));

export const examDetailRouter = createCrudRouter(prisma.examDetail, {
  searchFields: ['studentCode', 'studentName', 'courseName', 'cccRegNo', 'oLevelRegNo', 'module'],
  include: {
    course: { select: { id: true, name: true } },
    centre: { select: { id: true, name: true, branchCode: true } },
  },
  buildFilter: (req) => {
    const ctx = getSessionContext(req);
    const filter = req.query.courseCategory ? { courseCategory: mapCourseCategoryToDb(req.query.courseCategory) } : {};
    if (ctx.start && ctx.end) {
      filter.OR = [
        { examDate: { gte: ctx.start, lte: ctx.end } },
        { examDate: null, createdAt: { gte: ctx.start, lte: ctx.end } },
      ];
    }
    return filter;
  },
  mapInput: (body) => {
    const data = pickFields(body, [
      'studentCode',
      'studentName',
      'courseName',
      'module',
      'examMonth',
      'examCentre',
      'cccRegNo',
      'oLevelRegNo',
      'oLevelPassword',
      'nielitEmail',
      'nielitEmailPassword',
      'grade',
      'isDropped',
    ]);
    assignFk(data, body, 'student');
    assignFk(data, body, 'course');
    assignFk(data, body, 'centre');
    assignFk(data, body, 'feeReceipt');
    if (body.courseCategory !== undefined) data.courseCategory = mapCourseCategoryToDb(body.courseCategory);
    if (body.semester !== undefined) data.semester = Math.round(toNum(body.semester, 1));
    if (body.moduleNo !== undefined && body.moduleNo !== '') data.moduleNo = Math.round(toNum(body.moduleNo, 0));
    if (body.examYear !== undefined && body.examYear !== '') data.examYear = Math.round(toNum(body.examYear, 0));
    if (body.marksObtained !== undefined) data.marksObtained = toNum(body.marksObtained, 0);
    if (body.totalMarks !== undefined) data.totalMarks = toNum(body.totalMarks, 100);
    if (body.examDate !== undefined) data.examDate = toDate(body.examDate, null);

    if (body.marksObtained != null && body.totalMarks) {
      const pct = Math.round((Number(body.marksObtained) / Number(body.totalMarks)) * 100);
      data.percentage = pct;
      if (!data.grade) data.grade = gradeFromPct(pct);
    }
    return data;
  },
});

export const resultRouter = express.Router();
resultRouter.get('/', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const where = { isCompleted: true, ...sessionDateFilter(ctx, 'examDate') };
  if (req.query.course) where.courseId = String(req.query.course);
  if (req.query.search) {
    const q = req.query.search.trim();
    where.OR = [
      { studentCode: { contains: q, mode: 'insensitive' } },
      { studentName: { contains: q, mode: 'insensitive' } },
      { courseName: { contains: q, mode: 'insensitive' } },
    ];
  }
  const rows = await prisma.examSchedule.findMany({
    where,
    relationLoadStrategy: 'join',
    include: { course: { select: { id: true, name: true } } },
    orderBy: [{ submittedAt: 'desc' }, { examDate: 'desc' }],
  });
  res.json(rows.map((r) => ({ ...formatApi(r), grade: gradeFromPct(r.percentage || 0) })));
}));

export const candidatePortalRouter = express.Router();
const QUESTION_PUBLIC_SELECT = {
  id: true,
  text: true,
  option1: true,
  option2: true,
  option3: true,
  option4: true,
  marks: true,
  applicationId: true,
  courseId: true,
  semester: true,
  isActive: true,
  createdAt: true,
  updatedAt: true,
};

export async function loadSchedulePaper(scheduleId) {
  const schedule = await prisma.examSchedule.findUnique({
    where: { id: scheduleId },
    relationLoadStrategy: 'join',
    include: { course: { select: { id: true, name: true, fullName: true } } },
  });
  if (!schedule) return null;

  let questions = await prisma.question.findMany({
    where: { courseId: schedule.courseId, semester: schedule.semester, isActive: true },
    select: QUESTION_PUBLIC_SELECT,
  });
  if (!questions.length) {
    questions = await prisma.question.findMany({
      where: { isActive: true },
      select: QUESTION_PUBLIC_SELECT,
      take: 25,
    });
  }
  return {
    schedule: formatApi(schedule),
    questions: formatApi(questions),
    grade: gradeFromPct(schedule.percentage || 0),
  };
}

export async function submitScheduleExam(schedule, answers = {}) {
  const responses = answers || {};
  const qIds = Object.keys(responses);
  const questionDocs = await prisma.question.findMany({
    where: {
      OR: [
        ...(qIds.length ? [{ id: { in: qIds } }] : []),
        { courseId: schedule.courseId, semester: schedule.semester, isActive: true },
      ],
    },
  });

  let marksObtained = 0;
  let totalMarks = 0;
  const gradedAnswers = [];
  for (const q of questionDocs) {
    const selected = Number(responses[q.id] || 0);
    const isCorrect = selected === q.correctOption;
    const earned = isCorrect ? Number(q.marks || 1) : 0;
    totalMarks += Number(q.marks || 1);
    marksObtained += earned;
    gradedAnswers.push({
      questionId: q.id,
      selectedOption: selected || null,
      isCorrect,
      marks: earned,
    });
  }

  const percentage = totalMarks > 0 ? Math.round((marksObtained / totalMarks) * 100) : 0;
  const grade = gradeFromPct(percentage);
  const cname = (schedule.courseName || '').toLowerCase();
  const rawCat = cname.includes('ccc') ? 'CCC' : cname.includes('o level') ? 'O Level' : 'Other';

  const [updatedSchedule] = await prisma.$transaction([
    prisma.examSchedule.update({
      where: { id: schedule.id },
      data: {
        marksObtained,
        totalMarks,
        percentage,
        isCompleted: true,
        isActive: false,
        attendance: 'Present',
        submittedAt: new Date(),
        answers: { deleteMany: {}, create: gradedAnswers },
      },
      include: { answers: true },
    }),
    prisma.examDetail.create({
      data: {
        studentId: schedule.studentId,
        studentCode: schedule.studentCode,
        studentName: schedule.studentName,
        courseId: schedule.courseId,
        courseName: schedule.courseName,
        courseCategory: mapCourseCategoryToDb(rawCat),
        centreId: schedule.centreId || null,
        semester: schedule.semester,
        marksObtained,
        totalMarks,
        percentage,
        grade,
        examDate: schedule.examDate,
        feeReceiptId: schedule.feeReceiptId || null,
      },
    }),
  ]);

  invalidateCache('dashboard');
  return { schedule: formatApi(updatedSchedule), grade };
}

candidatePortalRouter.get('/paper', asyncHandler(async (req, res) => {
  const payload = await loadSchedulePaper(req.user.scheduleId);
  if (!payload) return res.status(404).json({ message: 'Scheduled exam not found' });
  res.json(payload);
}));

candidatePortalRouter.post('/submit', asyncHandler(async (req, res) => {
  const schedule = await prisma.examSchedule.findUnique({ where: { id: req.user.scheduleId } });
  if (!schedule) return res.status(404).json({ message: 'Scheduled exam not found' });
  if (schedule.isCompleted) return res.status(409).json({ message: 'Exam already submitted', schedule: formatApi(schedule) });

  res.json(await submitScheduleExam(schedule, req.body.answers));
}));

export const placementRouter = createCrudRouter(prisma.placement, {
  searchFields: ['studentCode', 'studentName', 'company', 'post', 'mobile'],
  include: {
    course: { select: { id: true, name: true } },
    centre: { select: { id: true, name: true } },
  },
  orderBy: { dateOfJoining: 'desc' },
  buildFilter: (req) => sessionDateFilter(getSessionContext(req), 'dateOfJoining'),
  mapInput: (body) => {
    const data = pickFields(body, [
      'studentCode',
      'studentName',
      'mobile',
      'email',
      'courseName',
      'company',
      'post',
      'reference',
      'remark',
      'isActive',
    ]);
    assignFk(data, body, 'student');
    assignFk(data, body, 'course');
    assignFk(data, body, 'centre');
    if (body.salary !== undefined) data.salary = toNum(body.salary, 0);
    if (body.dateOfJoining !== undefined) data.dateOfJoining = toDate(body.dateOfJoining, new Date());
    return data;
  },
});

export const interviewTrainingRouter = createCrudRouter(prisma.interviewTraining, {
  searchFields: ['studentCode', 'studentName', 'topic', 'trainerName', 'mobile'],
  include: {
    course: { select: { id: true, name: true } },
    centre: { select: { id: true, name: true } },
  },
  orderBy: { trainingDate: 'desc' },
  buildFilter: (req) => sessionDateFilter(getSessionContext(req), 'trainingDate'),
  mapInput: (body) => {
    const data = pickFields(body, [
      'studentCode',
      'studentName',
      'mobile',
      'email',
      'courseName',
      'topic',
      'trainerName',
      'status',
      'remark',
      'isActive',
    ]);
    assignFk(data, body, 'student');
    assignFk(data, body, 'course');
    assignFk(data, body, 'centre');
    if (body.trainingDate !== undefined) data.trainingDate = toDate(body.trainingDate, new Date());
    return data;
  },
});
