import express from 'express';
import { prisma } from '../config/db.js';
import { createCrudRouter, asyncHandler } from '../utils/crudFactory.js';
import { assignFk, extractId, formatApi, nextSeqSuffix, pickFields, relMany, toDate, toNum } from '../utils/prismaFormat.js';
import { invalidateCache } from '../utils/cache.js';
import { getSessionContext, sessionOverlapFilter } from '../utils/sessionFilter.js';
import { normalizeBatchMode } from '../utils/batchAssignment.js';

export const batchDayRouter = createCrudRouter(prisma.batchDay, {
  searchFields: ['name'],
  orderBy: { seqNo: 'asc' },
  trackAudit: true,
  cachePrefix: 'batchDays',
  mapInput: (body) => {
    const data = pickFields(body, ['name', 'isActive']);
    if (body.seqNo !== undefined) data.seqNo = Math.round(toNum(body.seqNo, 1));
    assignFk(data, body, 'centre');
    return data;
  },
});

export const classRoomRouter = createCrudRouter(prisma.classRoom, {
  searchFields: ['name'],
  orderBy: { seqNo: 'asc' },
  cachePrefix: 'classRooms',
  mapInput: (body) => {
    const data = pickFields(body, ['name', 'isActive']);
    if (body.seqNo !== undefined) data.seqNo = Math.round(toNum(body.seqNo, 1));
    assignFk(data, body, 'centre');
    return data;
  },
});

export const timeScheduleRouter = createCrudRouter(prisma.timeSchedule, {
  searchFields: ['label'],
  orderBy: { seqNo: 'asc' },
  cachePrefix: 'timeSchedules',
  mapInput: (body) => {
    const data = pickFields(body, ['label', 'startTime', 'endTime', 'isActive']);
    if (body.seqNo !== undefined) data.seqNo = Math.round(toNum(body.seqNo, 1));
    assignFk(data, body, 'centre');
    return data;
  },
});

const BATCH_INCLUDE = {
  batchDays: true,
  timeSchedule: true,
  classRoom: true,
  faculty: true,
  courses: true,
  students: { include: { student: true, course: true }, orderBy: { createdAt: 'asc' } },
  syllabusProgress: { orderBy: { date: 'desc' } },
};

const isFacultyUser = (req) => req.user?.roleType === 'Faculty';

const denyFacultyWrite = (req, res, next) => {
  if (isFacultyUser(req)) {
    return res.status(403).json({ message: 'Teachers can only view their assigned batches.' });
  }
  return next();
};

const batchSessionFilter = (ctx) =>
  ctx?.start && ctx?.end
    ? {
        OR: [
          { startDate: null, endDate: null },
          { startDate: { lte: ctx.end }, endDate: null },
          { startDate: null, endDate: { gte: ctx.start } },
          { startDate: { lte: ctx.end }, endDate: { gte: ctx.start } },
        ],
      }
    : {};

export const batchRouter = express.Router();

batchRouter.get('/timetable', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const [days, rooms, slots, batches] = await Promise.all([
    prisma.batchDay.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } }),
    prisma.classRoom.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } }),
    prisma.timeSchedule.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } }),
    prisma.batch.findMany({
      where: {
        isActive: true,
        ...batchSessionFilter(ctx),
        ...(isFacultyUser(req) ? { facultyId: req.user.id } : {}),
      },
      relationLoadStrategy: 'join',
      include: {
        batchDays: true,
        timeSchedule: true,
        classRoom: true,
        faculty: true,
        courses: true,
        students: { where: { isActive: true }, select: { id: true } },
      },
    }),
  ]);
  res.json({
    days: formatApi(days),
    rooms: formatApi(rooms),
    slots: formatApi(slots),
    batches: formatApi(batches),
  });
}));

// Block all create/update/delete batch mutations for Faculty (teachers are view-only)
batchRouter.post('*', denyFacultyWrite);
batchRouter.put('*', denyFacultyWrite);
batchRouter.patch('*', denyFacultyWrite);
batchRouter.delete('*', denyFacultyWrite);

// One-click standard defaults for Days, Class Rooms, and Time Slots (creates only missing ones)
batchRouter.post('/setup-defaults', asyncHandler(async (req, res) => {
  const centreId = req.user?.centre || null;
  const created = { days: 0, rooms: 0, slots: 0 };

  if ((await prisma.batchDay.count()) === 0) {
    await prisma.batchDay.createMany({
      data: [
        { name: 'MWF (Mon-Wed-Fri)', seqNo: 1, centreId, createdById: req.user?.id || null },
        { name: 'TTS (Tue-Thu-Sat)', seqNo: 2, centreId, createdById: req.user?.id || null },
        { name: 'Daily (Mon-Sat)', seqNo: 3, centreId, createdById: req.user?.id || null },
      ],
    });
    created.days = 3;
  }

  if ((await prisma.classRoom.count()) === 0) {
    await prisma.classRoom.createMany({
      data: [
        { name: 'Room 101', seqNo: 1, centreId },
        { name: 'Lab 1', seqNo: 2, centreId },
      ],
    });
    created.rooms = 2;
  }

  if ((await prisma.timeSchedule.count()) === 0) {
    await prisma.timeSchedule.createMany({
      data: [
        { label: '08:00 AM - 10:00 AM', startTime: '08:00 AM', endTime: '10:00 AM', seqNo: 1, centreId },
        { label: '10:00 AM - 12:00 PM', startTime: '10:00 AM', endTime: '12:00 PM', seqNo: 2, centreId },
        { label: '04:00 PM - 06:00 PM', startTime: '04:00 PM', endTime: '06:00 PM', seqNo: 3, centreId },
      ],
    });
    created.slots = 3;
  }

  invalidateCache('batchDays', 'classRooms', 'timeSchedules', 'batches', 'lookups', 'dashboard');
  res.status(201).json({ created })
}));

invalidateCache('batchDays','classRooms','timeSchedule','batches','lookups','dashboard');

batchRouter.use('/', createCrudRouter(prisma.batch, {
  searchFields: ['name', 'currentModule', 'currentSyllabus', 'currentTopic'],
  include: BATCH_INCLUDE,
  trackAudit: true,
  buildFilter: (req) => {
    const filter = {
      isActive: true,
      ...batchSessionFilter(getSessionContext(req)),
      ...(isFacultyUser(req) ? { facultyId: req.user.id } : {}),
    };
    if (req.query.status) filter.status = String(req.query.status);
    if (req.query.batchMode === 'Online' || req.query.batchMode === 'Offline') {
      filter.batchMode = req.query.batchMode;
    }
    return filter;
  },
  mapInput: async (body, req, isNew, existing) => {
    const data = pickFields(body, ['name', 'status', 'currentModule', 'currentSyllabus', 'currentTopic', 'isActive']);
    if (body.batchMode !== undefined || isNew) {
      data.batchMode = normalizeBatchMode(body.batchMode);
    }
    assignFk(data, body, 'batchDays');
    assignFk(data, body, 'timeSchedule');
    assignFk(data, body, 'classRoom');
    assignFk(data, body, 'faculty');
    assignFk(data, body, 'centre');
    if (body.startDate !== undefined) data.startDate = body.startDate ? toDate(body.startDate, null) : null;
    if (body.endDate !== undefined) data.endDate = body.endDate ? toDate(body.endDate, null) : null;
    if (Array.isArray(body.courses)) data.courses = relMany(body.courses, isNew);

    if (isNew) {
      data.centreId = data.centreId || req.user?.centre || null;
      if (!data.name) {
        const seq = await nextSeqSuffix(prisma.batch, 'name', /BATCH-(\d+)$/, 0);
        data.name = `BATCH-${String(seq).padStart(2, '0')}`;
      }
    }

    const batchDaysId = data.batchDaysId ?? existing?.batchDaysId;
    const timeScheduleId = data.timeScheduleId ?? existing?.timeScheduleId;
    const classRoomId = data.classRoomId ?? existing?.classRoomId;
    const nextStatus = data.status ?? existing?.status ?? 'Running';

    if (batchDaysId && timeScheduleId && classRoomId && nextStatus === 'Running') {
      const clash = await prisma.batch.findFirst({
        where: {
          batchDaysId,
          timeScheduleId,
          classRoomId,
          status: 'Running',
          isActive: true,
          ...(existing?.id ? { id: { not: existing.id } } : {}),
        },
        select: { id: true, name: true },
      });
      if (clash) {
        const err = new Error(`Slot already assigned to running batch "${clash.name}"`);
        err.statusCode = 409;
        throw err;
      }
    }

    return data;
  },
}));

batchRouter.post('/:id/students', asyncHandler(async (req, res) => {
  const batch = await prisma.batch.findUnique({
    where: { id: req.params.id },
    include: { students: true, courses: true },
  });
  if (!batch) return res.status(404).json({ message: 'Batch not found' });

  const studentId = extractId(req.body.student);
  const courseId = extractId(req.body.course) || batch.courses?.[0]?.id || null;
  const remark = req.body.remark || '';
  if (!studentId) return res.status(400).json({ message: 'Student is required' });

  if (batch.students.some((s) => s.studentId === studentId && s.isActive)) {
    return res.status(409).json({ message: 'Student already enrolled in this batch' });
  }

  await prisma.batchStudent.create({
    data: { batchId: batch.id, studentId, courseId, status: 'Running', remark },
  });

  const populated = await prisma.batch.findUnique({ where: { id: batch.id }, relationLoadStrategy: 'join', include: BATCH_INCLUDE });
  invalidateCache('dashboard');
  res.json(formatApi(populated));
}));

batchRouter.patch('/:id/students/:entryId', asyncHandler(async (req, res) => {
  const batch = await prisma.batch.findUnique({ where: { id: req.params.id } });
  if (!batch) return res.status(404).json({ message: 'Batch not found' });

  const entry = await prisma.batchStudent.findFirst({
    where: { id: req.params.entryId, batchId: batch.id },
  });
  if (!entry) return res.status(404).json({ message: 'Batch student record not found' });

  const { status, remark, targetBatchId } = req.body;
  await prisma.batchStudent.update({
    where: { id: entry.id },
    data: {
      ...(status ? { status } : {}),
      ...(remark !== undefined ? { remark } : {}),
    },
  });

  const targetId = extractId(targetBatchId);
  if (status === 'Transfered' && targetId && targetId !== batch.id) {
    const target = await prisma.batch.findUnique({ where: { id: targetId } });
    if (target) {
      await prisma.batchStudent.create({
        data: {
          batchId: target.id,
          studentId: entry.studentId,
          courseId: entry.courseId,
          status: 'Running',
          remark: `Transferred from ${batch.name}`,
        },
      });
    }
  }

  const populated = await prisma.batch.findUnique({ where: { id: batch.id }, relationLoadStrategy: 'join', include: BATCH_INCLUDE });
  invalidateCache('dashboard');
  res.json(formatApi(populated));
}));

batchRouter.post('/:id/syllabus', asyncHandler(async (req, res) => {
  const batch = await prisma.batch.findUnique({ where: { id: req.params.id } });
  if (!batch) return res.status(404).json({ message: 'Batch not found' });

  const { moduleName = '', syllabusName = '', topicName, status = 'Completed', remark = '' } = req.body;
  if (!topicName) return res.status(400).json({ message: 'Topic name is required' });

  await prisma.$transaction([
    prisma.batchSyllabusProgress.create({
      data: { batchId: batch.id, moduleName, syllabusName, topicName, status, remark },
    }),
    prisma.batch.update({
      where: { id: batch.id },
      data: {
        ...(moduleName ? { currentModule: moduleName } : {}),
        ...(syllabusName ? { currentSyllabus: syllabusName } : {}),
        currentTopic: topicName,
      },
    }),
  ]);

  const populated = await prisma.batch.findUnique({ where: { id: batch.id }, relationLoadStrategy: 'join', include: BATCH_INCLUDE });
  invalidateCache('dashboard');
  res.json(formatApi(populated));
}));
