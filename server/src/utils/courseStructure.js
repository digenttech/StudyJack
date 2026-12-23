import { prisma } from '../config/db.js';
import { formatApi } from './prismaFormat.js';

export const parseStringList = (val) => {
  if (Array.isArray(val)) {
    return val.map((x) => String(x || '').trim()).filter(Boolean);
  }
  if (typeof val === 'string') {
    return val
      .split(/\r?\n/)
      .map((x) => x.trim())
      .filter(Boolean);
  }
  return [];
};

export const normalizeObjectList = (val) => {
  if (!Array.isArray(val)) return [];
  return val
    .filter((item) => item && typeof item === 'object')
    .map((item) => ({
      title: String(item.title || item.name || item.fileName || 'Resource').trim(),
      url: String(item.url || '').trim(),
      fileName: String(item.fileName || '').trim(),
      fileType: String(item.fileType || item.type || '').trim(),
      type: String(item.type || item.fileType || '').trim(),
      size: item.size ? Number(item.size) : undefined,
    }))
    .filter((item) => item.title || item.url);
};

export const sortByIdOrder = (items = [], orderIds = [], fallbackCmp = null) => {
  const indexMap = new Map();
  if (Array.isArray(orderIds)) {
    orderIds.forEach((id, idx) => indexMap.set(String(id), idx));
  }
  const sorted = [...items];
  sorted.sort((a, b) => {
    const ai = indexMap.has(a.id) ? indexMap.get(a.id) : Number.MAX_SAFE_INTEGER;
    const bi = indexMap.has(b.id) ? indexMap.get(b.id) : Number.MAX_SAFE_INTEGER;
    if (ai !== bi) return ai - bi;
    return fallbackCmp ? fallbackCmp(a, b) : 0;
  });
  return sorted;
};

export const getTeachingStaff = async () => {
  const users = await prisma.user.findMany({
    where: {
      isActive: true,
      roleType: { in: ['Faculty', 'BranchHead', 'Admin'] },
    },
    select: {
      id: true,
      name: true,
      roleType: true,
      mobile: true,
      email: true,
      backColor: true,
    },
    orderBy: { name: 'asc' },
  });

  const priority = { Faculty: 0, BranchHead: 1, Admin: 2 };
  users.sort((a, b) => {
    const pa = priority[a.roleType] ?? 9;
    const pb = priority[b.roleType] ?? 9;
    if (pa !== pb) return pa - pb;
    return a.name.localeCompare(b.name);
  });

  return formatApi(users);
};

export const DEEP_COURSE_INCLUDE = {
  offerType: { select: { id: true, name: true } },
  leadFaculty: { select: { id: true, name: true, roleType: true, mobile: true, email: true, backColor: true } },
  modules: {
    include: {
      faculty: { select: { id: true, name: true, roleType: true, mobile: true, email: true, backColor: true } },
      topics: {
        orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
      },
      syllabus: {
        include: {
          topics: {
            orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
          },
        },
      },
    },
  },
};

export async function formatCourseStructure(courseRow) {
  if (!courseRow) return null;

  const teacherMapRaw =
    courseRow.moduleTeachers && typeof courseRow.moduleTeachers === 'object' && !Array.isArray(courseRow.moduleTeachers)
      ? courseRow.moduleTeachers
      : {};

  // Fetch any teacher users referenced by per-course moduleTeachers map
  const extraTeacherIds = Array.from(
    new Set(
      Object.values(teacherMapRaw)
        .filter((id) => typeof id === 'string' && id.trim())
        .map((id) => id.trim())
    )
  );
  const teacherLookup = new Map();
  if (courseRow.leadFaculty) teacherLookup.set(courseRow.leadFaculty.id, formatApi(courseRow.leadFaculty));
  for (const m of courseRow.modules || []) {
    if (m.faculty) teacherLookup.set(m.faculty.id, formatApi(m.faculty));
  }
  const missingIds = extraTeacherIds.filter((id) => !teacherLookup.has(id));
  if (missingIds.length) {
    const fetched = await prisma.user.findMany({
      where: { id: { in: missingIds }, isActive: true },
      select: { id: true, name: true, roleType: true, mobile: true, email: true, backColor: true },
    });
    for (const u of fetched) teacherLookup.set(u.id, formatApi(u));
  }

  const orderedModules = sortByIdOrder(
    courseRow.modules || [],
    courseRow.moduleOrder,
    (a, b) => (a.sortOrder - b.sortOrder) || (a.moduleNumber - b.moduleNumber) || a.name.localeCompare(b.name)
  );

  let totalTopicCount = 0;
  const facultyAssignmentsMap = new Map();

  if (courseRow.leadFaculty) {
    facultyAssignmentsMap.set(courseRow.leadFaculty.id, {
      ...formatApi(courseRow.leadFaculty),
      roles: ['Course Lead Teacher'],
    });
  }

  const structuredModules = orderedModules.map((mod, idx) => {
    // Combine direct topics + fallback legacy syllabus topics without duplicates
    const topicById = new Map();
    for (const t of mod.topics || []) topicById.set(t.id, t);
    for (const syl of mod.syllabus || []) {
      for (const t of syl.topics || []) {
        if (!topicById.has(t.id)) topicById.set(t.id, t);
      }
    }

    const orderedTopics = sortByIdOrder(
      Array.from(topicById.values()),
      mod.topicOrder,
      (a, b) => (a.sortOrder - b.sortOrder) || a.name.localeCompare(b.name)
    ).map((t, tIdx) => ({
      ...formatApi(t),
      shortDescription: t.shortDescription || t.remark || '',
      learningObjectives: t.learningObjectives || '',
      studyMaterials: normalizeObjectList(t.studyMaterials),
      additionalResources: normalizeObjectList(t.additionalResources),
      orderIndex: tIdx + 1,
    }));

    totalTopicCount += orderedTopics.length;

    const overrideId = Object.prototype.hasOwnProperty.call(teacherMapRaw, mod.id) ? teacherMapRaw[mod.id] : undefined;
    let assignedTeacher = null;
    if (overrideId === null || overrideId === '') {
      // Explicit course-level clear overrides default module faculty only if explicitly set null
      assignedTeacher = overrideId === null ? null : (mod.faculty ? formatApi(mod.faculty) : null);
    } else if (typeof overrideId === 'string') {
      assignedTeacher = teacherLookup.get(overrideId) || null;
    } else if (mod.faculty) {
      assignedTeacher = formatApi(mod.faculty);
    }

    if (assignedTeacher) {
      const existing = facultyAssignmentsMap.get(assignedTeacher.id);
      const subjectLabel = `${mod.code || `M${mod.moduleNumber || idx + 1}`}: ${mod.name}`;
      if (existing) {
        if (!existing.roles.includes(subjectLabel)) existing.roles.push(subjectLabel);
      } else {
        facultyAssignmentsMap.set(assignedTeacher.id, {
          ...assignedTeacher,
          roles: [subjectLabel],
        });
      }
    }

    const { topics: _rawTopics, syllabus: _rawSyl, ...modRest } = mod;
    return {
      ...formatApi(modRest),
      code: mod.code || `M${mod.moduleNumber || idx + 1}`,
      description: mod.description || mod.remark || '',
      orderIndex: idx + 1,
      faculty: assignedTeacher,
      facultyId: assignedTeacher?.id || null,
      topics: orderedTopics,
      topicCount: orderedTopics.length,
    };
  });

  const baseCourse = formatApi({
    ...courseRow,
    modules: undefined,
  });

  return {
    ...baseCourse,
    description: courseRow.description || courseRow.remark || '',
    objectives: courseRow.objectives || '',
    whatYouWillLearn: parseStringList(courseRow.whatYouWillLearn),
    outcomes: parseStringList(courseRow.outcomes),
    moduleTeachers: teacherMapRaw,
    moduleOrder: orderedModules.map((m) => m.id),
    modules: structuredModules,
    moduleCount: structuredModules.length,
    topicCount: totalTopicCount,
    assignedFacultyList: Array.from(facultyAssignmentsMap.values()),
  };
}

export async function loadCourseStructure(courseId) {
  const row = await prisma.course.findUnique({
    where: { id: courseId },
    include: DEEP_COURSE_INCLUDE,
  });
  return formatCourseStructure(row);
}

