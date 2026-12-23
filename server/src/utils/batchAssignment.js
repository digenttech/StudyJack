import { nextSeqSuffix } from './prismaFormat.js';
import { getAprMarFyFromDate } from './sessionFilter.js';

export const normalizeBatchMode = (mode = '') =>
  String(mode || '').trim().toLowerCase() === 'online' ? 'Online' : 'Offline';

export const parseCourseDurationDays = (duration = '') => {
  const raw = String(duration || '').trim().toLowerCase();
  const numMatch = raw.match(/(\d+(\.\d+)?)/);
  const val = numMatch ? Number(numMatch[1]) : 3;
  if (!val || Number.isNaN(val)) return 90;
  if (raw.includes('year') || raw.includes('yr')) return Math.round(val * 365);
  if (raw.includes('week') || raw.includes('wk')) return Math.round(val * 7);
  if (raw.includes('day')) return Math.max(7, Math.round(val));
  return Math.round(val * 30);
};

async function ensureBatchInfrastructureInTx(tx, batchMode, centreId = null, createdById = null) {
  let days = await tx.batchDay.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } });
  if (!days.length) {
    await tx.batchDay.createMany({
      data: [
        { name: 'MWF (Mon-Wed-Fri)', seqNo: 1, centreId, createdById },
        { name: 'TTS (Tue-Thu-Sat)', seqNo: 2, centreId, createdById },
        { name: 'Daily (Mon-Sat)', seqNo: 3, centreId, createdById },
      ],
    });
    days = await tx.batchDay.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } });
  }

  let slots = await tx.timeSchedule.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } });
  if (!slots.length) {
    await tx.timeSchedule.createMany({
      data: [
        { label: '08:00 AM - 10:00 AM', startTime: '08:00 AM', endTime: '10:00 AM', seqNo: 1, centreId },
        { label: '10:00 AM - 12:00 PM', startTime: '10:00 AM', endTime: '12:00 PM', seqNo: 2, centreId },
        { label: '04:00 PM - 06:00 PM', startTime: '04:00 PM', endTime: '06:00 PM', seqNo: 3, centreId },
      ],
    });
    slots = await tx.timeSchedule.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } });
  }

  let rooms = await tx.classRoom.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } });
  const isOnlineRoom = (r) => /online|virtual|live/i.test(r?.name || '');

  if (batchMode === 'Online') {
    let onlineRoom = rooms.find(isOnlineRoom);
    if (!onlineRoom) {
      onlineRoom = await tx.classRoom.create({
        data: { name: 'Online Live Classroom', seqNo: (rooms.length || 0) + 1, centreId },
      });
      rooms = [...rooms, onlineRoom];
    }
    rooms = [onlineRoom, ...rooms.filter((r) => r.id !== onlineRoom.id)];
  } else {
    let offlineRooms = rooms.filter((r) => !isOnlineRoom(r));
    if (!offlineRooms.length) {
      const createdRoom = await tx.classRoom.create({
        data: { name: rooms.some((r) => r.name === 'Room 101') ? `Room ${101 + rooms.length}` : 'Room 101', seqNo: (rooms.length || 0) + 1, centreId },
      });
      offlineRooms = [createdRoom];
      rooms = [...rooms, createdRoom];
    }
    rooms = [...offlineRooms, ...rooms.filter((r) => isOnlineRoom(r))];
  }

  return { days, slots, rooms };
}

async function pickFreeBatchSlotInTx(tx, { days, slots, rooms }, batchMode, centreId = null) {
  const occupied = await tx.batch.findMany({
    where: { status: 'Running', isActive: true },
    select: { batchDaysId: true, timeScheduleId: true, classRoomId: true },
  });
  const occupiedKeys = new Set(occupied.map((b) => `${b.batchDaysId}::${b.timeScheduleId}::${b.classRoomId}`));

  for (const room of rooms) {
    for (const day of days) {
      for (const slot of slots) {
        if (!occupiedKeys.has(`${day.id}::${slot.id}::${room.id}`)) {
          return { batchDaysId: day.id, timeScheduleId: slot.id, classRoomId: room.id };
        }
      }
    }
  }

  // Fallback: create a dedicated non-clashing room so auto-assignment never collides
  const prefix = batchMode === 'Online' ? 'Online Live Room' : 'Classroom';
  let idx = rooms.length + 1;
  let roomName = `${prefix} ${idx}`;
  while (await tx.classRoom.findUnique({ where: { name: roomName }, select: { id: true } })) {
    idx += 1;
    roomName = `${prefix} ${idx}`;
  }
  const extraRoom = await tx.classRoom.create({
    data: { name: roomName, seqNo: idx, centreId },
  });
  return {
    batchDaysId: days[0].id,
    timeScheduleId: slots[0].id,
    classRoomId: extraRoom.id,
  };
}

export async function findOrCreateBatchForCourseInTx(tx, { courseId, batchMode, centreId = null, createdById = null }) {
  const mode = normalizeBatchMode(batchMode);

  const candidates = await tx.batch.findMany({
    where: {
      isActive: true,
      status: 'Running',
      batchMode: mode,
      courses: { some: { id: String(courseId) } },
    },
    include: {
      batchDays: true,
      timeSchedule: true,
      classRoom: true,
      faculty: { select: { id: true, name: true, mobile: true, backColor: true } },
      courses: { select: { id: true, name: true } },
    },
    orderBy: { createdAt: 'asc' },
  });

  if (candidates.length > 0) {
    if (centreId) {
      const sameCentre = candidates.find((b) => b.centreId === centreId);
      if (sameCentre) return sameCentre;
    }
    return candidates[0];
  }

  const course = await tx.course.findUnique({
    where: { id: String(courseId) },
    select: { id: true, name: true, shortName: true, duration: true, leadFacultyId: true },
  });
  if (!course) return null;

  const infra = await ensureBatchInfrastructureInTx(tx, mode, centreId, createdById);
  const slot = await pickFreeBatchSlotInTx(tx, infra, mode, centreId);

  const baseTitle = `${(course.shortName || course.name || 'COURSE').trim()} (${mode})`;
  let batchName = `${baseTitle} - B1`;
  let suffix = 1;
  while (await tx.batch.findFirst({ where: { name: batchName }, select: { id: true } })) {
    suffix += 1;
    batchName = `${baseTitle} - B${suffix}`;
  }

  const startDate = new Date();
  const durationDays = parseCourseDurationDays(course.duration);
  const endDate = new Date(startDate.getTime() + durationDays * 86400000);

  return tx.batch.create({
    data: {
      name: batchName,
      batchMode: mode,
      batchDaysId: slot.batchDaysId,
      timeScheduleId: slot.timeScheduleId,
      classRoomId: slot.classRoomId,
      facultyId: course.leadFacultyId || null,
      centreId: centreId || null,
      status: 'Running',
      startDate,
      endDate,
      currentModule: 'Module 1',
      currentSyllabus: course.name,
      currentTopic: 'Orientation & Introduction',
      courses: { connect: [{ id: course.id }] },
      createdById,
    },
    include: {
      batchDays: true,
      timeSchedule: true,
      classRoom: true,
      faculty: { select: { id: true, name: true, mobile: true, backColor: true } },
      courses: { select: { id: true, name: true } },
    },
  });
}

export async function autoAssignStudentToBatchInTx(tx, { student, courseId, batchMode, createdById = null }) {
  if (!student?.id || !courseId) return null;
  const mode = normalizeBatchMode(batchMode || student.batchMode);

  const existingActive = await tx.batchStudent.findFirst({
    where: {
      studentId: student.id,
      courseId: String(courseId),
      isActive: true,
      batch: { isActive: true, status: 'Running', batchMode: mode },
    },
    include: {
      course: { select: { id: true, name: true, fullName: true } },
      batch: {
        include: {
          batchDays: true,
          timeSchedule: true,
          classRoom: true,
          faculty: { select: { id: true, name: true, mobile: true, backColor: true } },
          courses: { select: { id: true, name: true } },
        },
      },
    },
  });
  if (existingActive) {
    return { enrolled: false, batchEnrollment: existingActive };
  }

  const batch = await findOrCreateBatchForCourseInTx(tx, {
    courseId: String(courseId),
    batchMode: mode,
    centreId: student.centreId || null,
    createdById,
  });
  if (!batch) return null;

  const alreadyInThisBatch = await tx.batchStudent.findFirst({
    where: { batchId: batch.id, studentId: student.id, isActive: true },
    include: {
      course: { select: { id: true, name: true, fullName: true } },
      batch: {
        include: {
          batchDays: true,
          timeSchedule: true,
          classRoom: true,
          faculty: { select: { id: true, name: true, mobile: true, backColor: true } },
          courses: { select: { id: true, name: true } },
        },
      },
    },
  });
  if (alreadyInThisBatch) {
    return { enrolled: false, batchEnrollment: alreadyInThisBatch };
  }

  const batchEnrollment = await tx.batchStudent.create({
    data: {
      batchId: batch.id,
      studentId: student.id,
      courseId: String(courseId),
      status: 'Running',
      remark: `Auto-assigned (${mode} Batch)`,
    },
    include: {
      course: { select: { id: true, name: true, fullName: true } },
      batch: {
        include: {
          batchDays: true,
          timeSchedule: true,
          classRoom: true,
          faculty: { select: { id: true, name: true, mobile: true, backColor: true } },
          courses: { select: { id: true, name: true } },
        },
      },
    },
  });

  return { enrolled: true, batchEnrollment };
}

export async function convertEnquiryToStudentInTx(tx, { enquiry, batchMode, centreId = null, createdById = null }) {
  if (!enquiry?.id) {
    const err = new Error('Enquiry record is required for student admission');
    err.statusCode = 400;
    throw err;
  }

  const mode = normalizeBatchMode(batchMode || enquiry.batchMode);

  let student = await tx.student.findFirst({
    where: { enquiryId: enquiry.id, isActive: true, isDropped: false },
  });

  if (!student) {
    const yr = String(new Date().getFullYear()).slice(-2);
    const seq = await nextSeqSuffix(tx.student, 'studentCode', /(\d{4})$/, 0);
    const studentCode = `STU${yr}${String(seq).padStart(4, '0')}`;
    const now = new Date();

    student = await tx.student.create({
      data: {
        studentCode,
        formNo: 1000 + seq,
        issueDate: now,
        admissionDate: now,
        session: enquiry.session || getAprMarFyFromDate(now),
        enquiryId: enquiry.id,
        name: enquiry.name,
        dob: enquiry.dob || null,
        gender: 'Male',
        fatherName: enquiry.fatherName || '',
        occupation: enquiry.occupation || 'Student',
        qualification: enquiry.qualification || '12th',
        addressLine1: enquiry.address || '',
        mobile: enquiry.mobile,
        phone: enquiry.phone || '',
        email: enquiry.email || '',
        centreId: centreId || enquiry.centreId || null,
        batchMode: mode,
        isActive: true,
        isDropped: false,
        createdById,
      },
    });
  } else if (student.batchMode !== mode) {
    student = await tx.student.update({
      where: { id: student.id },
      data: { batchMode: mode },
    });
  }

  await tx.enquiry.update({
    where: { id: enquiry.id },
    data: {
      convertedToStudent: true,
      batchMode: mode,
    },
  });

  if (enquiry.mobile) {
    await tx.onlineEnquiry.updateMany({
      where: { phone: enquiry.mobile, convertedToEnquiry: false },
      data: { convertedToEnquiry: true },
    });
  }

  await tx.user.updateMany({
    where: { enquiryId: enquiry.id, roleType: 'Student' },
    data: {
      studentId: student.id,
      centreId: student.centreId || null,
    },
  });

  return student;
}

