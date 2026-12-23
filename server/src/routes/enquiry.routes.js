import express from 'express';
import { prisma } from '../config/db.js';
import { createCrudRouter, asyncHandler, parsePagination } from '../utils/crudFactory.js';
import { assignFk, formatApi, nextSeqSuffix, pickFields, relMany, toDate } from '../utils/prismaFormat.js';
import { getOrSetCache, invalidateCache } from '../utils/cache.js';
import { getAprMarFyFromDate, getSessionContext, sessionDateFilter } from '../utils/sessionFilter.js';
import { normalizeBatchMode } from '../utils/batchAssignment.js';

const ENQUIRY_INCLUDE = {
  courses: true,
  centre: true,
  followUps: { orderBy: { createdAt: 'desc' } },
};

const ENQUIRY_LIST_INCLUDE = {
  courses: { select: { id: true, name: true } },
  centre: { select: { id: true, name: true } },
  followUps: {
    orderBy: { createdAt: 'desc' },
    select: { id: true, remark: true, dueDate: true, isDead: true, createdByName: true, createdAt: true },
  },
};

export const ONLINE_REG_REF = 'Online Registration';
export const isOnlineRegistrationWhere = () => ({
  referenceBy: { equals: ONLINE_REG_REF, mode: 'insensitive' },
});

export const generateEnquiryNo = async () => {
  const year = new Date().getFullYear();
  const next = await nextSeqSuffix(prisma.enquiry, 'enquiryNo', /(\d+)$/, 0);
  return `ENQ-${year}-${String(next).padStart(4, '0')}`;
};

export const enquiryRouter = express.Router();

enquiryRouter.get('/counts', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const key = `enquiries:counts:${ctx.key}:${req.originalUrl}`;
  const counts = await getOrSetCache(key, 15_000, async () => {
    const onlineRegFilter = isOnlineRegistrationWhere();
    const walkinWhere = {
      isActive: true,
      NOT: onlineRegFilter,
      ...sessionDateFilter(ctx, 'enquiryDate'),
    };
    const converted = req.query.converted ?? 'false';
    if (converted === 'true') walkinWhere.convertedToStudent = true;
    else if (converted === 'false') walkinWhere.convertedToStudent = false;
    const dead = req.query.dead ?? 'false';
    if (dead === 'true') walkinWhere.isDead = true;
    else if (dead === 'false') walkinWhere.isDead = false;
    if (req.query.course) walkinWhere.courses = { some: { id: String(req.query.course) } };

    const onlineConverted = req.query.onlineConverted ?? 'false';
    const onlineWhere = { ...sessionDateFilter(ctx, 'createdAt') };
    const onlineRegWhere = {
      isActive: true,
      isDead: false,
      ...onlineRegFilter,
      ...sessionDateFilter(ctx, 'enquiryDate'),
    };
    if (onlineConverted === 'true') {
      onlineWhere.convertedToEnquiry = true;
      onlineRegWhere.convertedToStudent = true;
    } else if (onlineConverted === 'false') {
      onlineWhere.convertedToEnquiry = false;
      onlineRegWhere.convertedToStudent = false;
    }

    const seminarWhere = { ...sessionDateFilter(ctx, 'submittedAt') };
    if (req.query.seminarFormId) seminarWhere.seminarFormId = String(req.query.seminarFormId);
    if (req.query.seminarConverted === 'true') seminarWhere.convertedToEnquiry = true;
    else if (req.query.seminarConverted === 'false') seminarWhere.convertedToEnquiry = false;

    const [walkin, onlineCallbacks, onlineRegistrations, seminar] = await Promise.all([
      prisma.enquiry.count({ where: walkinWhere }),
      prisma.onlineEnquiry.count({ where: onlineWhere }),
      prisma.enquiry.count({ where: onlineRegWhere }),
      prisma.seminarResponse.count({ where: seminarWhere }),
    ]);
    return { walkin, online: onlineCallbacks + onlineRegistrations, seminar };
  });
  res.json(counts);
}));

enquiryRouter.use('/', createCrudRouter(prisma.enquiry, {
  searchFields: ['name', 'fatherName', 'mobile', 'enquiryNo'],
  include: ENQUIRY_INCLUDE,
  listInclude: ENQUIRY_LIST_INCLUDE,
  orderBy: { enquiryDate: 'desc' },
  trackAudit: true,
  cachePrefix: 'enquiries',
  invalidateKeys: ['onlineEnquiries'],
  buildFilter: (req) => {
    const filter = {
      isActive: true,
      ...(req.query.includeOnlineReg === '1' ? {} : { NOT: isOnlineRegistrationWhere() }),
      ...sessionDateFilter(getSessionContext(req), 'enquiryDate'),
    };
    const converted = req.query.converted ?? 'false';
    if (converted === 'true') filter.convertedToStudent = true;
    else if (converted === 'false') filter.convertedToStudent = false;
    if (req.query.dead === 'true') filter.isDead = true;
    else if (req.query.dead === 'false') filter.isDead = false;
    if (req.query.batchMode === 'Online' || req.query.batchMode === 'Offline') {
      filter.batchMode = req.query.batchMode;
    }
    if (req.query.course) filter.courses = { some: { id: String(req.query.course) } };
    return filter;
  },
  mapInput: async (body, req, isNew) => {
    const data = pickFields(body, [
      'name',
      'fatherName',
      'occupation',
      'otherOccupation',
      'qualification',
      'otherQualification',
      'address',
      'mobile',
      'phone',
      'email',
      'referenceBy',
      'session',
      'isDead',
      'isActive',
    ]);
    if (body.batchMode !== undefined || isNew) {
      data.batchMode = normalizeBatchMode(body.batchMode);
    }
    if (body.enquiryDate !== undefined) data.enquiryDate = toDate(body.enquiryDate, new Date());
    if (body.dob !== undefined) data.dob = toDate(body.dob, null);
    if (body.dueDate !== undefined) data.dueDate = toDate(body.dueDate, null);
    assignFk(data, body, 'centre');
    if (Array.isArray(body.courses)) {
      data.courses = relMany(body.courses, isNew);
    }
    if (isNew) {
      data.enquiryNo = body.enquiryNo || (await generateEnquiryNo());
      data.centreId = data.centreId || req.user?.centre || null;
      if (!data.session) {
        const ctx = getSessionContext(req);
        data.session = !ctx.isAll ? ctx.key : getAprMarFyFromDate(data.enquiryDate);
      }
      if (!data.dueDate) data.dueDate = new Date(Date.now() + 3 * 86400000);
    }
    return data;
  },
}));

enquiryRouter.post('/:id/follow-ups', asyncHandler(async (req, res) => {
  const enquiry = await prisma.enquiry.findUnique({ where: { id: req.params.id } });
  if (!enquiry) return res.status(404).json({ message: 'Enquiry not found' });

  const { remark, dueDate, isDead } = req.body;
  if (!remark) return res.status(400).json({ message: 'Follow-up remark is required' });

  const parsedDue = toDate(dueDate);
  await prisma.enquiryFollowUp.create({
    data: {
      enquiryId: enquiry.id,
      remark,
      dueDate: parsedDue ?? null,
      isDead: Boolean(isDead),
      createdByName: req.user?.name || 'Admin',
    },
  });

  const updated = await prisma.enquiry.update({
    where: { id: enquiry.id },
    data: {
      isDead: Boolean(isDead),
      ...(parsedDue ? { dueDate: parsedDue } : {}),
    },
    relationLoadStrategy: 'join',
    include: ENQUIRY_INCLUDE,
  });
  invalidateCache('enquiries', 'onlineEnquiries', 'dashboard');

  res.json(formatApi(updated));
}));

enquiryRouter.patch('/:id/dead', asyncHandler(async (req, res) => {
  const enquiry = await prisma.enquiry.findUnique({ where: { id: req.params.id } });
  if (!enquiry) return res.status(404).json({ message: 'Enquiry not found' });

  const updated = await prisma.enquiry.update({
    where: { id: enquiry.id },
    data: { isDead: typeof req.body.isDead === 'boolean' ? req.body.isDead : !enquiry.isDead },
  });
  invalidateCache('enquiries', 'onlineEnquiries', 'dashboard');
  res.json(formatApi(updated));
}));

export const onlineEnquiryRouter = express.Router();

onlineEnquiryRouter.get('/', asyncHandler(async (req, res) => {
  const ctx = getSessionContext(req);
  const key = `onlineEnquiries:list:${ctx.key}:${req.originalUrl}`;
  const payload = await getOrSetCache(key, 30_000, async () => {
    const search = String(req.query.search || '').trim();
    const converted = req.query.converted ?? 'false';

    const callbackWhere = { ...sessionDateFilter(ctx, 'createdAt') };
    if (converted === 'true') callbackWhere.convertedToEnquiry = true;
    else if (converted === 'false') callbackWhere.convertedToEnquiry = false;
    if (search) {
      callbackWhere.OR = ['name', 'phone', 'email', 'course', 'location'].map((f) => ({
        [f]: { contains: search, mode: 'insensitive' },
      }));
    }

    const regWhere = {
      isActive: true,
      isDead: false,
      ...isOnlineRegistrationWhere(),
      ...sessionDateFilter(ctx, 'enquiryDate'),
    };
    if (converted === 'true') regWhere.convertedToStudent = true;
    else if (converted === 'false') regWhere.convertedToStudent = false;
    if (search) {
      regWhere.OR = [
        ...['name', 'mobile', 'phone', 'email', 'enquiryNo', 'address'].map((f) => ({
          [f]: { contains: search, mode: 'insensitive' },
        })),
        { courses: { some: { name: { contains: search, mode: 'insensitive' } } } },
      ];
    }

    const [callbackRows, regRows] = await Promise.all([
      prisma.onlineEnquiry.findMany({ where: callbackWhere, orderBy: { createdAt: 'desc' }, take: 300 }),
      prisma.enquiry.findMany({
        where: regWhere,
        relationLoadStrategy: 'join',
        include: ENQUIRY_LIST_INCLUDE,
        orderBy: { enquiryDate: 'desc' },
        take: 300,
      }),
    ]);

    const normalizedCallbacks = callbackRows.map((row) => ({
      ...formatApi(row),
      leadSource: 'callback',
      displayDate: row.createdAt,
    }));

    const normalizedRegs = regRows.map((row) => {
      const formatted = formatApi(row);
      return {
        ...formatted,
        leadSource: 'registration',
        phone: formatted.mobile || formatted.phone || '',
        course: (formatted.courses || []).map((c) => c.name).join(', '),
        location: formatted.address || '',
        remark: formatted.followUps?.[0]?.remark || 'Online Registration',
        convertedToEnquiry: Boolean(formatted.convertedToStudent),
        displayDate: formatted.enquiryDate || formatted.createdAt,
        createdAt: formatted.enquiryDate || formatted.createdAt,
      };
    });

    const merged = [...normalizedRegs, ...normalizedCallbacks].sort(
      (a, b) => new Date(b.displayDate || 0) - new Date(a.displayDate || 0)
    );

    const pg = parsePagination(req);
    if (pg.paginated) {
      const total = merged.length;
      const items = merged.slice(pg.offset, pg.offset + pg.limit);
      return {
        items,
        total,
        limit: pg.limit,
        offset: pg.offset,
        hasMore: pg.offset + items.length < total,
      };
    }
    return merged.slice(0, 300);
  });

  res.json(payload);
}));

onlineEnquiryRouter.use('/', createCrudRouter(prisma.onlineEnquiry, {
  searchFields: ['name', 'phone', 'course', 'location'],
  cachePrefix: 'onlineEnquiries',
  invalidateKeys: ['enquiries'],
  buildFilter: (req) => {
    const filter = { ...sessionDateFilter(getSessionContext(req), 'createdAt') };
    if (req.query.converted === 'true') filter.convertedToEnquiry = true;
    else if (req.query.converted === 'false') filter.convertedToEnquiry = false;
    return filter;
  },
  mapInput: (body) => {
    const data = pickFields(body, ['name', 'phone', 'email', 'course', 'location', 'remark', 'convertedToEnquiry']);
    if (body.batchMode !== undefined) data.batchMode = normalizeBatchMode(body.batchMode);
    return data;
  },
}));

onlineEnquiryRouter.post('/:id/convert', asyncHandler(async (req, res) => {
  const online = await prisma.onlineEnquiry.findUnique({ where: { id: req.params.id } });
  if (!online) return res.status(404).json({ message: 'Online enquiry not found' });

  const matchedCourse = online.course
    ? await prisma.course.findFirst({ where: { name: { equals: online.course.trim(), mode: 'insensitive' } } })
    : null;

  const enquiryNo = await generateEnquiryNo();
  const enquiry = await prisma.enquiry.create({
    data: {
      enquiryNo,
      name: online.name,
      fatherName: req.body.fatherName || 'TBD',
      mobile: online.phone,
      email: online.email,
      address: online.location || 'TBD',
      courses: matchedCourse ? { connect: [{ id: matchedCourse.id }] } : undefined,
      referenceBy: 'Online Enquiry',
      batchMode: normalizeBatchMode(online.batchMode || 'Online'),
      session: !getSessionContext(req).isAll ? getSessionContext(req).key : getAprMarFyFromDate(),
      centreId: req.user?.centre || null,
      dueDate: new Date(Date.now() + 2 * 86400000),
      followUps: online.remark
        ? { create: [{ remark: online.remark, createdByName: req.user?.name || 'Admin' }] }
        : undefined,
      createdById: req.user?.id || null,
    },
    include: ENQUIRY_INCLUDE,
  });

  const updatedOnline = await prisma.onlineEnquiry.update({
    where: { id: online.id },
    data: { convertedToEnquiry: true },
  });
  invalidateCache('onlineEnquiries', 'enquiries', 'dashboard');

  res.status(201).json({ online: formatApi(updatedOnline), enquiry: formatApi(enquiry) });
}));
