import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import { env } from '../config/env.js';
import { prisma } from '../config/db.js';
import { formatApi } from './prismaFormat.js';
import { getOrSetCache } from './cache.js';

export const normalizeStudentLogin = (studentCode) =>
  String(studentCode || '').trim().toLowerCase();

export const getDefaultStudentPassword = (student) => {
  const mobile = String(student?.mobile || '').trim();
  if (mobile.length >= 4) return mobile;
  const code = String(student?.studentCode || '').trim();
  return code.length >= 4 ? code : '123456';
};

export async function provisionStudentAccount(student, options = {}) {
  if (!student?.studentCode) return null;
  const loginName = normalizeStudentLogin(student.studentCode);
  const existing = await prisma.user.findUnique({ where: { loginName } });
  if (existing && existing.roleType !== 'Student') return null;

  const isActive = Boolean(student.isActive && !student.isDropped);
  const customPassword = String(options.password || '').trim();
  if (customPassword && customPassword.length < 4) {
    const err = new Error('Student portal password must be at least 4 characters');
    err.statusCode = 400;
    throw err;
  }

  if (existing) {
    const data = {
      name: student.name,
      email: String(student.email || '').trim().toLowerCase(),
      mobile: String(student.mobile || '').trim(),
      centreId: student.centreId || null,
      studentId: student.id,
      enquiryId: student.enquiryId || existing.enquiryId || null,
      roleType: 'Student',
      isActive,
    };
    if (customPassword) {
      data.password = await bcrypt.hash(customPassword, 10);
    }
    const updated = await prisma.user.update({ where: { id: existing.id }, data });
    return {
      user: updated,
      loginName: updated.loginName,
      password: customPassword || null,
      created: false,
    };
  }

  const rawPassword = customPassword || getDefaultStudentPassword(student);
  const hashed = await bcrypt.hash(rawPassword, 10);
  const created = await prisma.user.create({
    data: {
      name: student.name,
      loginName,
      email: String(student.email || '').trim().toLowerCase(),
      password: hashed,
      roleType: 'Student',
      centreId: student.centreId || null,
      studentId: student.id,
      enquiryId: student.enquiryId || null,
      mobile: String(student.mobile || '').trim(),
      backColor: '#00A5E9',
      isActive,
      createdById: options.createdById || null,
    },
  });
  return {
    user: created,
    loginName: created.loginName,
    password: rawPassword,
    created: true,
  };
}

export async function findStudentForUser(authUser, include = undefined) {
  if (!authUser) return null;
  if (authUser.isCandidate && authUser.id) {
    return prisma.student.findUnique({
      where: { id: String(authUser.id) },
      ...(include ? { include } : {}),
    });
  }
  if (authUser.studentId) {
    const byId = await prisma.student.findUnique({
      where: { id: String(authUser.studentId) },
      ...(include ? { include } : {}),
    });
    if (byId) return byId;
  }
  if (authUser.id && !authUser.isCandidate) {
    const userRow = await prisma.user.findUnique({
      where: { id: String(authUser.id) },
      select: { studentId: true, enquiryId: true, loginName: true },
    });
    if (userRow?.studentId) {
      const linked = await prisma.student.findUnique({
        where: { id: userRow.studentId },
        ...(include ? { include } : {}),
      });
      if (linked) return linked;
    }
    if (userRow?.enquiryId) {
      const byEnq = await prisma.student.findFirst({
        where: { enquiryId: userRow.enquiryId, isActive: true },
        orderBy: { createdAt: 'desc' },
        ...(include ? { include } : {}),
      });
      if (byEnq) return byEnq;
    }
  }
  if (authUser.enquiryId) {
    const byEnq = await prisma.student.findFirst({
      where: { enquiryId: String(authUser.enquiryId), isActive: true },
      orderBy: { createdAt: 'desc' },
      ...(include ? { include } : {}),
    });
    if (byEnq) return byEnq;
  }
  const code = String(authUser.studentCode || authUser.loginName || '').trim();
  if (!code) return null;
  return prisma.student.findFirst({
    where: { studentCode: { equals: code, mode: 'insensitive' } },
    ...(include ? { include } : {}),
  });
}

export async function findEnquiryForUser(authUser, include = undefined) {
  if (!authUser || authUser.isCandidate) return null;
  let enquiryId = authUser.enquiryId ? String(authUser.enquiryId) : null;
  if (!enquiryId && authUser.id) {
    const userRow = await prisma.user.findUnique({
      where: { id: String(authUser.id) },
      select: { enquiryId: true },
    });
    enquiryId = userRow?.enquiryId || null;
  }
  if (!enquiryId) return null;
  return prisma.enquiry.findUnique({
    where: { id: enquiryId },
    ...(include ? { include } : {}),
  });
}

export async function removeStudentAccount(student) {
  if (!student?.studentCode) return;
  await prisma.user.deleteMany({
    where: {
      loginName: normalizeStudentLogin(student.studentCode),
      roleType: 'Student',
    },
  });
}

export async function getStudentAllowedKeys(roleType = 'Student') {
  return getOrSetCache(`rolePerm:${roleType}`, 60_000, async () => {
    const perm = await prisma.rolePermission.findUnique({ where: { roleType } });
    return perm?.allowedKeys || ['dashboard'];
  });
}

export function buildUserSessionResponse({
  user,
  studentRecord = null,
  enquiryRecord = null,
  session,
  allowedKeys = ['dashboard'],
}) {
  const token = jwt.sign(
    {
      id: user.id,
      loginName: user.loginName,
      name: user.name,
      roleType: user.roleType,
      centre: user.centreId || null,
      isCandidate: false,
      ...(studentRecord
        ? { studentId: studentRecord.id, studentCode: studentRecord.studentCode }
        : {}),
      ...(enquiryRecord
        ? { enquiryId: enquiryRecord.id, enquiryNo: enquiryRecord.enquiryNo }
        : {}),
    },
    env.jwtSecret,
    { expiresIn: env.jwtExpiresIn }
  );

  return {
    token,
    session,
    user: {
      id: user.id,
      _id: user.id,
      name: user.name,
      loginName: user.loginName,
      email: user.email || '',
      mobile: user.mobile || '',
      roleType: user.roleType,
      centre: formatApi(user.centre || null),
      ...(studentRecord
        ? {
            studentId: studentRecord.id,
            studentCode: studentRecord.studentCode,
            batchMode: studentRecord.batchMode || 'Offline',
            hasPurchasedCourse: true,
          }
        : enquiryRecord
          ? {
              enquiryId: enquiryRecord.id,
              enquiryNo: enquiryRecord.enquiryNo,
              batchMode: enquiryRecord.batchMode || 'Offline',
              hasPurchasedCourse: false,
            }
          : {}),
      allowedKeys,
    },
  };
}

export async function syncMissingStudentAccounts() {
  const students = await prisma.student.findMany({
    select: {
      id: true,
      studentCode: true,
      name: true,
      email: true,
      mobile: true,
      centreId: true,
      isActive: true,
      isDropped: true,
    },
  });
  if (!students.length) return;

  const existingUsers = await prisma.user.findMany({
    where: {
      loginName: { in: students.map((s) => normalizeStudentLogin(s.studentCode)) },
    },
    select: { loginName: true },
  });
  const existingSet = new Set(existingUsers.map((u) => u.loginName));

  for (const s of students) {
    if (!existingSet.has(normalizeStudentLogin(s.studentCode))) {
      await provisionStudentAccount(s).catch(() => {});
    }
  }
}
