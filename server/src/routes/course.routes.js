import express from 'express';
import { prisma } from '../config/db.js';
import { createCrudRouter, asyncHandler } from '../utils/crudFactory.js';
import { assignFk, formatApi, pickFields, relMany, toNum } from '../utils/prismaFormat.js';
import { invalidateCache, getOrSetCache } from '../utils/cache.js';
import { getActiveStorageProvider, isStorageReady, uploadMediaAsset } from '../utils/storageProvider.js';
import {
  DEEP_COURSE_INCLUDE,
  formatCourseStructure,
  getTeachingStaff,
  loadCourseStructure,
  normalizeObjectList,
  parseStringList,
} from '../utils/courseStructure.js';

export const PRESET_COURSE_CATEGORIES = [
  'NIELIT / Govt',
  'Diploma',
  'Accounting & GST',
  'Programming & IT',
  'Web & Design',
  'Office & Basics',
  'Short Term',
  'General',
];

const bustCourseCaches = () => {
  invalidateCache('courses', 'modules', 'syllabus', 'topics', 'lookups', 'dashboard', 'batches', 'exams', 'questions', 'student-portal');
};

export const courseRouter = express.Router();

// Restrict Faculty (teachers) to managing only their own assigned courses (no create/delete course)
courseRouter.use(asyncHandler(async (req, res, next) => {
  if (req.user?.roleType !== 'Faculty' || req.method === 'GET') return next();
  const path = req.path || '/';
  // Allow media uploads for course materials/thumbnails
  if (req.method === 'POST' && (path === '/upload-thumbnail' || path === '/upload-material')) {
    return next();
  }
  // Teachers cannot create or delete courses directly
  if (req.method === 'DELETE' || (req.method === 'POST' && (path === '/' || path === ''))) {
    return res.status(403).json({ message: 'Teachers cannot create or delete courses.' });
  }
  const match = path.match(/^\/([^/]+)/);
  const courseId = match?.[1];
  if (courseId) {
    const course = await prisma.course.findUnique({
      where: { id: courseId },
      select: { id: true, leadFacultyId: true, modules: { select: { facultyId: true } } },
    });
    if (course) {
      const uid = String(req.user.id);
      const isLead = String(course.leadFacultyId || '') === uid;
      const teachesModule = (course.modules || []).some((m) => String(m.facultyId || '') === uid);
      if (!isLead && !teachesModule) {
        return res.status(403).json({ message: 'You can only manage your own assigned courses.' });
      }
    }
  }
  return next();
}));

courseRouter.get('/meta', asyncHandler(async (_req, res) => {
  const [rows, teachers] = await Promise.all([
    prisma.course.findMany({ select: { category: true }, distinct: ['category'] }),
    getTeachingStaff(),
  ]);
  const set = new Set(PRESET_COURSE_CATEGORIES);
  for (const r of rows) {
    if (r.category?.trim()) set.add(r.category.trim());
  }
  res.json({
    categories: Array.from(set),
    cloudinaryConfigured: isStorageReady(),
    storageProvider: getActiveStorageProvider(),
    teachers,
  });
}));

courseRouter.post('/upload-thumbnail', asyncHandler(async (req, res) => {
  const uploaded = await uploadMediaAsset(req.body?.image, {
    resourceType: 'image',
    allowDocuments: false,
    fileName: req.body?.fileName || 'thumbnail',
  });
  res.json(uploaded);
}));

courseRouter.post('/upload-material', asyncHandler(async (req, res) => {
  const uploaded = await uploadMediaAsset(req.body?.file || req.body?.url, {
    resourceType: 'auto',
    allowDocuments: true,
    fileName: req.body?.fileName || req.body?.title || 'material',
  });
  res.json({
    ...uploaded,
    title: String(req.body?.title || req.body?.fileName || 'Study Material').trim(),
    fileName: String(req.body?.fileName || '').trim(),
    fileType: String(req.body?.fileType || uploaded.format || '').trim(),
  });
}));

// Structured GET list enriching every course with ordered modules, topics count & lead faculty
courseRouter.get('/', asyncHandler(async (req, res) => {
  const isFaculty = req.user?.roleType === 'Faculty';
  const uid = String(req.user?.id || '');

  const fetchList = async () => {
    const where = {};
    if (req.query.category) where.category = String(req.query.category);
    const search = (req.query.search || '').trim();
    if (search) {
      where.OR = ['name', 'fullName', 'shortName', 'category', 'eligibility', 'description'].map((f) => ({
        [f]: { contains: search, mode: 'insensitive' },
      }));
    }
    const items = await prisma.course.findMany({
      where,
      include: DEEP_COURSE_INCLUDE,
      orderBy: { name: 'asc' },
    });
    const scoped = isFaculty
      ? items.filter((item) =>
          String(item.leadFacultyId || '') === uid ||
          (item.modules || []).some((m) => String(m.facultyId || '') === uid)
        )
      : items;
    return Promise.all(scoped.map((item) => formatCourseStructure(item)));
  };

  const search = (req.query.search || '').trim();
  if (!search) {
    const scopeKey = isFaculty ? `faculty:${uid}` : 'all';
    const payload = await getOrSetCache(`courses:list:${scopeKey}:${req.originalUrl}`, 60_000, fetchList);
    return res.json(payload);
  }
  res.json(await fetchList());
}));

// Unified Course Structure endpoint for a single course (Admin & Faculty builder)
courseRouter.get('/:id/structure', asyncHandler(async (req, res) => {
  const structure = await loadCourseStructure(req.params.id);
  if (!structure) return res.status(404).json({ message: 'Course not found' });

  if (req.user?.roleType === 'Faculty') {
    const uid = String(req.user.id || '');
    const isLead = String(structure.leadFacultyId || '') === uid;
    const teachesModule = (structure.modules || []).some(
      (m) => String(m.facultyId || m.faculty?.id || '') === uid
    );
    if (!isLead && !teachesModule) {
      return res.status(403).json({ message: 'You can only view and edit your own assigned courses.' });
    }
  }

  const linkedIds = new Set((structure.modules || []).map((m) => m.id));
  const [teachers, allActiveModules] = await Promise.all([
    getTeachingStaff(),
    prisma.module.findMany({
      where: { isActive: true },
      orderBy: [{ moduleNumber: 'asc' }, { name: 'asc' }],
      select: { id: true, name: true, code: true, moduleNumber: true, description: true },
    }),
  ]);

  res.json({
    ...structure,
    teachers,
    availableModules: formatApi(allActiveModules.filter((m) => !linkedIds.has(m.id))),
  });
}));

// Update Course Structure level fields: leadFaculty, moduleOrder, moduleTeachers, link/unlink shared modules
courseRouter.put('/:id/structure', asyncHandler(async (req, res) => {
  const course = await prisma.course.findUnique({
    where: { id: req.params.id },
    include: { modules: { select: { id: true } } },
  });
  if (!course) return res.status(404).json({ message: 'Course not found' });

  const data = {};
  if (req.body.leadFacultyId !== undefined || req.body.leadFaculty !== undefined) {
    assignFk(data, req.body, 'leadFaculty');
  }

  let currentOrder = Array.isArray(course.moduleOrder) && course.moduleOrder.length
    ? [...course.moduleOrder]
    : course.modules.map((m) => m.id);

  const teacherMap =
    course.moduleTeachers && typeof course.moduleTeachers === 'object' && !Array.isArray(course.moduleTeachers)
      ? { ...course.moduleTeachers }
      : {};

  if (Array.isArray(req.body.linkModuleIds) && req.body.linkModuleIds.length) {
    const toConnect = req.body.linkModuleIds.map((x) => String(x)).filter(Boolean);
    data.modules = { connect: toConnect.map((id) => ({ id })) };
    for (const mid of toConnect) {
      if (!currentOrder.includes(mid)) currentOrder.push(mid);
    }
  }

  if (Array.isArray(req.body.moduleOrder)) {
    currentOrder = req.body.moduleOrder.map((id) => String(id));
  }
  data.moduleOrder = currentOrder;

  if (req.body.moduleTeachers && typeof req.body.moduleTeachers === 'object' && !Array.isArray(req.body.moduleTeachers)) {
    for (const [mid, fid] of Object.entries(req.body.moduleTeachers)) {
      teacherMap[mid] = fid ? String(fid) : null;
    }
    data.moduleTeachers = teacherMap;
  }

  await prisma.course.update({ where: { id: course.id }, data });
  bustCourseCaches();
  res.json(await loadCourseStructure(course.id));
}));

// Create a brand new Module directly inside a Course (no Syllabus step required)
courseRouter.post('/:id/modules', asyncHandler(async (req, res) => {
  const course = await prisma.course.findUnique({
    where: { id: req.params.id },
    include: { modules: { select: { id: true } } },
  });
  if (!course) return res.status(404).json({ message: 'Course not found' });

  const name = String(req.body.name || '').trim();
  if (!name) return res.status(400).json({ message: 'Module name is required' });

  const nextNum = toNum(req.body.moduleNumber, (course.modules?.length || 0) + 1);
  const code = String(req.body.code || `M${nextNum}`).trim();
  const facultyId = req.body.facultyId ? String(req.body.facultyId) : null;
  const description = String(req.body.description || req.body.remark || '').trim();

  const initialTopics = Array.isArray(req.body.topics) ? req.body.topics : [];

  const createdModule = await prisma.module.create({
    data: {
      name,
      code,
      moduleNumber: Math.max(1, Math.round(nextNum)),
      sortOrder: course.modules.length + 1,
      description,
      remark: description,
      facultyId,
      courses: { connect: { id: course.id } },
    },
  });

  const topicIds = [];
  for (let i = 0; i < initialTopics.length; i += 1) {
    const raw = initialTopics[i];
    const tName = typeof raw === 'string' ? raw.trim() : String(raw?.name || '').trim();
    if (!tName) continue;
    const t = await prisma.topic.create({
      data: {
        name: tName,
        shortDescription: typeof raw === 'object' ? String(raw.shortDescription || '') : '',
        learningObjectives: typeof raw === 'object' ? String(raw.learningObjectives || '') : '',
        studyMaterials: typeof raw === 'object' ? normalizeObjectList(raw.studyMaterials) : [],
        recordedLectureUrl: typeof raw === 'object' ? String(raw.recordedLectureUrl || '') : '',
        recordedLectureTitle: typeof raw === 'object' ? String(raw.recordedLectureTitle || '') : '',
        additionalResources: typeof raw === 'object' ? normalizeObjectList(raw.additionalResources) : [],
        sortOrder: i + 1,
        modules: { connect: { id: createdModule.id } },
      },
    });
    topicIds.push(t.id);
  }
  
  if (topicIds.length) {
    await prisma.module.update({
      where: { id: createdModule.id },
      data: { topicOrder: topicIds },
    });
  }

  const nextOrder = Array.isArray(course.moduleOrder) && course.moduleOrder.length
    ? [...course.moduleOrder, createdModule.id]
    : [...course.modules.map((m) => m.id), createdModule.id];
  const teacherMap =
    course.moduleTeachers && typeof course.moduleTeachers === 'object' && !Array.isArray(course.moduleTeachers)
      ? { ...course.moduleTeachers }
      : {};
  if (facultyId) teacherMap[createdModule.id] = facultyId;

  await prisma.course.update({
    where: { id: course.id },
    data: { moduleOrder: nextOrder, moduleTeachers: teacherMap },
  });

  bustCourseCaches();
  res.status(201).json(await loadCourseStructure(course.id));
}));

// Update Module details or assign/clear teacher inside a Course
courseRouter.put('/:id/modules/:moduleId', asyncHandler(async (req, res) => {
  const course = await prisma.course.findUnique({ where: { id: req.params.id } });
  if (!course) return res.status(404).json({ message: 'Course not found' });

  const mod = await prisma.module.findUnique({
    where: { id: req.params.moduleId },
    include: { courses: { select: { id: true } } },
  });
  if (!mod) return res.status(404).json({ message: 'Module not found' });

  const modData = {};
  if (req.body.name !== undefined) modData.name = String(req.body.name).trim();
  if (req.body.code !== undefined) modData.code = String(req.body.code).trim();
  if (req.body.description !== undefined) {
    modData.description = String(req.body.description).trim();
    modData.remark = modData.description;
  }
  if (req.body.moduleNumber !== undefined) modData.moduleNumber = Math.max(1, Math.round(toNum(req.body.moduleNumber, mod.moduleNumber)));
  if (req.body.sortOrder !== undefined) modData.sortOrder = Math.round(toNum(req.body.sortOrder, mod.sortOrder));
  if (req.body.isActive !== undefined) modData.isActive = Boolean(req.body.isActive);
  if (Array.isArray(req.body.topicOrder)) modData.topicOrder = req.body.topicOrder.map((x) => String(x));

  const teacherMap =
    course.moduleTeachers && typeof course.moduleTeachers === 'object' && !Array.isArray(course.moduleTeachers)
      ? { ...course.moduleTeachers }
      : {};

  if (req.body.facultyId !== undefined || req.body.faculty !== undefined) {
    const nextFacultyId = req.body.facultyId !== undefined
      ? (req.body.facultyId ? String(req.body.facultyId) : null)
      : (req.body.faculty ? String(req.body.faculty) : null);

    // Keep per-course module teacher mapping so shared modules (e.g. M1-R5) don't collide across courses
    teacherMap[mod.id] = nextFacultyId;
    await prisma.course.update({
      where: { id: course.id },
      data: { moduleTeachers: teacherMap },
    });

    // Also reflect on module.facultyId if dedicated to this course or previously unassigned
    if ((mod.courses?.length || 0) <= 1 || mod.facultyId === null) {
      modData.facultyId = nextFacultyId;
    }
  }

  if (Object.keys(modData).length) {
    await prisma.module.update({ where: { id: mod.id }, data: modData });
  }

  bustCourseCaches();
  res.json(await loadCourseStructure(course.id));
}));

// Unlink Module from Course safely (only deletes orphaned dedicated Module if no other course/syllabus uses it)
courseRouter.delete('/:id/modules/:moduleId', asyncHandler(async (req, res) => {
  const course = await prisma.course.findUnique({ where: { id: req.params.id } });
  if (!course) return res.status(404).json({ message: 'Course not found' });

  const teacherMap =
    course.moduleTeachers && typeof course.moduleTeachers === 'object' && !Array.isArray(course.moduleTeachers)
      ? { ...course.moduleTeachers }
      : {};
  delete teacherMap[req.params.moduleId];

  const nextOrder = (course.moduleOrder || []).filter((mid) => mid !== req.params.moduleId);

  await prisma.course.update({
    where: { id: course.id },
    data: {
      modules: { disconnect: { id: req.params.moduleId } },
      moduleOrder: nextOrder,
      moduleTeachers: teacherMap,
    },
  });

  // Check if the module is now completely unused across courses & legacy syllabi
  const remaining = await prisma.module.findUnique({
    where: { id: req.params.moduleId },
    select: {
      id: true,
      _count: { select: { courses: true, syllabus: true } },
    },
  });
  if (remaining && remaining._count.courses === 0 && remaining._count.syllabus === 0) {
    await prisma.module.delete({ where: { id: remaining.id } }).catch(() => {});
  }

  bustCourseCaches();
  res.json(await loadCourseStructure(course.id));
}));

// Add a Topic directly under a Module inside a Course
courseRouter.post('/:id/modules/:moduleId/topics', asyncHandler(async (req, res) => {
  const mod = await prisma.module.findUnique({
    where: { id: req.params.moduleId },
    include: { topics: { select: { id: true } } },
  });
  if (!mod) return res.status(404).json({ message: 'Module not found' });

  const name = String(req.body.name || '').trim();
  if (!name) return res.status(400).json({ message: 'Topic name is required' });

  const shortDescription = String(req.body.shortDescription || req.body.remark || '').trim();
  const created = await prisma.topic.create({
    data: {
      name,
      shortDescription,
      remark: shortDescription,
      learningObjectives: String(req.body.learningObjectives || '').trim(),
      studyMaterials: normalizeObjectList(req.body.studyMaterials),
      recordedLectureUrl: String(req.body.recordedLectureUrl || '').trim(),
      recordedLectureTitle: String(req.body.recordedLectureTitle || '').trim(),
      additionalResources: normalizeObjectList(req.body.additionalResources),
      sortOrder: (mod.topicOrder?.length || mod.topics?.length || 0) + 1,
      modules: { connect: { id: mod.id } },
    },
  });

  const nextTopicOrder = Array.isArray(mod.topicOrder) && mod.topicOrder.length
    ? [...mod.topicOrder, created.id]
    : [...mod.topics.map((t) => t.id), created.id];

  await prisma.module.update({
    where: { id: mod.id },
    data: { topicOrder: nextTopicOrder },
  });

  bustCourseCaches();
  res.status(201).json(await loadCourseStructure(req.params.id));
}));

// Update a Topic inside a Module (with Copy-on-Write if legacy topic was shared across multiple modules)
courseRouter.put('/:id/modules/:moduleId/topics/:topicId', asyncHandler(async (req, res) => {
  const mod = await prisma.module.findUnique({ where: { id: req.params.moduleId } });
  if (!mod) return res.status(404).json({ message: 'Module not found' });

  const topic = await prisma.topic.findUnique({
    where: { id: req.params.topicId },
    include: {
      modules: { select: { id: true } },
      syllabi: { select: { id: true } },
    },
  });
  if (!topic) return res.status(404).json({ message: 'Topic not found' });

  const shortDesc = req.body.shortDescription !== undefined
    ? String(req.body.shortDescription).trim()
    : (req.body.remark !== undefined ? String(req.body.remark).trim() : topic.shortDescription);

  const fields = {
    name: req.body.name !== undefined ? String(req.body.name).trim() || topic.name : topic.name,
    shortDescription: shortDesc,
    remark: shortDesc,
    learningObjectives: req.body.learningObjectives !== undefined ? String(req.body.learningObjectives).trim() : topic.learningObjectives,
    studyMaterials: req.body.studyMaterials !== undefined ? normalizeObjectList(req.body.studyMaterials) : topic.studyMaterials,
    recordedLectureUrl: req.body.recordedLectureUrl !== undefined ? String(req.body.recordedLectureUrl).trim() : topic.recordedLectureUrl,
    recordedLectureTitle: req.body.recordedLectureTitle !== undefined ? String(req.body.recordedLectureTitle).trim() : topic.recordedLectureTitle,
    additionalResources: req.body.additionalResources !== undefined ? normalizeObjectList(req.body.additionalResources) : topic.additionalResources,
    sortOrder: req.body.sortOrder !== undefined ? Math.round(toNum(req.body.sortOrder, topic.sortOrder)) : topic.sortOrder,
    isActive: req.body.isActive !== undefined ? Boolean(req.body.isActive) : topic.isActive,
  };

  // Copy-on-write if multiple modules/syllabi reference the shared topic so legacy courses stay untouched
  const isShared = (topic.modules?.length || 0) > 1 || (topic.syllabi?.length || 0) > 0;
  if (isShared) {
    const cloned = await prisma.topic.create({
      data: {
        ...fields,
        modules: { connect: { id: mod.id } },
      },
    });
    const replacedOrder = (mod.topicOrder || []).map((tid) => (tid === topic.id ? cloned.id : tid));
    if (!replacedOrder.includes(cloned.id)) replacedOrder.push(cloned.id);

    await prisma.module.update({
      where: { id: mod.id },
      data: {
        topics: { disconnect: { id: topic.id } },
        topicOrder: replacedOrder,
      },
    });
  } else {
    await prisma.topic.update({ where: { id: topic.id }, data: fields });
  }

  bustCourseCaches();
  res.json(await loadCourseStructure(req.params.id));
}));

// Reorder topics cleanly inside a Module
courseRouter.put('/:id/modules/:moduleId/reorder-topics', asyncHandler(async (req, res) => {
  const mod = await prisma.module.findUnique({ where: { id: req.params.moduleId } });
  if (!mod) return res.status(404).json({ message: 'Module not found' });
  const topicOrder = Array.isArray(req.body.topicOrder) ? req.body.topicOrder.map((x) => String(x)) : [];

  await prisma.module.update({
    where: { id: mod.id },
    data: { topicOrder },
  });

  bustCourseCaches();
  res.json(await loadCourseStructure(req.params.id));
}));

// Remove a Topic from a Module safely (only deletes Topic record when orphaned)
courseRouter.delete('/:id/modules/:moduleId/topics/:topicId', asyncHandler(async (req, res) => {
  const mod = await prisma.module.findUnique({ where: { id: req.params.moduleId } });
  if (!mod) return res.status(404).json({ message: 'Module not found' });

  await prisma.module.update({
    where: { id: mod.id },
    data: {
      topics: { disconnect: { id: req.params.topicId } },
      topicOrder: (mod.topicOrder || []).filter((tid) => tid !== req.params.topicId),
    },
  });

  const remaining = await prisma.topic.findUnique({
    where: { id: req.params.topicId },
    select: { id: true, _count: { select: { modules: true, syllabi: true } } },
  });
  if (remaining && remaining._count.modules === 0 && remaining._count.syllabi === 0) {
    await prisma.topic.delete({ where: { id: remaining.id } }).catch(() => {});
  }

  bustCourseCaches();
  res.json(await loadCourseStructure(req.params.id));
}));

courseRouter.get('/:id', asyncHandler(async (req, res) => {
  const structure = await loadCourseStructure(req.params.id);
  if (!structure) return res.status(404).json({ message: 'Record not found' });
  res.json(structure);
}));

courseRouter.delete('/:id', asyncHandler(async (req, res) => {
  const course = await prisma.course.findUnique({
    where: { id: req.params.id },
    include: {
      modules: { select: { id: true } },
      _count: {
        select: {
          studentCourseFees: true,
          feePayments: true,
          examSchedules: true,
          examDetails: true,
          batches: true,
          batchStudents: true,
          seminarForms: true,
        },
      },
    },
  });
  if (!course) return res.status(404).json({ message: 'Course not found' });

  const blockers =
    course._count.studentCourseFees +
    course._count.feePayments +
    course._count.examSchedules +
    course._count.examDetails +
    course._count.batches +
    course._count.batchStudents;

  if (blockers > 0) {
    return res.status(400).json({
      message: 'Cannot delete this course because students, batches, fees, or exams are linked to it. Deactivate it instead.',
    });
  }

  const moduleIds = (course.modules || []).map((m) => m.id);
  await prisma.course.update({
    where: { id: course.id },
    data: {
      modules: { set: [] },
      enquiries: { set: [] },
    },
  });
  await prisma.course.delete({ where: { id: course.id } });

  for (const mid of moduleIds) {
    const mod = await prisma.module.findUnique({
      where: { id: mid },
      select: { id: true, _count: { select: { courses: true, syllabus: true } } },
    });
    if (mod && mod._count.courses === 0 && mod._count.syllabus === 0) {
      await prisma.module.delete({ where: { id: mod.id } }).catch(() => {});
    }
  }

  bustCourseCaches();
  res.json({ message: 'Course deleted successfully', id: course.id });
}));

// Keep full CRUD compatibility for Course create/edit/status/getById
courseRouter.use('/', createCrudRouter(prisma.course, {
  searchFields: ['name', 'fullName', 'shortName', 'category', 'eligibility'],
  include: DEEP_COURSE_INCLUDE,
  orderBy: { name: 'asc' },
  cachePrefix: 'courses',
  invalidateKeys: ['batches', 'exams', 'questions', 'student-portal'],
  buildFilter: (req) => {
    const filter = {};
    if (req.query.category) filter.category = String(req.query.category);
    return filter;
  },
  mapInput: (body, _req, isNew) => {
    const data = pickFields(body, [
      'name',
      'fullName',
      'shortName',
      'category',
      'thumbnailUrl',
      'description',
      'objectives',
      'duration',
      'eligibility',
      'remark',
      'isActive',
    ]);
    if (data.category !== undefined) data.category = String(data.category).trim() || 'General';
    else if (isNew) data.category = 'General';
    if (data.thumbnailUrl !== undefined) data.thumbnailUrl = String(data.thumbnailUrl || '').trim();
    if (data.description !== undefined) {
      data.description = String(data.description || '').trim();
      if (data.remark === undefined) data.remark = data.description;
    }
    if (data.objectives !== undefined) data.objectives = String(data.objectives || '').trim();

    if (body.whatYouWillLearn !== undefined) data.whatYouWillLearn = parseStringList(body.whatYouWillLearn);
    if (body.outcomes !== undefined) data.outcomes = parseStringList(body.outcomes);
    if (Array.isArray(body.moduleOrder)) data.moduleOrder = body.moduleOrder.map((x) => String(x));
    if (body.moduleTeachers && typeof body.moduleTeachers === 'object' && !Array.isArray(body.moduleTeachers)) {
      data.moduleTeachers = body.moduleTeachers;
    }

    assignFk(data, body, 'offerType');
    assignFk(data, body, 'leadFaculty');

    if (body.noOfSemester !== undefined) data.noOfSemester = Math.max(1, Math.round(toNum(body.noOfSemester, 1)));
    if (body.noOfInstallment !== undefined) data.noOfInstallment = Math.max(1, Math.round(toNum(body.noOfInstallment, 1)));
    if (body.fee !== undefined) data.fee = toNum(body.fee, 0);
    if (body.discount !== undefined) data.discount = toNum(body.discount, 0);
    if (body.discountPercent !== undefined) data.discountPercent = toNum(body.discountPercent, 0);
    if (body.admissionFee !== undefined) data.admissionFee = toNum(body.admissionFee, 0);
    if (body.examFee !== undefined) data.examFee = toNum(body.examFee, 0);
    if (body.registrationFee !== undefined) data.registrationFee = toNum(body.registrationFee, 0);

    const fee = data.fee ?? 0;
    const discount = data.discount ?? 0;
    const discountPercent = data.discountPercent ?? 0;
    const computedDiscount = discount > 0 ? discount : Math.round((fee * discountPercent) / 100);
    if (body.fee !== undefined || body.discount !== undefined || body.discountPercent !== undefined || body.actualFee !== undefined) {
      data.actualFee = Math.max(0, toNum(body.actualFee, fee - computedDiscount));
    }

    if (Array.isArray(body.modules)) {
      data.modules = relMany(body.modules, isNew);
    }
    return data;
  },
}));

export const moduleRouter = createCrudRouter(prisma.module, {
  searchFields: ['name', 'code', 'description', 'remark'],
  include: {
    syllabus: { select: { id: true, name: true } },
    topics: { select: { id: true, name: true } },
    faculty: { select: { id: true, name: true, roleType: true } },
  },
  orderBy: [{ sortOrder: 'asc' }, { moduleNumber: 'asc' }, { name: 'asc' }],
  cachePrefix: 'modules',
  invalidateKeys: ['courses', 'student-portal'],
  mapInput: (body, _req, isNew) => {
    const data = pickFields(body, ['name', 'code', 'description', 'remark', 'isActive']);
    if (body.moduleNumber !== undefined) data.moduleNumber = Math.round(toNum(body.moduleNumber, 1));
    if (body.sortOrder !== undefined) data.sortOrder = Math.round(toNum(body.sortOrder, 1));
    assignFk(data, body, 'faculty');
    if (Array.isArray(body.syllabus)) data.syllabus = relMany(body.syllabus, isNew);
    if (Array.isArray(body.topics)) data.topics = relMany(body.topics, isNew);
    return data;
  },
});

export const syllabusRouter = createCrudRouter(prisma.syllabus, {
  searchFields: ['name', 'remark'],
  include: { topics: { select: { id: true, name: true } } },
  orderBy: { name: 'asc' },
  cachePrefix: 'syllabus',
  invalidateKeys: ['modules', 'courses'],
  mapInput: (body, _req, isNew) => {
    const data = pickFields(body, ['name', 'remark', 'isActive']);
    if (Array.isArray(body.topics)) data.topics = relMany(body.topics, isNew);
    return data;
  },
});

export const topicRouter = createCrudRouter(prisma.topic, {
  searchFields: ['name', 'shortDescription', 'remark'],
  orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
  cachePrefix: 'topics',
  invalidateKeys: ['syllabus', 'modules', 'courses', 'student-portal'],
  mapInput: (body) => {
    const data = pickFields(body, ['name', 'shortDescription', 'learningObjectives', 'recordedLectureUrl', 'recordedLectureTitle', 'remark', 'isActive']);
    if (body.studyMaterials !== undefined) data.studyMaterials = normalizeObjectList(body.studyMaterials);
    if (body.additionalResources !== undefined) data.additionalResources = normalizeObjectList(body.additionalResources);
    if (body.sortOrder !== undefined) data.sortOrder = Math.round(toNum(body.sortOrder, 1));
    return data;
  },
});

export const offerTypeRouter = createCrudRouter(prisma.offerType, {
  searchFields: ['name', 'remark'],
  orderBy: { name: 'asc' },
  cachePrefix: 'offerTypes',
  invalidateKeys: ['courses'],
  mapInput: (body) => pickFields(body, ['name', 'remark', 'isActive']),
});