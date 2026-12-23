import express from 'express';
import { prisma } from '../config/db.js';
import { DEFAULT_SEMINAR_FIELDS } from '../config/seed.js';
import { generateEnquiryNo } from './enquiry.routes.js';
import { asyncHandler, buildPaginatedResponse, parsePagination } from '../utils/crudFactory.js';
import { extractId, formatApi, pickFields } from '../utils/prismaFormat.js';
import { invalidateCache } from '../utils/cache.js';
import { getSessionContext, sessionDateFilter } from '../utils/sessionFilter.js';

export const seminarFormRouter = express.Router();
export const seminarPublicRouter = express.Router();

const toSlug = (text = '') =>
  text
    .toString()
    .toLowerCase()
    .trim()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 48) || `seminar-${Date.now().toString(36)}`;

const ensureUniqueSlug = async (base, excludeId = null) => {
  const clean = toSlug(base);
  let candidate = clean;
  let n = 1;
  while (true) {
    const existing = await prisma.seminarForm.findFirst({
      where: {
        slug: candidate,
        ...(excludeId ? { id: { not: excludeId } } : {}),
      },
      select: { id: true },
    });
    if (!existing) return candidate;
    n += 1;
    candidate = `${clean}-${n}`;
  }
};

const normalizePhone = (val = '') => String(val).replace(/\D/g, '').slice(-10) || String(val).trim();

const extractContactFields = (answers = {}, fields = []) => {
  const findVal = (keys, types = []) => {
    for (const k of keys) {
      if (answers[k] !== undefined && String(answers[k]).trim()) return String(answers[k]).trim();
    }
    for (const f of fields) {
      if (types.includes(f.type) && answers[f.key] !== undefined && String(answers[f.key]).trim()) {
        return String(answers[f.key]).trim();
      }
      const lbl = (f.label || '').toLowerCase();
      if (keys.some((k) => lbl.includes(k)) && answers[f.key] !== undefined && String(answers[f.key]).trim()) {
        return String(answers[f.key]).trim();
      }
    }
    return '';
  };

  return {
    name: findVal(['name', 'full_name', 'student_name']) || 'Seminar Attendee',
    phone: findVal(['phone', 'mobile', 'whatsapp', 'contact'], ['tel']),
    email: findVal(['email', 'mail'], ['email']),
    courseInterest: findVal(['course', 'interested_course', 'program']),
    location: findVal(['city', 'location', 'address', 'area']),
  };
};

const createEnquiryFromResponse = async (resp, form, userCentre, userId) => {
  if (resp.convertedToEnquiry && resp.enquiryId) return null;

  let matchedCourseId = form.defaultCourseId || null;
  if (!matchedCourseId && resp.courseInterest) {
    const c = await prisma.course.findFirst({
      where: { name: { contains: resp.courseInterest.trim(), mode: 'insensitive' }, isActive: true },
      select: { id: true },
    });
    if (c) matchedCourseId = c.id;
  }

  const extraNotes = Object.entries(resp.answers || {})
    .filter(([, v]) => v !== undefined && v !== null && String(v).trim() !== '')
    .map(([k, v]) => `${k}: ${Array.isArray(v) ? v.join(', ') : v}`)
    .join(' | ');

  const enquiryNo = await generateEnquiryNo();
  const enquiry = await prisma.enquiry.create({
    data: {
      enquiryNo,
      name: resp.name || 'Seminar Attendee',
      fatherName: 'TBD',
      mobile: resp.phone || '0000000000',
      email: resp.email || '',
      address: resp.location || form.venue || 'Seminar Registration',
      courses: matchedCourseId ? { connect: [{ id: matchedCourseId }] } : undefined,
      referenceBy: `Seminar: ${form.title}`,
      centreId: form.centreId || userCentre || null,
      dueDate: new Date(Date.now() + 2 * 86400000),
      followUps: extraNotes
        ? { create: [{ remark: `Seminar Form (${form.title}) — ${extraNotes}`, createdByName: 'Seminar Portal' }] }
        : undefined,
      createdById: userId || null,
    },
    include: { courses: true },
  });

  await prisma.seminarResponse.update({
    where: { id: resp.id },
    data: { convertedToEnquiry: true, enquiryId: enquiry.id },
  });
  return enquiry;
};

const FORM_INCLUDE = {
  centre: { select: { id: true, name: true, branchCode: true } },
  defaultCourse: { select: { id: true, name: true } },
};

/* ---------------- Protected Staff Routes ---------------- */

seminarFormRouter.get('/', asyncHandler(async (req, res) => {
  const where = {};
  if (req.query.status === 'active') where.isActive = true;
  if (req.query.status === 'inactive') where.isActive = false;
  if (req.query.search) {
    const q = req.query.search.trim();
    if (q) {
      where.OR = [
        { title: { contains: q, mode: 'insensitive' } },
        { slug: { contains: q, mode: 'insensitive' } },
        { venue: { contains: q, mode: 'insensitive' } },
        { speaker: { contains: q, mode: 'insensitive' } },
      ];
    }
  }

  const ctx = getSessionContext(req);
  const respDateFilter = sessionDateFilter(ctx, 'submittedAt');
  const pg = parsePagination(req);

  const formsPromise = prisma.seminarForm.findMany({
    where,
    relationLoadStrategy: 'join',
    include: FORM_INCLUDE,
    orderBy: { createdAt: 'desc' },
    ...(pg.hasLimit ? { skip: pg.offset, take: pg.limit } : {}),
  });

  if (pg.paginated) {
    const [total, forms, activeCount, totalRespCount, convertedRespCount, totalCounts, convertedCounts] = await Promise.all([
      prisma.seminarForm.count({ where }),
      formsPromise,
      prisma.seminarForm.count({ where: { ...where, isActive: true } }),
      prisma.seminarResponse.count({ where: { ...respDateFilter, seminarForm: where } }),
      prisma.seminarResponse.count({ where: { ...respDateFilter, convertedToEnquiry: true, seminarForm: where } }),
      prisma.seminarResponse.groupBy({
        by: ['seminarFormId'],
        where: respDateFilter,
        _count: { _all: true },
      }),
      prisma.seminarResponse.groupBy({
        by: ['seminarFormId'],
        where: { convertedToEnquiry: true, ...respDateFilter },
        _count: { _all: true },
      }),
    ]);

    const totalMap = new Map(totalCounts.map((c) => [c.seminarFormId, c._count._all]));
    const convertedMap = new Map(convertedCounts.map((c) => [c.seminarFormId, c._count._all]));
    const enriched = forms.map((f) => ({
      ...formatApi(f),
      responseCount: totalMap.get(f.id) || 0,
      convertedCount: convertedMap.get(f.id) || 0,
    }));

    return res.json(
      buildPaginatedResponse(enriched, total, pg, {
        summary: {
          total,
          active: activeCount,
          totalResponses: totalRespCount,
          converted: convertedRespCount,
        },
      })
    );
  }

  const [forms, totalCounts, convertedCounts] = await Promise.all([
    formsPromise,
    prisma.seminarResponse.groupBy({
      by: ['seminarFormId'],
      where: respDateFilter,
      _count: { _all: true },
    }),
    prisma.seminarResponse.groupBy({
      by: ['seminarFormId'],
      where: { convertedToEnquiry: true, ...respDateFilter },
      _count: { _all: true },
    }),
  ]);

  const totalMap = new Map(totalCounts.map((c) => [c.seminarFormId, c._count._all]));
  const convertedMap = new Map(convertedCounts.map((c) => [c.seminarFormId, c._count._all]));

  const enriched = forms.map((f) => ({
    ...formatApi(f),
    responseCount: totalMap.get(f.id) || 0,
    convertedCount: convertedMap.get(f.id) || 0,
  }));
  res.json(enriched);
}));

seminarFormRouter.post('/', asyncHandler(async (req, res) => {
  const { title, slug } = req.body;
  if (!title || !title.trim()) return res.status(400).json({ message: 'Seminar title is required' });

  const uniqueSlug = await ensureUniqueSlug(slug || title);
  const fields = Array.isArray(req.body.fields) && req.body.fields.length ? req.body.fields : DEFAULT_SEMINAR_FIELDS;
  const payload = pickFields(req.body, [
    'description',
    'seminarDate',
    'seminarTime',
    'venue',
    'speaker',
    'accentColor',
    'isActive',
    'preventDuplicatePhone',
    'autoConvertToEnquiry',
    'successMessage',
  ]);

  const created = await prisma.seminarForm.create({
    data: {
      ...payload,
      title: title.trim(),
      slug: uniqueSlug,
      centreId: extractId(req.body.centre) || req.user?.centre || null,
      defaultCourseId: extractId(req.body.defaultCourse) || null,
      fields,
      createdById: req.user?.id || null,
    },
    include: FORM_INCLUDE,
  });

  res.status(201).json({ ...formatApi(created), responseCount: 0, convertedCount: 0 });
}));

seminarFormRouter.put('/:id', asyncHandler(async (req, res) => {
  const existing = await prisma.seminarForm.findUnique({ where: { id: req.params.id } });
  if (!existing) return res.status(404).json({ message: 'Seminar form not found' });

  const data = pickFields(req.body, [
    'title',
    'description',
    'seminarDate',
    'seminarTime',
    'venue',
    'speaker',
    'accentColor',
    'isActive',
    'preventDuplicatePhone',
    'autoConvertToEnquiry',
    'successMessage',
    'fields',
  ]);
  if (typeof data.title === 'string') data.title = data.title.trim();
  if (req.body.slug !== undefined) {
    data.slug = await ensureUniqueSlug(req.body.slug || data.title || existing.title, existing.id);
  }
  if (req.body.centre !== undefined) data.centreId = extractId(req.body.centre) || null;
  if (req.body.defaultCourse !== undefined) data.defaultCourseId = extractId(req.body.defaultCourse) || null;
  data.modifiedById = req.user?.id || null;

  const [updated, total, converted] = await Promise.all([
    prisma.seminarForm.update({
      where: { id: existing.id },
      data,
      include: FORM_INCLUDE,
    }),
    prisma.seminarResponse.count({ where: { seminarFormId: existing.id } }),
    prisma.seminarResponse.count({ where: { seminarFormId: existing.id, convertedToEnquiry: true } }),
  ]);

  res.json({ ...formatApi(updated), responseCount: total, convertedCount: converted });
}));

seminarFormRouter.patch('/:id/status', asyncHandler(async (req, res) => {
  const form = await prisma.seminarForm.findUnique({ where: { id: req.params.id } });
  if (!form) return res.status(404).json({ message: 'Seminar form not found' });
  const nextActive = typeof req.body.isActive === 'boolean' ? req.body.isActive : !form.isActive;
  const updated = await prisma.seminarForm.update({
    where: { id: form.id },
    data: { isActive: nextActive, modifiedById: req.user?.id || null },
  });
  res.json({ _id: updated.id, id: updated.id, isActive: updated.isActive });
}));

seminarFormRouter.delete('/:id', asyncHandler(async (req, res) => {
  await prisma.seminarForm.delete({ where: { id: req.params.id } });
  res.json({ message: 'Seminar form deleted' });
}));

seminarFormRouter.get('/responses', asyncHandler(async (req, res) => {
  const where = { ...sessionDateFilter(getSessionContext(req), 'submittedAt') };
  if (req.query.formId) where.seminarFormId = String(req.query.formId);
  if (req.query.converted === 'true') where.convertedToEnquiry = true;
  else if (req.query.converted === 'false') where.convertedToEnquiry = false;

  if (req.query.search) {
    const q = req.query.search.trim();
    if (q) {
      where.OR = [
        { name: { contains: q, mode: 'insensitive' } },
        { phone: { contains: q, mode: 'insensitive' } },
        { email: { contains: q, mode: 'insensitive' } },
        { courseInterest: { contains: q, mode: 'insensitive' } },
        { location: { contains: q, mode: 'insensitive' } },
        { seminarForm: { title: { contains: q, mode: 'insensitive' } } },
      ];
    }
  }

  const pg = parsePagination(req);
  const queryOpts = {
    where,
    relationLoadStrategy: 'join',
    include: {
      seminarForm: { select: { id: true, title: true, slug: true, seminarDate: true, venue: true } },
      enquiry: { select: { id: true, enquiryNo: true } },
    },
    orderBy: { createdAt: 'desc' },
  };
  if (pg.paginated) {
    const [total, rows] = await Promise.all([
      prisma.seminarResponse.count({ where }),
      prisma.seminarResponse.findMany({ ...queryOpts, skip: pg.offset, take: pg.limit }),
    ]);
    return res.json(buildPaginatedResponse(rows, total, pg));
  }

  const rows = await prisma.seminarResponse.findMany({
    ...queryOpts,
    ...(pg.hasLimit ? { skip: pg.offset, take: pg.limit } : {}),
  });
  res.json(formatApi(rows));
}));

seminarFormRouter.get('/:id/responses', asyncHandler(async (req, res) => {
  const where = { seminarFormId: req.params.id, ...sessionDateFilter(getSessionContext(req), 'submittedAt') };
  if (req.query.search) {
    const q = req.query.search.trim();
    if (q) {
      where.OR = [
        { name: { contains: q, mode: 'insensitive' } },
        { phone: { contains: q, mode: 'insensitive' } },
        { email: { contains: q, mode: 'insensitive' } },
        { courseInterest: { contains: q, mode: 'insensitive' } },
        { location: { contains: q, mode: 'insensitive' } },
      ];
    }
  }
  const pg = parsePagination(req);
  if (pg.paginated) {
    const [total, rows] = await Promise.all([
      prisma.seminarResponse.count({ where }),
      prisma.seminarResponse.findMany({ where, orderBy: { createdAt: 'desc' }, skip: pg.offset, take: pg.limit }),
    ]);
    return res.json(buildPaginatedResponse(rows, total, pg));
  }
  const rows = await prisma.seminarResponse.findMany({
    where,
    orderBy: { createdAt: 'desc' },
    ...(pg.hasLimit ? { skip: pg.offset, take: pg.limit } : {}),
  });
  res.json(formatApi(rows));
}));

seminarFormRouter.post('/responses/:responseId/convert', asyncHandler(async (req, res) => {
  const resp = await prisma.seminarResponse.findUnique({ where: { id: req.params.responseId } });
  if (!resp) return res.status(404).json({ message: 'Response not found' });
  const form = await prisma.seminarForm.findUnique({ where: { id: resp.seminarFormId } });
  if (!form) return res.status(404).json({ message: 'Seminar form not found' });

  const enquiry = await createEnquiryFromResponse(resp, form, req.user?.centre, req.user?.id);
  const freshResp = await prisma.seminarResponse.findUnique({ where: { id: resp.id } });
  invalidateCache('enquiries', 'dashboard');
  res.status(201).json({ response: formatApi(freshResp), enquiry: formatApi(enquiry) });
}));

seminarFormRouter.post('/:id/convert-all', asyncHandler(async (req, res) => {
  const form = await prisma.seminarForm.findUnique({ where: { id: req.params.id } });
  if (!form) return res.status(404).json({ message: 'Seminar form not found' });
  const pending = await prisma.seminarResponse.findMany({
    where: { seminarFormId: form.id, convertedToEnquiry: false },
  });

  let convertedCount = 0;
  for (const resp of pending) {
    const enq = await createEnquiryFromResponse(resp, form, req.user?.centre, req.user?.id);
    if (enq) convertedCount += 1;
  }
  if (convertedCount > 0) invalidateCache('enquiries', 'dashboard');
  res.json({ convertedCount });
}));

/* ---------------- Public Routes (No Login Required) ---------------- */

seminarPublicRouter.get('/:slug', asyncHandler(async (req, res) => {
  const slug = req.params.slug.trim().toLowerCase();
  const form = await prisma.seminarForm.findUnique({
    where: { slug },
    relationLoadStrategy: 'join',
    include: {
      centre: { select: { id: true, name: true, address: true, contact: true } },
      defaultCourse: { select: { id: true, name: true } },
    },
  });

  if (!form) return res.status(404).json({ message: 'Seminar form not found' });

  if (!form.isActive) {
    return res.json({
      _id: form.id,
      id: form.id,
      title: form.title,
      slug: form.slug,
      isActive: false,
      seminarDate: form.seminarDate,
      seminarTime: form.seminarTime,
      venue: form.venue,
      centre: formatApi(form.centre),
      accentColor: form.accentColor,
      message: 'This seminar registration form is currently closed.',
    });
  }

  const fields = Array.isArray(form.fields) ? form.fields : [];
  const needsCourses = fields.some((f) => f.useInstituteCourses);
  const courses = needsCourses
    ? await prisma.course.findMany({
        where: { isActive: true },
        select: { name: true, duration: true },
        orderBy: { name: 'asc' },
      })
    : [];

  res.json({
    _id: form.id,
    id: form.id,
    title: form.title,
    slug: form.slug,
    description: form.description,
    seminarDate: form.seminarDate,
    seminarTime: form.seminarTime,
    venue: form.venue,
    speaker: form.speaker,
    accentColor: form.accentColor,
    centre: formatApi(form.centre),
    defaultCourse: formatApi(form.defaultCourse),
    isActive: true,
    successMessage: form.successMessage,
    fields,
    courses: courses.map((c) => c.name),
  });
}));

seminarPublicRouter.post('/:slug/submit', asyncHandler(async (req, res) => {
  const slug = req.params.slug.trim().toLowerCase();
  const form = await prisma.seminarForm.findUnique({ where: { slug } });
  if (!form) return res.status(404).json({ message: 'Seminar form not found' });
  if (!form.isActive) return res.status(403).json({ message: 'This seminar registration is currently closed.' });

  const fields = Array.isArray(form.fields) ? form.fields : [];
  const answers = req.body.answers || {};
  for (const field of fields) {
    if (field.required) {
      const val = answers[field.key];
      const isEmpty = Array.isArray(val) ? val.length === 0 : val === undefined || val === null || String(val).trim() === '';
      if (isEmpty) {
        return res.status(400).json({ message: `${field.label} is required` });
      }
    }
  }

  const extracted = extractContactFields(answers, fields);
  const normPhone = normalizePhone(extracted.phone);

  if (form.preventDuplicatePhone && normPhone) {
    const existing = await prisma.seminarResponse.findFirst({
      where: { seminarFormId: form.id, phone: normPhone },
      select: { id: true },
    });
    if (existing) {
      return res.status(409).json({ message: 'You have already registered for this seminar with this mobile number.' });
    }
  }

  const resp = await prisma.seminarResponse.create({
    data: {
      seminarFormId: form.id,
      name: extracted.name,
      phone: normPhone || extracted.phone,
      email: extracted.email,
      courseInterest: extracted.courseInterest || '',
      location: extracted.location,
      answers,
    },
  });

  if (form.autoConvertToEnquiry) {
    await createEnquiryFromResponse(resp, form, form.centreId, form.createdById);
    invalidateCache('dashboard');
  }

  res.status(201).json({
    id: resp.id,
    _id: resp.id,
    referenceCode: `SEM-${String(resp.id).slice(-6).toUpperCase()}`,
    name: resp.name,
    message: form.successMessage,
  });
}));
