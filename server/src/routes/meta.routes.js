import express from 'express';
import { prisma } from '../config/db.js';
import { asyncHandler } from '../utils/crudFactory.js';
import { formatApi } from '../utils/prismaFormat.js';
import { getOrSetCache } from '../utils/cache.js';
import { getSessionContext, sessionDateFilter, sessionOverlapFilter } from '../utils/sessionFilter.js';

export const lookupRouter = express.Router();

const STATIC_LOOKUPS = {
  roleTypes: ['Admin', 'BranchHead', 'Counselor', 'Faculty', 'Student'],
  feeTypes: ['DownPayment', 'InstallmentAmount', 'ExamFee', 'Registration', 'Settlement'],
  batchStatuses: ['Running', 'Postponed', 'Completed', 'Transfered'],
  batchModes: ['Offline', 'Online'],
  attendanceStatuses: ['Present', 'Absent', 'Lab', 'NotClass', 'Leave', 'Holiday'],
  qualifications: ['10th', '12th', 'Graduate', 'Post Graduate', 'Other'],
  occupations: ['Student', 'Service', 'Business', 'Self Employed', 'Other'],
  categories: ['General', 'OBC', 'SC', 'ST'],
  states: ['Uttar Pradesh', 'Delhi', 'Bihar', 'Madhya Pradesh'],
  genders: ['Male', 'Female', 'Other'],
};

const DB_LOOKUP_LOADERS = {
  courses: async () =>
    formatApi(
      await prisma.course.findMany({
        where: { isActive: true },
        relationLoadStrategy: 'join',
        include: { modules: { select: { id: true, name: true, moduleNumber: true } } },
        orderBy: { name: 'asc' },
      })
    ),
  centres: async () => formatApi(await prisma.centre.findMany({ where: { isActive: true }, orderBy: { name: 'asc' } })),
  finYears: async () => formatApi(await prisma.financialYear.findMany({ where: { isActive: true }, orderBy: { finYear: 'desc' } })),
  offerTypes: async () => formatApi(await prisma.offerType.findMany({ where: { isActive: true }, orderBy: { name: 'asc' } })),
  modules: async () => formatApi(await prisma.module.findMany({ where: { isActive: true }, orderBy: [{ moduleNumber: 'asc' }, { name: 'asc' }] })),
  syllabusList: async () => formatApi(await prisma.syllabus.findMany({ where: { isActive: true }, orderBy: { name: 'asc' } })),
  topics: async () => formatApi(await prisma.topic.findMany({ where: { isActive: true }, orderBy: { name: 'asc' } })),
  batchDays: async () => formatApi(await prisma.batchDay.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } })),
  classRooms: async () => formatApi(await prisma.classRoom.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } })),
  timeSchedules: async () => formatApi(await prisma.timeSchedule.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } })),
  faculties: async () =>
    formatApi(
      await prisma.user.findMany({
        where: { roleType: 'Faculty', isActive: true },
        select: { id: true, name: true, backColor: true },
        orderBy: { name: 'asc' },
      })
    ),
  menus: async () => formatApi(await prisma.menuItem.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } })),
};

const loadLookupKey = (key) =>
  getOrSetCache(`lookups:key:${key}`, 60_000, DB_LOOKUP_LOADERS[key]);

const loadLookupsPayload = () =>
  getOrSetCache('lookups:all', 60_000, async () => {
    const keys = Object.keys(DB_LOOKUP_LOADERS);
    const values = await Promise.all(keys.map((k) => loadLookupKey(k)));
    const payload = {};
    keys.forEach((k, idx) => {
      payload[k] = values[idx];
    });
    const finYears = payload.finYears || [];
    return {
      ...payload,
      ...STATIC_LOOKUPS,
      sessions: finYears.length ? finYears.map((f) => f.finYear) : ['2026-2027', '2025-2026', '2024-2025'],
    };
  });

export const warmLookupsCache = () => loadLookupsPayload().catch(() => {});

lookupRouter.get('/', asyncHandler(async (req, res) => {
  const rawInclude = String(req.query.include || '').trim();
  if (!rawInclude) {
    return res.json(await loadLookupsPayload());
  }

  const wanted = rawInclude
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);

  const dbKeys = wanted.filter((k) => DB_LOOKUP_LOADERS[k]);
  const needSessions = wanted.includes('sessions') && !dbKeys.includes('finYears');
  const fetchKeys = needSessions ? [...dbKeys, 'finYears'] : dbKeys;

  const loadedValues = await Promise.all(fetchKeys.map((k) => loadLookupKey(k)));
  const out = {};
  fetchKeys.forEach((k, idx) => {
    if (wanted.includes(k)) out[k] = loadedValues[idx];
    if (k === 'finYears' && wanted.includes('sessions')) {
      const fy = loadedValues[idx] || [];
      out.sessions = fy.length ? fy.map((f) => f.finYear) : ['2026-2027', '2025-2026', '2024-2025'];
    }
  });
  for (const k of wanted) {
    if (STATIC_LOOKUPS[k]) out[k] = STATIC_LOOKUPS[k];
  }

  res.json(out);
}));

export const dashboardRouter = express.Router();

dashboardRouter.get('/', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const includeFull = req.query.full === '1' || req.query.full === 'true';
  const cacheKey = includeFull ? `dashboard:full:${ctx.key}` : `dashboard:summary:${ctx.key}`;
  const payload = await getOrSetCache(cacheKey, 20_000, async () => {
    const todayKey = new Date().toISOString().slice(0, 10);
    const startOfDay = new Date(`${todayKey}T00:00:00.000Z`);
    const endOfDay = new Date(`${todayKey}T23:59:59.999Z`);
    const enqDateFilter = sessionDateFilter(ctx, 'enquiryDate');
    const stuDateFilter = sessionDateFilter(ctx, 'admissionDate');
    const feeDateFilter = sessionDateFilter(ctx, 'receivedDate');
    const batchDateFilter = sessionOverlapFilter(ctx, 'startDate', 'endDate');
    const todayInSession = !ctx.start || (endOfDay >= ctx.start && startOfDay <= ctx.end);

    const [
      enquiryGroups,
      students,
      batches,
      attendanceMarkedToday,
      feeStats,
      todayFeeStats,
      pendingStudents,
      examsScheduled,
      runningBatchesList,
      recentPayments,
      extra,
    ] = await Promise.all([
      prisma.enquiry.groupBy({
        by: ['isDead'],
        where: {
          isActive: true,
          convertedToStudent: false,
          NOT: { referenceBy: { equals: 'Online Registration', mode: 'insensitive' } },
          ...enqDateFilter,
        },
        _count: { _all: true },
      }),
      prisma.student.count({ where: { isActive: true, isDropped: false, ...stuDateFilter } }),
      prisma.batch.count({ where: { isActive: true, status: 'Running', ...batchDateFilter } }),
      todayInSession ? prisma.attendance.count({ where: { dateKey: todayKey } }) : Promise.resolve(0),
      prisma.feePayment.aggregate({ where: feeDateFilter, _sum: { totalAmount: true } }),
      todayInSession
        ? prisma.feePayment.aggregate({
            where: { receivedDate: { gte: startOfDay, lte: endOfDay } },
            _sum: { totalAmount: true },
          })
        : Promise.resolve({ _sum: { totalAmount: 0 } }),
      prisma.student.count({
        where: { isActive: true, isDropped: false, ...stuDateFilter, courseFees: { some: { outstandingAmt: { gt: 0 } } } },
      }),
      prisma.examSchedule.count({ where: { isActive: true, ...sessionDateFilter(ctx, 'examDate') } }),
      prisma.batch.findMany({
        where: { isActive: true, status: 'Running', ...batchDateFilter },
        relationLoadStrategy: 'join',
        include: {
          batchDays: { select: { id: true, name: true } },
          timeSchedule: { select: { id: true, label: true } },
          faculty: { select: { id: true, name: true } },
        },
        orderBy: { createdAt: 'desc' },
        take: 5,
      }),
      prisma.feePayment.findMany({ where: feeDateFilter, orderBy: { receivedDate: 'desc' }, take: 5 }),
      includeFull
        ? Promise.all([
            prisma.onlineEnquiry.count({ where: { convertedToEnquiry: false, ...sessionDateFilter(ctx, 'createdAt') } }),
            prisma.enquiry.count({
              where: {
                isActive: true,
                isDead: false,
                convertedToStudent: false,
                referenceBy: { equals: 'Online Registration', mode: 'insensitive' },
                ...enqDateFilter,
              },
            }),
            prisma.formAllocation.count({ where: { isActive: true, ...sessionDateFilter(ctx, 'issueDate') } }),
            prisma.batchDay.count({ where: { isActive: true } }),
            prisma.placement.count({ where: { isActive: true, ...sessionDateFilter(ctx, 'dateOfJoining') } }),
            prisma.enquiry.findMany({
              where: { isActive: true, convertedToStudent: false, ...enqDateFilter },
              relationLoadStrategy: 'join',
              include: { courses: { select: { id: true, name: true } } },
              orderBy: { createdAt: 'desc' },
              take: 5,
            }),
            prisma.student.findMany({
              where: { isActive: true, isDropped: false, ...stuDateFilter },
              relationLoadStrategy: 'join',
              include: { courseFees: { include: { course: { select: { id: true, name: true } } } } },
              orderBy: [{ admissionDate: { sort: 'desc', nulls: 'last' } }, { createdAt: 'desc' }],
              take: 5,
            }),
            prisma.course.findMany({ where: { isActive: true }, select: { id: true, name: true }, orderBy: { name: 'asc' } }),
            prisma.studentCourseFee.groupBy({
              by: ['courseId'],
              where: { student: { isActive: true, isDropped: false, ...stuDateFilter } },
              _count: { _all: true },
            }),
          ])
        : Promise.resolve(null),
    ]);

    const enquiries = enquiryGroups.find((g) => g.isDead === false)?._count._all || 0;
    const deadEnquiries = enquiryGroups.find((g) => g.isDead === true)?._count._all || 0;

    const base = {
      enquiries,
      deadEnquiries,
      students,
      batches,
      attendanceMarkedToday,
      totalCollection: feeStats._sum.totalAmount || 0,
      todayCollection: todayFeeStats._sum.totalAmount || 0,
      pendingFeeStudents: pendingStudents,
      examsScheduled,
      runningBatchesList: formatApi(runningBatchesList),
      recentPayments: formatApi(recentPayments),
    };

    if (!extra) return base;

    const [
      cbCount,
      regCount,
      formAllocations,
      batchDays,
      placements,
      recentEnquiries,
      recentStudents,
      allCourses,
      courseFeeCounts,
    ] = extra;
    const countByCourse = new Map(courseFeeCounts.map((g) => [g.courseId, g._count._all]));

    return {
      ...base,
      onlineEnquiries: cbCount + regCount,
      formAllocations,
      batchDays,
      placements,
      recentEnquiries: formatApi(recentEnquiries),
      recentStudents: formatApi(recentStudents),
      courseBreakdown: allCourses.map((c) => ({ name: c.name, students: countByCourse.get(c.id) || 0 })),
    };
  });

  res.json(payload);
}));
