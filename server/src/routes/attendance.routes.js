import express from 'express';
import { prisma } from '../config/db.js';
import { asyncHandler } from '../utils/crudFactory.js';
import { extractId, formatApi } from '../utils/prismaFormat.js';
import { invalidateCache } from '../utils/cache.js';
import { getSessionContext, sessionDateFilter, sessionOverlapFilter } from '../utils/sessionFilter.js';

const router = express.Router();
const CODES = { Present: 'P', Absent: 'A', Lab: 'L', NotClass: 'NC', Leave: 'LV', Holiday: 'H' };
const toDateKey = (d) => (d ? new Date(d) : new Date()).toISOString().slice(0, 10);

router.get('/batches', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const dateKey = toDateKey(req.query.date);
  const search = (req.query.search || '').trim().toLowerCase();
  const where = { isActive: true, status: 'Running', ...sessionOverlapFilter(ctx, 'startDate', 'endDate') };
  if (req.query.faculty) where.facultyId = String(req.query.faculty);

  const [batches, markedDocs] = await Promise.all([
    prisma.batch.findMany({
      where,
      relationLoadStrategy: 'join',
      select: {
        id: true,
        name: true,
        endDate: true,
        batchDays: { select: { name: true } },
        timeSchedule: { select: { label: true } },
        faculty: { select: { name: true } },
        students: { where: { isActive: true, status: 'Running' }, select: { id: true } },
      },
      orderBy: { name: 'asc' },
    }),
    prisma.attendance.findMany({
      where: { dateKey },
      relationLoadStrategy: 'join',
      select: { batchId: true, entries: { select: { status: true } } },
    }),
  ]);

  const markedMap = new Map(markedDocs.map((d) => [d.batchId, d]));
  const rows = batches
    .filter((b) => !search || b.name.toLowerCase().includes(search) || (b.faculty?.name || '').toLowerCase().includes(search))
    .map((b) => {
      const rec = markedMap.get(b.id);
      const activeStudents = (b.students || []).length;
      const presentCount = rec ? rec.entries.filter((e) => e.status === 'Present' || e.status === 'Lab').length : 0;
      return {
        _id: b.id,
        id: b.id,
        name: b.name,
        batchDays: b.batchDays?.name || '—',
        timeSchedule: b.timeSchedule?.label || '—',
        facultyName: b.faculty?.name || '—',
        totalStudent: activeStudents,
        totalPresent: presentCount,
        isMarked: Boolean(rec),
        endDate: b.endDate,
      };
    });

  res.json({ dateKey, rows });
}));

router.get('/batch/:batchId', asyncHandler(async (req, res) => {
  const dateKey = toDateKey(req.query.date);
  const [batch, existing, history] = await Promise.all([
    prisma.batch.findUnique({
      where: { id: req.params.batchId },
      relationLoadStrategy: 'join',
      include: {
        batchDays: true,
        timeSchedule: true,
        faculty: true,
        students: { include: { student: true, course: true } },
      },
    }),
    prisma.attendance.findUnique({
      where: { batchId_dateKey: { batchId: req.params.batchId, dateKey } },
      relationLoadStrategy: 'join',
      include: { entries: true },
    }),
    prisma.attendance.findMany({
      where: { batchId: req.params.batchId },
      relationLoadStrategy: 'join',
      select: { entries: { select: { studentId: true, status: true, remark: true } } },
    }),
  ]);
  if (!batch) return res.status(404).json({ message: 'Batch not found' });

  const todayMap = new Map((existing?.entries || []).map((e) => [e.studentId, e]));
  const totals = new Map();
  history.forEach((doc) => {
    doc.entries.forEach((e) => {
      const t = totals.get(e.studentId) || { present: 0, absent: 0, lab: 0, latestRemark: '' };
      if (e.status === 'Present') t.present += 1;
      else if (e.status === 'Absent') t.absent += 1;
      else if (e.status === 'Lab') t.lab += 1;
      if (e.remark) t.latestRemark = e.remark;
      totals.set(e.studentId, t);
    });
  });

  const rows = (batch.students || [])
    .filter((s) => s.isActive && s.student)
    .map((s) => {
      const sid = s.student.id;
      const saved = todayMap.get(sid);
      const t = totals.get(sid) || { present: 0, absent: 0, lab: 0, latestRemark: '' };
      return {
        student: sid,
        studentCode: s.student.studentCode,
        name: s.student.name,
        mobile: s.student.mobile,
        courseName: s.course?.name || '—',
        status: saved?.status || 'Present',
        remark: saved?.remark || '',
        totalPresent: t.present,
        totalAbsent: t.absent,
        totalLab: t.lab,
        latestRemark: t.latestRemark,
      };
    });

  res.json({ batch: formatApi(batch), dateKey, alreadyMarked: Boolean(existing), rows });
}));

router.post('/mark', asyncHandler(async (req, res) => {
  const { batch, date, entries } = req.body;
  const batchId = extractId(batch);
  if (!batchId || !Array.isArray(entries)) return res.status(400).json({ message: 'Batch and entries required' });

  const dateKey = toDateKey(date);
  const mappedEntries = entries
    .map((e) => {
      const studentId = extractId(e.student);
      if (!studentId) return null;
      return { studentId, status: e.status || 'Present', remark: e.remark || '' };
    })
    .filter(Boolean);

  const doc = await prisma.attendance.upsert({
    where: { batchId_dateKey: { batchId, dateKey } },
    create: {
      batchId,
      dateKey,
      date: new Date(dateKey),
      centreId: req.user?.centre || null,
      markedById: req.user?.id || null,
      entries: { create: mappedEntries },
    },
    update: {
      date: new Date(dateKey),
      centreId: req.user?.centre || null,
      markedById: req.user?.id || null,
      entries: { deleteMany: {}, create: mappedEntries },
    },
    include: { entries: true },
  });

  invalidateCache('dashboard');
  res.json({ message: 'Attendance saved successfully', attendance: formatApi(doc) });
}));

router.get('/sheet', asyncHandler(async (req, res) => {
  const { batchId, year, month } = req.query;
  const yr = Number(year) || new Date().getFullYear();
  const mo = Number(month) || new Date().getMonth() + 1;
  if (!batchId) return res.json({ daysInMonth: 31, rows: [] });

  const prefix = `${yr}-${String(mo).padStart(2, '0')}-`;
  const daysInMonth = new Date(yr, mo, 0).getDate();
  const [batch, docs] = await Promise.all([
    prisma.batch.findUnique({
      where: { id: String(batchId) },
      relationLoadStrategy: 'join',
      include: { students: { include: { student: true, course: true } } },
    }),
    prisma.attendance.findMany({
      where: { batchId: String(batchId), dateKey: { startsWith: prefix } },
      relationLoadStrategy: 'join',
      select: { dateKey: true, entries: { select: { studentId: true, status: true } } },
    }),
  ]);
  if (!batch) return res.status(404).json({ message: 'Batch not found' });

  const byStudent = new Map();
  docs.forEach((doc) => {
    const day = Number(doc.dateKey.split('-')[2]);
    doc.entries.forEach((e) => {
      if (!byStudent.has(e.studentId)) byStudent.set(e.studentId, {});
      byStudent.get(e.studentId)[day] = CODES[e.status] || e.status;
    });
  });

  const rows = (batch.students || [])
    .filter((s) => s.isActive && s.student)
    .map((s) => {
      const days = byStudent.get(s.student.id) || {};
      const vals = Object.values(days);
      return {
        studentCode: s.student.studentCode,
        name: s.student.name,
        mobile: s.student.mobile,
        courseName: s.course?.name || '—',
        days,
        present: vals.filter((v) => v === 'P').length,
        absent: vals.filter((v) => v === 'A').length,
        lab: vals.filter((v) => v === 'L').length,
      };
    });

  res.json({ batchName: batch.name, year: yr, month: mo, daysInMonth, rows });
}));

router.get('/report', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const { batchId, year, month, search } = req.query;
  const where = { ...sessionDateFilter(ctx, 'date') };
  if (batchId) where.batchId = String(batchId);
  if (year && month) where.dateKey = { startsWith: `${year}-${String(month).padStart(2, '0')}-` };
  else if (year) where.dateKey = { startsWith: `${year}-` };

  const docs = await prisma.attendance.findMany({
    where,
    relationLoadStrategy: 'join',
    include: {
      batch: { select: { id: true, name: true } },
      entries: {
        include: { student: { select: { id: true, studentCode: true, name: true, mobile: true } } },
      },
    },
  });

  const map = new Map();
  docs.forEach((doc) => {
    doc.entries.forEach((e) => {
      if (!e.student) return;
      const key = `${doc.batch?.id}-${e.student.id}`;
      const row = map.get(key) || {
        _id: key,
        studentCode: e.student.studentCode,
        name: e.student.name,
        mobile: e.student.mobile,
        batchName: doc.batch?.name || '—',
        present: 0,
        absent: 0,
        lab: 0,
        total: 0,
      };
      if (e.status === 'Present') row.present += 1;
      else if (e.status === 'Absent') row.absent += 1;
      else if (e.status === 'Lab') row.lab += 1;
      row.total += 1;
      map.set(key, row);
    });
  });

  const q = (search || '').trim().toLowerCase();
  const rows = Array.from(map.values())
    .map((r) => ({ ...r, percent: r.total ? Math.round(((r.present + r.lab) / r.total) * 100) : 0 }))
    .filter((r) => !q || r.name.toLowerCase().includes(q) || r.studentCode.toLowerCase().includes(q));

  res.json(rows);
}));

export default router;
