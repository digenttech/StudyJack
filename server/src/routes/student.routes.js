import { prisma } from '../config/db.js';
import { createCrudRouter, asyncHandler } from '../utils/crudFactory.js';
import { assignFk, extractId, formatApi, nextSeqSuffix, pickFields, toDate, toNum } from '../utils/prismaFormat.js';
import { invalidateCache } from '../utils/cache.js';
import { getDefaultStudentPassword, provisionStudentAccount, removeStudentAccount } from '../utils/studentPortalAuth.js';
import { autoAssignStudentToBatchInTx, normalizeBatchMode } from '../utils/batchAssignment.js';
import { getAprMarFyFromDate, getSessionContext, sessionDateFilter } from '../utils/sessionFilter.js';
import { uploadMediaAsset } from '../utils/storageProvider.js';

const STUDENT_INCLUDE = {
  centre: true,
  enquiry: true,
  courseFees: { include: { course: true } },
  batchEnrollments: {
    include: {
      batch: {
        select: {
          id: true,
          name: true,
          batchMode: true,
          status: true,
          batchDays: { select: { id: true, name: true } },
          timeSchedule: { select: { id: true, label: true } },
          classRoom: { select: { id: true, name: true } },
        },
      },
      course: { select: { id: true, name: true } },
    },
    orderBy: { createdAt: 'desc' },
  },
};

const STUDENT_LIST_INCLUDE = {
  courseFees: {
    select: {
      id: true,
      courseId: true,
      courseFee: true,
      discount: true,
      actualFee: true,
      downPayment: true,
      downPaymentPaid: true,
      noOfInst: true,
      installmentAmt: true,
      installmentsPaidCount: true,
      totalAmountPaid: true,
      outstandingAmt: true,
      examFee: true,
      registrationFee: true,
      course: { select: { id: true, name: true, shortName: true, fee: true, actualFee: true } },
    },
  },
  batchEnrollments: {
    select: {
      id: true,
      status: true,
      batch: {
        select: {
          id: true,
          name: true,
          batchMode: true,
          status: true,
          batchDays: { select: { id: true, name: true } },
          timeSchedule: { select: { id: true, label: true } },
        },
      },
    },
    orderBy: { createdAt: 'desc' },
  },
};

const mapCourseFees = (list = []) =>
  list
    .map((cf) => {
      const courseId = extractId(cf.course);
      if (!courseId) return null;
      const fee = toNum(cf.courseFee, 0);
      const discount = toNum(cf.discount, 0);
      const actualFee = Math.max(0, fee - discount);
      const downPayment = toNum(cf.downPayment, 0);
      const noOfInst = Math.max(1, Math.round(toNum(cf.noOfInst, 1)));
      const remainingForEmi = Math.max(0, actualFee - downPayment);
      const totalAmountPaid = toNum(cf.totalAmountPaid, 0);
      const outstandingAmt = Math.max(0, actualFee - totalAmountPaid);
      return {
        courseId,
        courseFee: fee,
        discount,
        actualFee,
        downPayment,
        downPaymentPaid: toNum(cf.downPaymentPaid, 0),
        noOfInst,
        installmentAmt: Math.round(remainingForEmi / noOfInst),
        installmentsPaidCount: Math.round(toNum(cf.installmentsPaidCount, 0)),
        totalAmountPaid,
        outstandingAmt,
        examFee: toNum(cf.examFee, 0),
        examFeePaid: toNum(cf.examFeePaid, 0),
        registrationFee: toNum(cf.registrationFee, 0),
        registrationFeePaid: toNum(cf.registrationFeePaid, 0),
        isFeeScheduled: cf.isFeeScheduled !== false,
        instStartDate: toDate(cf.instStartDate, null),
        instEndDate: toDate(cf.instEndDate, null),
      };
    })
    .filter(Boolean);

export const studentRouter = createCrudRouter(prisma.student, {
  searchFields: ['studentCode', 'name', 'fatherName', 'mobile'],
  include: STUDENT_INCLUDE,
  listInclude: STUDENT_LIST_INCLUDE,
  orderBy: [{ admissionDate: { sort: 'desc', nulls: 'last' } }, { createdAt: 'desc' }],
  trackAudit: true,
  cachePrefix: 'students',
  buildSummary: async (where) => {
    const baseWithoutMode = { ...where };
    delete baseWithoutMode.batchMode;
    const [total, running, dropped, onlineCount, offlineCount, feeAgg, dueAccounts, withBatch, courseEnrollCount] = await Promise.all([
      prisma.student.count({ where }),
      prisma.student.count({ where: { ...where, isDropped: false } }),
      prisma.student.count({ where: { ...where, isDropped: true } }),
      prisma.student.count({ where: { ...baseWithoutMode, batchMode: 'Online' } }),
      prisma.student.count({ where: { ...baseWithoutMode, batchMode: 'Offline' } }),
      prisma.studentCourseFee.aggregate({
        where: { student: where },
        _sum: { actualFee: true, totalAmountPaid: true, outstandingAmt: true },
      }),
      prisma.student.count({
        where: { ...where, courseFees: { some: { outstandingAmt: { gt: 0 } } } },
      }),
      prisma.student.count({
        where: { ...where, batchEnrollments: { some: { isActive: true } } },
      }),
      prisma.studentCourseFee.count({ where: { student: where } }),
    ]);
    const totalActual = Number(feeAgg._sum.actualFee || 0);
    const totalPaid = Number(feeAgg._sum.totalAmountPaid || 0);
    const totalDue = Number(feeAgg._sum.outstandingAmt || 0);
    const paidPct = totalActual > 0 ? Math.min(100, Math.round((totalPaid / totalActual) * 100)) : 0;
    return {
      total,
      running,
      dropped,
      onlineCount,
      offlineCount,
      totalActual,
      totalPaid,
      totalDue,
      paidPct,
      dueAccounts,
      withBatch,
      courseEnrollCount,
    };
  },
  buildFilter: (req) => {
    const ctx = getSessionContext(req);
    const filter = { isActive: true };
    if (!ctx.isAll && ctx.start && ctx.end) {
      filter.OR = [
        { admissionDate: { gte: ctx.start, lte: ctx.end } },
        { admissionDate: null, createdAt: { gte: ctx.start, lte: ctx.end } },
      ];
    }
    if (req.query.dropped === 'true') filter.isDropped = true;
    else if (req.query.dropped === 'false') filter.isDropped = false;
    if (req.query.batchMode === 'Online' || req.query.batchMode === 'Offline') {
      filter.batchMode = req.query.batchMode;
    }
    if (req.query.course) filter.courseFees = { some: { courseId: String(req.query.course) } };
    return filter;
  },
  mapInput: async (body, req, isNew) => {
    const data = pickFields(body, [
      'session',
      'name',
      'gender',
      'fatherName',
      'motherName',
      'occupation',
      'monthlyIncome',
      'qualification',
      'passingYear',
      'category',
      'addressLine1',
      'addressLine2',
      'city',
      'district',
      'state',
      'pinCode',
      'phone',
      'mobile',
      'otherContact',
      'email',
      'photoUrl',
      'examCentre',
      'examMonth',
      'cccRegNo',
      'oLevelRegNo',
      'oLevelPassword',
      'nielitEmail',
      'nielitEmailPassword',
      'isDropped',
      'isActive',
    ]);
    if (body.batchMode !== undefined || isNew) {
      data.batchMode = normalizeBatchMode(body.batchMode);
    }
    if (body.issueDate !== undefined) data.issueDate = toDate(body.issueDate, new Date());
    if (body.admissionDate !== undefined) {
      data.admissionDate = body.admissionDate ? toDate(body.admissionDate, null) : null;
    } else if (isNew) {
      data.admissionDate = new Date();
    }
    if (body.dob !== undefined) data.dob = toDate(body.dob, null);
    if (body.formNo !== undefined && body.formNo !== '') data.formNo = Math.round(toNum(body.formNo, 0));
    assignFk(data, body, 'centre');
    assignFk(data, body, 'enquiry');

    if (Array.isArray(body.courseFees)) {
      const mapped = mapCourseFees(body.courseFees);
      data.courseFees = isNew ? { create: mapped } : { deleteMany: {}, create: mapped };
    }

    if (isNew) {
      data.centreId = data.centreId || req.user?.centre || null;
      if (!data.session) {
        const ctx = getSessionContext(req);
        data.session = !ctx.isAll ? ctx.key : getAprMarFyFromDate(data.admissionDate || data.issueDate || new Date());
      }
      if (!body.studentCode) {
        const yr = String(new Date().getFullYear()).slice(-2);
        const seq = await nextSeqSuffix(prisma.student, 'studentCode', /(\d{4})$/, 0);
        data.studentCode = `STU${yr}${String(seq).padStart(4, '0')}`;
        if (data.formNo === undefined) data.formNo = 1000 + seq;
      } else {
        data.studentCode = body.studentCode;
      }
    }

    return data;
  },
  afterSave: async (saved, req, isNew) => {
    if (saved.enquiryId) {
      await prisma.enquiry.update({
        where: { id: saved.enquiryId },
        data: { convertedToStudent: true, batchMode: saved.batchMode },
      }).catch(() => {});
      invalidateCache('enquiries', 'onlineEnquiries', 'dashboard');
    }

    if (Array.isArray(saved.courseFees) && saved.courseFees.length > 0) {
      await prisma.$transaction(async (tx) => {
        for (const cf of saved.courseFees) {
          await autoAssignStudentToBatchInTx(tx, {
            student: saved,
            courseId: cf.courseId,
            batchMode: saved.batchMode,
            createdById: req.user?.id || null,
          });
        }
      }).catch(() => {});
      invalidateCache('batches', 'dashboard');
    }

    const portal = await provisionStudentAccount(saved, {
      password: req.body.portalPassword,
      createdById: req.user?.id || null,
    });
    if (!portal) return null;
    if (isNew || portal.created || portal.password) {
      return {
        portalCredentials: {
          loginName: portal.loginName,
          studentCode: saved.studentCode,
          ...(portal.password ? { password: portal.password } : {}),
          isActive: portal.user.isActive,
        },
      };
    }
    return null;
  },
  afterDelete: async (deleted) => {
    await removeStudentAccount(deleted);
  },
});

studentRouter.post('/upload-photo', asyncHandler(async (req, res) => {
  const uploaded = await uploadMediaAsset(req.body?.image, {
    resourceType: 'image',
    allowDocuments: false,
    subFolder: 'students',
    fileName: req.body?.fileName || 'student-photo',
  });
  res.json(uploaded);
}));

studentRouter.patch('/:id/photo', asyncHandler(async (req, res) => {
  const student = await prisma.student.findUnique({ where: { id: req.params.id } });
  if (!student) return res.status(404).json({ message: 'Student not found' });
  const photoUrl = String(req.body?.photoUrl || '').trim();
  const updated = await prisma.student.update({
    where: { id: student.id },
    data: { photoUrl },
  });
  invalidateCache('students', 'dashboard');
  res.json(formatApi(updated));
}));

studentRouter.patch('/:id/drop', asyncHandler(async (req, res) => {
  const student = await prisma.student.findUnique({ where: { id: req.params.id } });
  if (!student) return res.status(404).json({ message: 'Student not found' });
  const VALID = ['Running', 'Completed', 'Transfered', 'Dropped'];
  let nextStatus = VALID.includes(req.body?.status) ? req.body.status : null;
  let nextDropped;
  if (nextStatus) {
    nextDropped = nextStatus === 'Dropped';
  } else {
    nextDropped = typeof req.body.isDropped === 'boolean' ? req.body.isDropped : !student.isDropped;
    nextStatus = nextDropped ? 'Dropped' : 'Running';
  }
  const updated = await prisma.student.update({
    where: { id: student.id },
    data: { isDropped: nextDropped, studentStatus: nextStatus },
  });
  await provisionStudentAccount(updated);
  invalidateCache('students', 'dashboard');
  res.json(formatApi(updated));
}));

studentRouter.post('/:id/reset-portal-password', asyncHandler(async (req, res) => {
  const student = await prisma.student.findUnique({ where: { id: req.params.id } });
  if (!student) return res.status(404).json({ message: 'Student not found' });
  const nextPassword = String(req.body.password || '').trim() || getDefaultStudentPassword(student);
  const portal = await provisionStudentAccount(student, {
    password: nextPassword,
    createdById: req.user?.id || null,
  });
  if (!portal) return res.status(400).json({ message: 'Unable to update student portal credentials' });
  res.json({
    loginName: portal.loginName,
    studentCode: student.studentCode,
    password: portal.password,
    isActive: portal.user.isActive,
  });
}));

export const formAllocationRouter = createCrudRouter(prisma.formAllocation, {
  searchFields: ['session'],
  include: { centre: true },
  trackAudit: true,
  cachePrefix: 'formAllocations',
  buildFilter: (req) => sessionDateFilter(getSessionContext(req), 'issueDate'),
  mapInput: (body, req, isNew) => {
    const data = pickFields(body, ['session', 'isActive']);
    if (body.issueDate !== undefined) data.issueDate = toDate(body.issueDate, new Date());
    if (body.formFrom !== undefined) data.formFrom = Math.round(toNum(body.formFrom, 0));
    if (body.formTo !== undefined) data.formTo = Math.round(toNum(body.formTo, 0));
    if (isNew && !data.session) {
      const ctx = getSessionContext(req);
      data.session = !ctx.isAll ? ctx.key : getAprMarFyFromDate(data.issueDate);
    }
    assignFk(data, body, 'centre');
    return data;
  },
});
