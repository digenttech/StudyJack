import mongoose from 'mongoose';
import { Models, newId } from '../models/index.js';

const { ObjectId } = mongoose.Types;
const isHex24 = (v) => typeof v === 'string' && /^[0-9a-fA-F]{24}$/.test(v);
const toIdCandidates = (v) => {
  if (v === null || v === undefined) return [v];
  if (v instanceof ObjectId) return [v, String(v)];
  if (isHex24(v)) return [v, new ObjectId(v)];
  return [v];
};
const idStr = (v) => (v === null || v === undefined ? v : String(v));

/**
 * Relation metadata mapping every model's relation field to its MongoDB backing.
 * Types:
 *  - 'fk':      document stores `fk` String; target's `_id` matches it (1:1 or N:1)
 *  - 'hasMany': target document stores `foreignKey` String matching this `_id` (1:N)
 *  - 'm2m':     document stores `localIds` String[] (M:N)
 *  - 'm2mRev':  target document stores `foreignIds` String[] containing this `_id` (reverse M:N)
 */
const RELATIONS = {
  centre: {
    users: { type: 'hasMany', target: 'user', foreignKey: 'centreId' },
    enquiries: { type: 'hasMany', target: 'enquiry', foreignKey: 'centreId' },
    seminarForms: { type: 'hasMany', target: 'seminarForm', foreignKey: 'centreId' },
    students: { type: 'hasMany', target: 'student', foreignKey: 'centreId' },
    formAllocations: { type: 'hasMany', target: 'formAllocation', foreignKey: 'centreId' },
    batchDays: { type: 'hasMany', target: 'batchDay', foreignKey: 'centreId' },
    classRooms: { type: 'hasMany', target: 'classRoom', foreignKey: 'centreId' },
    timeSchedules: { type: 'hasMany', target: 'timeSchedule', foreignKey: 'centreId' },
    batches: { type: 'hasMany', target: 'batch', foreignKey: 'centreId' },
    attendances: { type: 'hasMany', target: 'attendance', foreignKey: 'centreId' },
    feePayments: { type: 'hasMany', target: 'feePayment', foreignKey: 'centreId' },
    paymentTransactions: { type: 'hasMany', target: 'paymentTransaction', foreignKey: 'centreId' },
    examSchedules: { type: 'hasMany', target: 'examSchedule', foreignKey: 'centreId' },
    examDetails: { type: 'hasMany', target: 'examDetail', foreignKey: 'centreId' },
    placements: { type: 'hasMany', target: 'placement', foreignKey: 'centreId' },
    interviewTrainings: { type: 'hasMany', target: 'interviewTraining', foreignKey: 'centreId' },
  },
  user: {
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    enquiry: { type: 'fk', target: 'enquiry', fk: 'enquiryId' },
    student: { type: 'fk', target: 'student', fk: 'studentId' },
    facultyBatches: { type: 'hasMany', target: 'batch', foreignKey: 'facultyId' },
    leadCourses: { type: 'hasMany', target: 'course', foreignKey: 'leadFacultyId' },
    teachingModules: { type: 'hasMany', target: 'module', foreignKey: 'facultyId' },
  },
  offerType: {
    courses: { type: 'hasMany', target: 'course', foreignKey: 'offerTypeId' },
  },
  topic: {
    syllabi: { type: 'm2m', target: 'syllabus', localIds: 'syllabusIds', mirrorIds: 'topicIds' },
    modules: { type: 'm2m', target: 'module', localIds: 'moduleIds', mirrorIds: 'topicIds' },
  },
  syllabus: {
    topics: { type: 'm2m', target: 'topic', localIds: 'topicIds', mirrorIds: 'syllabusIds' },
    modules: { type: 'm2m', target: 'module', localIds: 'moduleIds', mirrorIds: 'syllabusIds' },
  },
  module: {
    faculty: { type: 'fk', target: 'user', fk: 'facultyId' },
    syllabus: { type: 'm2m', target: 'syllabus', localIds: 'syllabusIds', mirrorIds: 'moduleIds' },
    topics: { type: 'm2m', target: 'topic', localIds: 'topicIds', mirrorIds: 'moduleIds' },
    courses: { type: 'm2m', target: 'course', localIds: 'courseIds', mirrorIds: 'moduleIds' },
  },
  course: {
    leadFaculty: { type: 'fk', target: 'user', fk: 'leadFacultyId' },
    offerType: { type: 'fk', target: 'offerType', fk: 'offerTypeId' },
    modules: { type: 'm2m', target: 'module', localIds: 'moduleIds', mirrorIds: 'courseIds' },
    applicationMappings: { type: 'hasMany', target: 'applicationMapping', foreignKey: 'courseId' },
    enquiries: { type: 'm2mRev', target: 'enquiry', foreignIds: 'courseIds' },
    seminarForms: { type: 'hasMany', target: 'seminarForm', foreignKey: 'defaultCourseId' },
    studentCourseFees: { type: 'hasMany', target: 'studentCourseFee', foreignKey: 'courseId' },
    batches: { type: 'm2mRev', target: 'batch', foreignIds: 'courseIds' },
    batchStudents: { type: 'hasMany', target: 'batchStudent', foreignKey: 'courseId' },
    feePayments: { type: 'hasMany', target: 'feePayment', foreignKey: 'courseId' },
    paymentTransactions: { type: 'hasMany', target: 'paymentTransaction', foreignKey: 'courseId' },
    coupons: { type: 'hasMany', target: 'coupon', foreignKey: 'courseId' },
    questions: { type: 'hasMany', target: 'question', foreignKey: 'courseId' },
    examSchedules: { type: 'hasMany', target: 'examSchedule', foreignKey: 'courseId' },
    examDetails: { type: 'hasMany', target: 'examDetail', foreignKey: 'courseId' },
    placements: { type: 'hasMany', target: 'placement', foreignKey: 'courseId' },
    interviewTrainings: { type: 'hasMany', target: 'interviewTraining', foreignKey: 'courseId' },
  },
  application: {
    createdBy: { type: 'fk', target: 'user', fk: 'createdById' },
    modifiedBy: { type: 'fk', target: 'user', fk: 'modifiedById' },
    mappings: { type: 'm2m', target: 'applicationMapping', localIds: 'mappingIds', mirrorIds: 'applicationIds' },
    questions: { type: 'hasMany', target: 'question', foreignKey: 'applicationId' },
  },
  applicationMapping: {
    course: { type: 'fk', target: 'course', fk: 'courseId' },
    applications: { type: 'm2m', target: 'application', localIds: 'applicationIds', mirrorIds: 'mappingIds' },
  },
  enquiry: {
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    courses: { type: 'm2m', target: 'course', localIds: 'courseIds' },
    followUps: { type: 'hasMany', target: 'enquiryFollowUp', foreignKey: 'enquiryId' },
    seminarResponses: { type: 'hasMany', target: 'seminarResponse', foreignKey: 'enquiryId' },
    students: { type: 'hasMany', target: 'student', foreignKey: 'enquiryId' },
    users: { type: 'hasMany', target: 'user', foreignKey: 'enquiryId' },
    paymentTransactions: { type: 'hasMany', target: 'paymentTransaction', foreignKey: 'enquiryId' },
  },
  enquiryFollowUp: {
    enquiry: { type: 'fk', target: 'enquiry', fk: 'enquiryId' },
  },
  seminarForm: {
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    defaultCourse: { type: 'fk', target: 'course', fk: 'defaultCourseId' },
    responses: { type: 'hasMany', target: 'seminarResponse', foreignKey: 'seminarFormId' },
  },
  seminarResponse: {
    seminarForm: { type: 'fk', target: 'seminarForm', fk: 'seminarFormId' },
    enquiry: { type: 'fk', target: 'enquiry', fk: 'enquiryId' },
  },
  student: {
    enquiry: { type: 'fk', target: 'enquiry', fk: 'enquiryId' },
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    courseFees: { type: 'hasMany', target: 'studentCourseFee', foreignKey: 'studentId' },
    batchEnrollments: { type: 'hasMany', target: 'batchStudent', foreignKey: 'studentId' },
    attendanceEntries: { type: 'hasMany', target: 'attendanceEntry', foreignKey: 'studentId' },
    feePayments: { type: 'hasMany', target: 'feePayment', foreignKey: 'studentId' },
    paymentTransactions: { type: 'hasMany', target: 'paymentTransaction', foreignKey: 'studentId' },
    examSchedules: { type: 'hasMany', target: 'examSchedule', foreignKey: 'studentId' },
    examDetails: { type: 'hasMany', target: 'examDetail', foreignKey: 'studentId' },
    placements: { type: 'hasMany', target: 'placement', foreignKey: 'studentId' },
    interviewTrainings: { type: 'hasMany', target: 'interviewTraining', foreignKey: 'studentId' },
    users: { type: 'hasMany', target: 'user', foreignKey: 'studentId' },
  },
  studentCourseFee: {
    student: { type: 'fk', target: 'student', fk: 'studentId' },
    course: { type: 'fk', target: 'course', fk: 'courseId' },
  },
  formAllocation: {
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
  },
  batchDay: {
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    batches: { type: 'hasMany', target: 'batch', foreignKey: 'batchDaysId' },
  },
  classRoom: {
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    batches: { type: 'hasMany', target: 'batch', foreignKey: 'classRoomId' },
  },
  timeSchedule: {
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    batches: { type: 'hasMany', target: 'batch', foreignKey: 'timeScheduleId' },
  },
  batch: {
    batchDays: { type: 'fk', target: 'batchDay', fk: 'batchDaysId' },
    timeSchedule: { type: 'fk', target: 'timeSchedule', fk: 'timeScheduleId' },
    classRoom: { type: 'fk', target: 'classRoom', fk: 'classRoomId' },
    faculty: { type: 'fk', target: 'user', fk: 'facultyId' },
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    courses: { type: 'm2m', target: 'course', localIds: 'courseIds' },
    students: { type: 'hasMany', target: 'batchStudent', foreignKey: 'batchId' },
    syllabusProgress: { type: 'hasMany', target: 'batchSyllabusProgress', foreignKey: 'batchId' },
    attendances: { type: 'hasMany', target: 'attendance', foreignKey: 'batchId' },
  },
  batchStudent: {
    batch: { type: 'fk', target: 'batch', fk: 'batchId' },
    student: { type: 'fk', target: 'student', fk: 'studentId' },
    course: { type: 'fk', target: 'course', fk: 'courseId' },
  },
  batchSyllabusProgress: {
    batch: { type: 'fk', target: 'batch', fk: 'batchId' },
  },
  attendance: {
    batch: { type: 'fk', target: 'batch', fk: 'batchId' },
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    entries: { type: 'hasMany', target: 'attendanceEntry', foreignKey: 'attendanceId' },
  },
  attendanceEntry: {
    attendance: { type: 'fk', target: 'attendance', fk: 'attendanceId' },
    student: { type: 'fk', target: 'student', fk: 'studentId' },
  },
  feePayment: {
    student: { type: 'fk', target: 'student', fk: 'studentId' },
    course: { type: 'fk', target: 'course', fk: 'courseId' },
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    examSchedules: { type: 'hasMany', target: 'examSchedule', foreignKey: 'feeReceiptId' },
    examDetails: { type: 'hasMany', target: 'examDetail', foreignKey: 'feeReceiptId' },
    transactions: { type: 'hasMany', target: 'paymentTransaction', foreignKey: 'feePaymentId' },
  },
  paymentTransaction: {
    student: { type: 'fk', target: 'student', fk: 'studentId' },
    enquiry: { type: 'fk', target: 'enquiry', fk: 'enquiryId' },
    course: { type: 'fk', target: 'course', fk: 'courseId' },
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    feePayment: { type: 'fk', target: 'feePayment', fk: 'feePaymentId' },
  },
  coupon: {
    course: { type: 'fk', target: 'course', fk: 'courseId' },
  },
  question: {
    application: { type: 'fk', target: 'application', fk: 'applicationId' },
    course: { type: 'fk', target: 'course', fk: 'courseId' },
    examAnswers: { type: 'hasMany', target: 'examAnswer', foreignKey: 'questionId' },
  },
  examSchedule: {
    student: { type: 'fk', target: 'student', fk: 'studentId' },
    course: { type: 'fk', target: 'course', fk: 'courseId' },
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    feeReceipt: { type: 'fk', target: 'feePayment', fk: 'feeReceiptId' },
    answers: { type: 'hasMany', target: 'examAnswer', foreignKey: 'examScheduleId' },
  },
  examAnswer: {
    examSchedule: { type: 'fk', target: 'examSchedule', fk: 'examScheduleId' },
    question: { type: 'fk', target: 'question', fk: 'questionId' },
  },
  examDetail: {
    student: { type: 'fk', target: 'student', fk: 'studentId' },
    course: { type: 'fk', target: 'course', fk: 'courseId' },
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
    feeReceipt: { type: 'fk', target: 'feePayment', fk: 'feeReceiptId' },
  },
  placement: {
    student: { type: 'fk', target: 'student', fk: 'studentId' },
    course: { type: 'fk', target: 'course', fk: 'courseId' },
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
  },
  interviewTraining: {
    student: { type: 'fk', target: 'student', fk: 'studentId' },
    course: { type: 'fk', target: 'course', fk: 'courseId' },
    centre: { type: 'fk', target: 'centre', fk: 'centreId' },
  },
};

const escapeRegex = (s) => String(s).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const mapKey = (k) => (k === 'id' ? '_id' : k);

const isPlainObj = (v) =>
  v !== null && typeof v === 'object' && !Array.isArray(v) && !(v instanceof Date) && !(v instanceof RegExp);

const normalizeDoc = (doc) => {
  if (!doc) return null;
  const plain = typeof doc.toObject === 'function' ? doc.toObject({ virtuals: true }) : { ...doc };
  if (plain._id !== undefined) {
    plain._id = idStr(plain._id);
    plain.id = plain._id;
  } else if (plain.id !== undefined) {
    plain.id = idStr(plain.id);
  }
  return plain;
};

const toMongoSort = (orderBy) => {
  if (!orderBy) return undefined;
  const list = Array.isArray(orderBy) ? orderBy : [orderBy];
  const sort = {};
  for (const item of list) {
    if (!item || typeof item !== 'object') continue;
    for (const [k, v] of Object.entries(item)) {
      if (v === 'asc' || v === 1) sort[mapKey(k)] = 1;
      else if (v === 'desc' || v === -1) sort[mapKey(k)] = -1;
      else if (isPlainObj(v) && v.sort) sort[mapKey(k)] = v.sort === 'desc' ? -1 : 1;
    }
  }
  return Object.keys(sort).length ? sort : undefined;
};

async function translateWhere(modelKey, where) {
  if (!where || typeof where !== 'object') return {};
  const rels = RELATIONS[modelKey] || {};
  const out = {};
  const andList = [];

  for (const [rawKey, val] of Object.entries(where)) {
    if (val === undefined) continue;

    if (rawKey === 'AND') {
      const items = Array.isArray(val) ? val : [val];
      for (const item of items) {
        const sub = await translateWhere(modelKey, item);
        if (Object.keys(sub).length) andList.push(sub);
      }
      continue;
    }
    if (rawKey === 'OR') {
      const items = Array.isArray(val) ? val : [val];
      const mapped = [];
      for (const item of items) mapped.push(await translateWhere(modelKey, item));
      if (mapped.length) andList.push({ $or: mapped });
      continue;
    }
    if (rawKey === 'NOT') {
      const items = Array.isArray(val) ? val : [val];
      for (const item of items) {
        const sub = await translateWhere(modelKey, item);
        if (Object.keys(sub).length) andList.push({ $nor: [sub] });
      }
      continue;
    }

    // Compound unique keys like { courseId_semester: { courseId, semester } } or { batchId_dateKey: { ... } }
    if (rawKey.includes('_') && isPlainObj(val) && !Models[modelKey].schema.path(rawKey)) {
      const sub = await translateWhere(modelKey, val);
      Object.assign(out, sub);
      continue;
    }

    // Relation filters (`some`, `none`, `every`, `is`, `isNot`)
    if (rels[rawKey] && isPlainObj(val)) {
      const rel = rels[rawKey];
      const targetModel = Models[rel.target];
      if (rel.type === 'fk') {
        const sub = await translateWhere(rel.target, val.is || val);
        const ids = (await targetModel.find(sub, { _id: 1 }).lean()).map((d) => d._id);
        out[rel.fk] = { $in: ids };
        continue;
      }
      if (rel.type === 'm2m') {
        if (val.some) {
          const sub = await translateWhere(rel.target, val.some);
          const ids = (await targetModel.find(sub, { _id: 1 }).lean()).map((d) => d._id);
          out[rel.localIds] = { $in: ids };
          continue;
        }
        if (val.none) {
          const sub = await translateWhere(rel.target, val.none);
          const ids = (await targetModel.find(sub, { _id: 1 }).lean()).map((d) => d._id);
          out[rel.localIds] = { $nin: ids };
          continue;
        }
      }
      if (rel.type === 'hasMany') {
        if (val.some) {
          const sub = await translateWhere(rel.target, val.some);
          const ids = (await targetModel.find(sub, { [rel.foreignKey]: 1 }).lean()).map((d) => d[rel.foreignKey]);
          andList.push({ _id: { $in: ids } });
          continue;
        }
        if (val.none) {
          const sub = await translateWhere(rel.target, val.none);
          const ids = (await targetModel.find(sub, { [rel.foreignKey]: 1 }).lean()).map((d) => d[rel.foreignKey]);
          andList.push({ _id: { $nin: ids } });
          continue;
        }
      }
      continue;
    }

    const key = mapKey(rawKey);
    const isIdField = key === '_id' || key.endsWith('Id') || key.endsWith('Ids');

    if (val === null) {
      out[key] = null;
      continue;
    }

    if (isPlainObj(val)) {
      const cond = {};
      const ins = val.mode === 'insensitive' ? 'i' : '';
      if ('equals' in val) {
        if (val.equals === null) {
          out[key] = null;
          continue;
        }
        if (ins && typeof val.equals === 'string') {
          cond.$regex = `^${escapeRegex(val.equals)}$`;
          cond.$options = 'i';
        } else if (isIdField) {
          cond.$in = toIdCandidates(val.equals);
        } else {
          cond.$eq = val.equals;
        }
      }
      if ('contains' in val && val.contains !== undefined) {
        cond.$regex = escapeRegex(val.contains);
        if (ins) cond.$options = 'i';
      }
      if ('startsWith' in val && val.startsWith !== undefined) {
        cond.$regex = `^${escapeRegex(val.startsWith)}`;
        if (ins) cond.$options = 'i';
      }
      if ('endsWith' in val && val.endsWith !== undefined) {
        cond.$regex = `${escapeRegex(val.endsWith)}$`;
        if (ins) cond.$options = 'i';
      }
      if ('in' in val) {
        cond.$in = isIdField ? (val.in || []).flatMap(toIdCandidates) : (val.in || []);
      }
      if ('notIn' in val) {
        cond.$nin = isIdField ? (val.notIn || []).flatMap(toIdCandidates) : (val.notIn || []);
      }
      if ('gt' in val && val.gt !== undefined) cond.$gt = val.gt;
      if ('gte' in val && val.gte !== undefined) cond.$gte = val.gte;
      if ('lt' in val && val.lt !== undefined) cond.$lt = val.lt;
      if ('lte' in val && val.lte !== undefined) cond.$lte = val.lte;
      if ('has' in val) cond.$eq = val.has;
      if ('hasSome' in val) cond.$in = val.hasSome || [];
      if ('not' in val) {
        if (val.not === null) cond.$ne = null;
        else if (isPlainObj(val.not) && 'equals' in val.not) cond.$ne = val.not.equals;
        else cond.$ne = val.not;
      }
      if (Object.keys(cond).length) out[key] = cond;
      continue;
    }

    if (isIdField && (isHex24(val) || val instanceof ObjectId)) {
      out[key] = { $in: toIdCandidates(val) };
    } else {
      out[key] = val;
    }
  }

  if (andList.length === 0) return out;
  if (Object.keys(out).length) andList.unshift(out);
  return { $and: andList };
}

function applySelect(doc, select) {
  if (!doc || !select) return doc;
  const out = {};
  for (const [k, v] of Object.entries(select)) {
    if (!v) continue;
    if (k === '_count') {
      out._count = doc._count;
      continue;
    }
    if (k in doc) out[k] = doc[k];
  }
  if (select.id && out.id === undefined && doc._id !== undefined) out.id = doc._id;
  return out;
}

async function hydrateDocs(modelKey, docs, include, select) {
  if (!docs || docs.length === 0) return docs;
  const normalized = docs.map(normalizeDoc);
  const spec = include || select;
  if (!spec) return normalized;

  const rels = RELATIONS[modelKey] || {};
  const countSpec = spec._count?.select;

  // Hydrate _count and all requested relations in parallel (avoids sequential Atlas RTT waterfalls)
  const tasks = [];

  if (countSpec) {
    const ids = normalized.map((d) => d._id);
    const idCandidates = ids.flatMap(toIdCandidates);
    for (const d of normalized) d._count = {};
    for (const [relName, enabled] of Object.entries(countSpec)) {
      if (!enabled) continue;
      const rel = rels[relName];
      if (!rel) continue;
      if (rel.type === 'hasMany') {
        tasks.push(
          Models[rel.target]
            .aggregate([
              { $match: { [rel.foreignKey]: { $in: idCandidates } } },
              { $group: { _id: `$${rel.foreignKey}`, count: { $sum: 1 } } },
            ])
            .then((grouped) => {
              const cmap = new Map(grouped.map((g) => [idStr(g._id), g.count]));
              for (const d of normalized) d._count[relName] = cmap.get(idStr(d._id)) || 0;
            })
        );
      } else if (rel.type === 'm2m') {
        for (const d of normalized) d._count[relName] = (d[rel.localIds] || []).length;
      }
    }
  }

  for (const [field, fieldSpec] of Object.entries(spec)) {
    if (!fieldSpec || field === '_count') continue;
    const rel = rels[field];
    if (!rel) continue;

    const subOpts = fieldSpec === true ? {} : fieldSpec;
    const targetModel = Models[rel.target];

    if (rel.type === 'fk') {
      const fkIds = Array.from(new Set(normalized.map((d) => idStr(d[rel.fk])).filter(Boolean)));
      if (fkIds.length === 0) {
        for (const d of normalized) d[field] = null;
        continue;
      }
      tasks.push(
        (async () => {
          const rawChildren = await targetModel.collection
            .find({ _id: { $in: fkIds.flatMap(toIdCandidates) } })
            .toArray();
          const hydrated = await hydrateDocs(rel.target, rawChildren, subOpts.include, subOpts.select);
          const map = new Map(hydrated.map((c) => [idStr(c._id), c]));
          for (const d of normalized) d[field] = d[rel.fk] ? map.get(idStr(d[rel.fk])) || null : null;
        })()
      );
      continue;
    }

    if (rel.type === 'm2m') {
      const allIds = Array.from(new Set(normalized.flatMap((d) => (d[rel.localIds] || []).map(idStr)).filter(Boolean)));
      if (allIds.length === 0) {
        for (const d of normalized) d[field] = [];
        continue;
      }
      tasks.push(
        (async () => {
          const subWhere = await translateWhere(rel.target, subOpts.where);
          const idMatch = { _id: { $in: allIds.flatMap(toIdCandidates) } };
          const match = Object.keys(subWhere).length ? { $and: [idMatch, subWhere] } : idMatch;
          let cursor = targetModel.collection.find(match);
          const sort = toMongoSort(subOpts.orderBy);
          if (sort) cursor = cursor.sort(sort);
          const rawChildren = await cursor.toArray();
          const hydrated = await hydrateDocs(rel.target, rawChildren, subOpts.include, subOpts.select);
          const map = new Map(hydrated.map((c) => [idStr(c._id), c]));
          for (const d of normalized) {
            let items = (d[rel.localIds] || []).map((id) => map.get(idStr(id))).filter(Boolean);
            if (subOpts.take) items = items.slice(0, subOpts.take);
            d[field] = items;
          }
        })()
      );
      continue;
    }

    if (rel.type === 'm2mRev') {
      const parentIds = normalized.map((d) => d._id);
      const parentCandidates = parentIds.flatMap(toIdCandidates);
      tasks.push(
        (async () => {
          const subWhere = await translateWhere(rel.target, subOpts.where);
          const idMatch = { [rel.foreignIds]: { $in: parentCandidates } };
          const match = Object.keys(subWhere).length ? { $and: [idMatch, subWhere] } : idMatch;
          let cursor = targetModel.collection.find(match);
          const sort = toMongoSort(subOpts.orderBy);
          if (sort) cursor = cursor.sort(sort);
          const rawChildren = await cursor.toArray();
          const hydrated = await hydrateDocs(rel.target, rawChildren, subOpts.include, subOpts.select);
          for (const d of normalized) {
            const pId = idStr(d._id);
            let items = hydrated.filter((c) => (c[rel.foreignIds] || []).map(idStr).includes(pId));
            if (subOpts.take) items = items.slice(0, subOpts.take);
            d[field] = items;
          }
        })()
      );
      continue;
    }

    if (rel.type === 'hasMany') {
      const parentIds = normalized.map((d) => d._id);
      const parentCandidates = parentIds.flatMap(toIdCandidates);
      tasks.push(
        (async () => {
          const subWhere = await translateWhere(rel.target, subOpts.where);
          const idMatch = { [rel.foreignKey]: { $in: parentCandidates } };
          const match = Object.keys(subWhere).length ? { $and: [idMatch, subWhere] } : idMatch;
          let cursor = targetModel.collection.find(match);
          const sort = toMongoSort(subOpts.orderBy);
          if (sort) cursor = cursor.sort(sort);
          const rawChildren = await cursor.toArray();
          const needFk = Boolean(subOpts.select && !subOpts.select[rel.foreignKey]);
          const fkBackup = new Map(rawChildren.map((c) => [idStr(c._id), idStr(c[rel.foreignKey])]));
          const hydrated = await hydrateDocs(rel.target, rawChildren, subOpts.include, subOpts.select);
          const grouped = new Map();
          for (const child of hydrated) {
            const pId = needFk ? fkBackup.get(idStr(child._id)) : idStr(child[rel.foreignKey]);
            if (!grouped.has(pId)) grouped.set(pId, []);
            grouped.get(pId).push(child);
          }
          for (const d of normalized) {
            let items = grouped.get(idStr(d._id)) || [];
            if (subOpts.take) items = items.slice(0, subOpts.take);
            d[field] = items;
          }
        })()
      );
    }
  }

  if (tasks.length > 0) {
    await Promise.all(tasks);
  }

  return select ? normalized.map((d) => applySelect(d, select)) : normalized;
}

const extractIds = (ref) => {
  if (!ref) return [];
  const arr = Array.isArray(ref) ? ref : [ref];
  return arr.map((x) => (typeof x === 'string' ? x : x?.id || x?._id)).filter(Boolean);
};

async function splitWriteData(modelKey, data, isUpdate = false) {
  const rels = RELATIONS[modelKey] || {};
  const scalar = {};
  const nestedCreates = [];
  const nestedUpdates = [];
  const m2mOps = [];

  for (const [k, v] of Object.entries(data || {})) {
    if (v === undefined) continue;
    const rel = rels[k];
    if (!rel) {
      if (k === 'id') {
        scalar._id = v;
      } else if (isUpdate && isPlainObj(v) && ('increment' in v || 'decrement' in v)) {
        // Handled separately in update via $inc
        scalar.__inc = scalar.__inc || {};
        scalar.__inc[k] = 'increment' in v ? Number(v.increment) : -Number(v.decrement);
      } else {
        scalar[k] = v;
      }
      continue;
    }

    if (rel.type === 'fk') {
      if (v === null) scalar[rel.fk] = null;
      else if (isPlainObj(v)) {
        if ('connect' in v) scalar[rel.fk] = extractIds(v.connect)[0] ?? null;
        if ('disconnect' in v) scalar[rel.fk] = null;
      }
      continue;
    }

    if (rel.type === 'm2m' && isPlainObj(v)) {
      if ('set' in v) {
        const ids = extractIds(v.set);
        scalar[rel.localIds] = ids;
        if (rel.mirrorIds) m2mOps.push({ rel, mode: 'set', ids });
      }
      if ('connect' in v) {
        const ids = extractIds(v.connect);
        m2mOps.push({ rel, mode: 'connect', ids });
      }
      if ('disconnect' in v) {
        const ids = extractIds(v.disconnect);
        m2mOps.push({ rel, mode: 'disconnect', ids });
      }
      continue;
    }

    if (rel.type === 'hasMany' && isPlainObj(v)) {
      if (v.deleteMany !== undefined) {
        nestedUpdates.push({ rel, type: 'deleteMany', filter: v.deleteMany });
      }
      if (v.create) {
        const items = Array.isArray(v.create) ? v.create : [v.create];
        nestedCreates.push({ rel, items });
      }
      if (v.createMany?.data) {
        const items = Array.isArray(v.createMany.data) ? v.createMany.data : [v.createMany.data];
        nestedCreates.push({ rel, items });
      }
    }
  }

  return { scalar, nestedCreates, nestedUpdates, m2mOps };
}

async function applyPostWriteOps(parentDoc, { nestedCreates, nestedUpdates, m2mOps }) {
  const parentId = parentDoc._id;

  for (const op of nestedUpdates) {
    if (op.type === 'deleteMany') {
      const subWhere = op.filter && typeof op.filter === 'object' ? await translateWhere(op.rel.target, op.filter) : {};
      await Models[op.rel.target].deleteMany({ ...subWhere, [op.rel.foreignKey]: parentId });
    }
  }

  for (const nc of nestedCreates) {
    for (const item of nc.items) {
      await createDelegate(nc.rel.target).create({
        data: { ...item, [nc.rel.foreignKey]: parentId },
      });
    }
  }

  for (const op of m2mOps) {
    const { rel, mode, ids } = op;
    if (mode === 'set' && rel.mirrorIds) {
      await Models[rel.target].updateMany({ [rel.mirrorIds]: parentId }, { $pull: { [rel.mirrorIds]: parentId } });
      if (ids.length) {
        await Models[rel.target].updateMany({ _id: { $in: ids } }, { $addToSet: { [rel.mirrorIds]: parentId } });
      }
    } else if (mode === 'connect') {
      if (ids.length) {
        await Models[rel.target].updateMany({ _id: { $in: ids } }, rel.mirrorIds ? { $addToSet: { [rel.mirrorIds]: parentId } } : {});
        const curModel = Object.entries(RELATIONS).find(([, r]) => Object.values(r).includes(rel))?.[0];
        if (curModel) {
          await Models[curModel].updateOne({ _id: parentId }, { $addToSet: { [rel.localIds]: { $each: ids } } });
        }
      }
    } else if (mode === 'disconnect') {
      if (ids.length) {
        if (rel.mirrorIds) {
          await Models[rel.target].updateMany({ _id: { $in: ids } }, { $pull: { [rel.mirrorIds]: parentId } });
        }
        const curModel = Object.entries(RELATIONS).find(([, r]) => Object.values(r).includes(rel))?.[0];
        if (curModel) {
          await Models[curModel].updateOne({ _id: parentId }, { $pull: { [rel.localIds]: { $in: ids } } });
        }
      }
    }
  }
}

function createDelegate(modelKey) {
  const Model = Models[modelKey];
  if (!Model) throw new Error(`Unknown model: ${modelKey}`);

  return {
    async findMany(args = {}) {
      const filter = await translateWhere(modelKey, args.where);
      let cursor = Model.collection.find(filter);
      const sort = toMongoSort(args.orderBy);
      if (sort) cursor = cursor.sort(sort);
      if (args.skip) cursor = cursor.skip(Number(args.skip));
      if (args.take) cursor = cursor.limit(Number(args.take));
      const docs = await cursor.toArray();
      return hydrateDocs(modelKey, docs, args.include, args.select);
    },

    async findFirst(args = {}) {
      const list = await this.findMany({ ...args, take: 1 });
      return list[0] || null;
    },

    async findUnique(args = {}) {
      const filter = await translateWhere(modelKey, args.where);
      const doc = await Model.collection.findOne(filter);
      if (!doc) return null;
      const list = await hydrateDocs(modelKey, [doc], args.include, args.select);
      return list[0] || null;
    },

    async count(args = {}) {
      const filter = await translateWhere(modelKey, args.where);
      return Model.collection.countDocuments(filter);
    },

    async create(args = {}) {
      const ops = await splitWriteData(modelKey, args.data, false);
      const docData = { _id: newId(), ...ops.scalar };
      delete docData.__inc;
      const created = await Model.create(docData);
      await applyPostWriteOps(created, ops);
      if (args.include || args.select) {
        const fresh = await Model.findById(created._id).lean();
        const list = await hydrateDocs(modelKey, [fresh], args.include, args.select);
        return list[0];
      }
      return normalizeDoc(created);
    },

    async createMany(args = {}) {
      const items = Array.isArray(args.data) ? args.data : [args.data];
      const prepared = [];
      for (const item of items) {
        const { scalar } = await splitWriteData(modelKey, item, false);
        delete scalar.__inc;
        prepared.push({ _id: newId(), ...scalar });
      }
      if (prepared.length === 0) return { count: 0 };
      const inserted = await Model.insertMany(prepared, { ordered: false });
      return { count: inserted.length };
    },

    async update(args = {}) {
      const filter = await translateWhere(modelKey, args.where);
      const existing = await Model.collection.findOne(filter);
      if (!existing) {
        const err = new Error('Record not found');
        err.code = 'P2025';
        err.statusCode = 404;
        throw err;
      }
      const ops = await splitWriteData(modelKey, args.data, true);
      const inc = ops.scalar.__inc;
      delete ops.scalar.__inc;
      ops.scalar.updatedAt = new Date();
      const updateDoc = {};
      if (Object.keys(ops.scalar).length) updateDoc.$set = ops.scalar;
      if (inc && Object.keys(inc).length) updateDoc.$inc = inc;
      if (Object.keys(updateDoc).length) {
        await Model.collection.updateOne({ _id: existing._id }, updateDoc);
      }
      await applyPostWriteOps(existing, ops);
      const fresh = await Model.collection.findOne({ _id: existing._id });
      const list = await hydrateDocs(modelKey, [fresh], args.include, args.select);
      return list[0];
    },

    async updateMany(args = {}) {
      const filter = await translateWhere(modelKey, args.where);
      const ops = await splitWriteData(modelKey, args.data, true);
      const inc = ops.scalar.__inc;
      delete ops.scalar.__inc;
      ops.scalar.updatedAt = new Date();
      const updateDoc = {};
      if (Object.keys(ops.scalar).length) updateDoc.$set = ops.scalar;
      if (inc && Object.keys(inc).length) updateDoc.$inc = inc;
      const res = await Model.collection.updateMany(filter, updateDoc);
      return { count: res.modifiedCount || 0 };
    },

    async upsert(args = {}) {
      const filter = await translateWhere(modelKey, args.where);
      const existing = await Model.collection.findOne(filter);
      if (existing) {
        return this.update({
          where: { id: idStr(existing._id) },
          data: args.update,
          include: args.include,
          select: args.select,
        });
      }
      return this.create({
        data: args.create,
        include: args.include,
        select: args.select,
      });
    },

    async delete(args = {}) {
      const filter = await translateWhere(modelKey, args.where);
      const existing = await Model.collection.findOneAndDelete(filter);
      if (!existing) {
        const err = new Error('Record not found');
        err.code = 'P2025';
        err.statusCode = 404;
        throw err;
      }
      return normalizeDoc(existing);
    },

    async deleteMany(args = {}) {
      const filter = await translateWhere(modelKey, args.where);
      const res = await Model.collection.deleteMany(filter);
      return { count: res.deletedCount || 0 };
    },

    async aggregate(args = {}) {
      const filter = await translateWhere(modelKey, args.where);
      const result = {};
      if (args._count) {
        result._count = await Model.countDocuments(filter);
      }
      if (args._sum) {
        const group = { _id: null };
        for (const [f, enabled] of Object.entries(args._sum)) {
          if (enabled) group[f] = { $sum: `$${f}` };
        }
        const [agg] = await Model.aggregate([{ $match: filter }, { $group: group }]);
        result._sum = {};
        for (const f of Object.keys(args._sum)) {
          result._sum[f] = agg?.[f] ?? null;
        }
      }
      if (args._max) {
        const group = { _id: null };
        for (const [f, enabled] of Object.entries(args._max)) {
          if (enabled) group[f] = { $max: `$${f}` };
        }
        const [agg] = await Model.aggregate([{ $match: filter }, { $group: group }]);
        result._max = {};
        for (const f of Object.keys(args._max)) {
          result._max[f] = agg?.[f] ?? null;
        }
      }
      return result;
    },

    async groupBy(args = {}) {
      const filter = await translateWhere(modelKey, args.where);
      const byFields = Array.isArray(args.by) ? args.by : [args.by].filter(Boolean);
      const groupId = {};
      for (const f of byFields) {
        groupId[f] = `$${mapKey(f)}`;
      }
      const group = { _id: groupId };
      if (args._count) {
        if (args._count === true) group._count_all = { $sum: 1 };
        else if (isPlainObj(args._count)) {
          for (const [f, en] of Object.entries(args._count)) {
            if (!en) continue;
            if (f === '_all') group._count_all = { $sum: 1 };
            else group[`_count_${f}`] = { $sum: { $cond: [{ $ne: [`$${mapKey(f)}`, null] }, 1, 0] } };
          }
        }
      }
      if (args._sum) {
        for (const [f, en] of Object.entries(args._sum)) {
          if (en) group[`_sum_${f}`] = { $sum: `$${mapKey(f)}` };
        }
      }
      if (args._max) {
        for (const [f, en] of Object.entries(args._max)) {
          if (en) group[`_max_${f}`] = { $max: `$${mapKey(f)}` };
        }
      }
      const rows = await Model.aggregate([{ $match: filter }, { $group: group }]);
      return rows.map((row) => {
        const out = { ...row._id };
        if (args._count === true) out._count = row._count_all || 0;
        else if (isPlainObj(args._count)) {
          out._count = {};
          for (const [f, en] of Object.entries(args._count)) {
            if (!en) continue;
            out._count[f] = f === '_all' ? row._count_all || 0 : row[`_count_${f}`] || 0;
          }
        }
        if (args._sum) {
          out._sum = {};
          for (const f of Object.keys(args._sum)) out._sum[f] = row[`_sum_${f}`] ?? 0;
        }
        if (args._max) {
          out._max = {};
          for (const f of Object.keys(args._max)) out._max[f] = row[`_max_${f}`] ?? null;
        }
        return out;
      });
    },
  };
}

export const mongoDb = {
  ...Object.fromEntries(Object.keys(Models).map((k) => [k, createDelegate(k)])),
  async $transaction(arg) {
    if (typeof arg === 'function') return arg(mongoDb);
    if (Array.isArray(arg)) return Promise.all(arg);
    return null;
  },
  async $connect() {},
  async $disconnect() {},
};
