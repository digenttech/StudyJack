import express from 'express';
import crypto from 'crypto';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import { env } from '../config/env.js';
import { prisma } from '../config/db.js';
import { protect } from '../middleware/auth.js';
import { asyncHandler } from '../utils/crudFactory.js';
import { formatApi } from '../utils/prismaFormat.js';
import { getOrSetCache, invalidateCache } from '../utils/cache.js';
import { generateEnquiryNo } from './enquiry.routes.js';
import { normalizeBatchMode } from '../utils/batchAssignment.js';
import {
  buildUserSessionResponse,
  findEnquiryForUser,
  findStudentForUser,
  getStudentAllowedKeys,
  provisionStudentAccount,
} from '../utils/studentPortalAuth.js';

const router = express.Router();

const getAllowedKeys = (roleType) => getStudentAllowedKeys(roleType);

const getComputedFinancialYear = () => {
  const now = new Date();
  const y = now.getMonth() >= 3 ? now.getFullYear() : now.getFullYear() - 1;
  return `${y}-${y + 1}`;
};

const getSessionsPayload = async () =>
  getOrSetCache('finYears:sessions', 60_000, async () => {
    const rows = await prisma.financialYear.findMany({
      where: { isActive: true },
      orderBy: { finYear: 'desc' },
      select: { finYear: true, isCurrent: true },
    });
    const fallback = getComputedFinancialYear();
    const sessions = rows.length ? rows.map((r) => r.finYear) : [fallback];
    const currentSession = rows.find((r) => r.isCurrent)?.finYear || sessions[0] || fallback;
    return { sessions, currentSession };
  });

const getActiveSession = async () => (await getSessionsPayload()).currentSession;

router.get('/sessions', asyncHandler(async (_req, res) => {
  res.json(await getSessionsPayload());
}));

router.post('/register', asyncHandler(async (req, res) => {
  const {
    name,
    mobile,
    email = '',
    fatherName = '',
    address = '',
    batchMode = 'Offline',
    courseId = '',
    centreId = '',
    password,
    session,
  } = req.body;

  const cleanName = String(name || '').trim();
  const rawMobile = String(mobile || '').trim();
  const digits = rawMobile.replace(/\D/g, '');
  const cleanMobile = digits.length >= 10 ? digits.slice(-10) : rawMobile;
  const cleanEmail = String(email || '').trim().toLowerCase();
  const cleanPassword = String(password || '');

  if (!cleanName || !cleanMobile || digits.length < 10) {
    return res.status(400).json({ message: 'Full name and a valid 10-digit mobile number are required' });
  }
  if (!cleanPassword || cleanPassword.length < 4) {
    return res.status(400).json({ message: 'Password must be at least 4 characters' });
  }

  const normalizedMode = normalizeBatchMode(batchMode);

  const duplicateUserWhere = [
    { loginName: cleanMobile.toLowerCase() },
    { mobile: cleanMobile, roleType: 'Student' },
    ...(cleanEmail ? [{ email: cleanEmail, roleType: 'Student' }] : []),
  ];
  const existingUser = await prisma.user.findFirst({ where: { OR: duplicateUserWhere } });
  if (existingUser) {
    return res.status(409).json({
      message: 'An account with this mobile number or email already exists. Please sign in instead.',
    });
  }

  const existingStudent = await prisma.student.findFirst({
    where: {
      isActive: true,
      OR: [{ mobile: cleanMobile }, { mobile: rawMobile }],
    },
  });
  if (existingStudent) {
    return res.status(409).json({
      message: `A student profile (${existingStudent.studentCode}) already exists for this mobile. Please sign in via Student Login.`,
    });
  }

  const activeSession = session || (await getActiveSession());
  const passwordHash = await bcrypt.hash(cleanPassword, 10);

  let validCourseId = null;
  if (courseId) {
    const c = await prisma.course.findFirst({ where: { id: String(courseId), isActive: true }, select: { id: true } });
    if (c) validCourseId = c.id;
  }
  let validCentreId = null;
  if (centreId) {
    const ctr = await prisma.centre.findFirst({ where: { id: String(centreId), isActive: true }, select: { id: true } });
    if (ctr) validCentreId = ctr.id;
  }

  let enquiry = await prisma.enquiry.findFirst({
    where: {
      isActive: true,
      isDead: false,
      convertedToStudent: false,
      OR: [{ mobile: cleanMobile }, { mobile: rawMobile }],
    },
  });

  if (enquiry) {
    enquiry = await prisma.enquiry.update({
      where: { id: enquiry.id },
      data: {
        name: cleanName,
        ...(fatherName ? { fatherName: String(fatherName).trim() } : {}),
        ...(cleanEmail ? { email: cleanEmail } : {}),
        ...(address ? { address: String(address).trim() } : {}),
        ...(validCentreId ? { centreId: validCentreId } : {}),
        batchMode: normalizedMode,
        ...(validCourseId ? { courses: { connect: [{ id: validCourseId }] } } : {}),
      },
    });
  } else {
    const enquiryNo = await generateEnquiryNo();
    enquiry = await prisma.enquiry.create({
      data: {
        enquiryNo,
        name: cleanName,
        fatherName: String(fatherName || 'Self').trim(),
        mobile: cleanMobile,
        email: cleanEmail,
        address: String(address || 'Online Registration').trim(),
        session: activeSession,
        batchMode: normalizedMode,
        convertedToStudent: false,
        referenceBy: 'Online Registration',
        centreId: validCentreId,
        dueDate: new Date(Date.now() + 3 * 86400000),
        ...(validCourseId ? { courses: { connect: [{ id: validCourseId }] } } : {}),
      },
    });
  }

  const user = await prisma.user.create({
    data: {
      name: cleanName,
      loginName: cleanMobile.toLowerCase(),
      email: cleanEmail,
      password: passwordHash,
      roleType: 'Student',
      centreId: enquiry.centreId || null,
      enquiryId: enquiry.id,
      mobile: cleanMobile,
      backColor: '#00A5E9',
      isActive: true,
    },
    include: { centre: { select: { id: true, name: true, branchCode: true } } },
  });

  invalidateCache('onlineEnquiries', 'enquiries', 'dashboard');
  const allowedKeys = await getAllowedKeys('Student');
  res.status(201).json(
    buildUserSessionResponse({
      user,
      studentRecord: null,
      enquiryRecord: enquiry,
      session: activeSession,
      allowedKeys,
    })
  );
}));

router.post('/login', asyncHandler(async (req, res) => {
  const { loginName, password, session } = req.body;
  if (!loginName || !password) {
    return res.status(400).json({ message: 'Username and password are required' });
  }

  const rawLogin = loginName.trim();
  const normalizedLogin = rawLogin.toLowerCase();
  const digitsLogin = rawLogin.replace(/\D/g, '');
  const cleanPhoneLogin = digitsLogin.length >= 10 ? digitsLogin.slice(-10) : rawLogin;

  const [existingUser, defaultSession] = await Promise.all([
    prisma.user.findFirst({
      where: {
        OR: [
          { loginName: normalizedLogin },
          { roleType: 'Student', email: normalizedLogin },
          { roleType: 'Student', mobile: cleanPhoneLogin },
          { roleType: 'Student', mobile: rawLogin },
        ],
      },
      relationLoadStrategy: 'join',
      include: { centre: { select: { id: true, name: true, branchCode: true } } },
    }),
    session ? Promise.resolve(session) : getActiveSession(),
  ]);

  let user = existingUser;
  if (!user) {
    const matchingStudent = await prisma.student.findFirst({
      where: {
        OR: [
          { studentCode: { equals: rawLogin, mode: 'insensitive' } },
          { mobile: cleanPhoneLogin },
        ],
        isActive: true,
        isDropped: false,
      },
    });
    if (matchingStudent) {
      await provisionStudentAccount(matchingStudent);
      user = await prisma.user.findFirst({
        where: {
          OR: [
            { loginName: normalizedLogin },
            { studentId: matchingStudent.id },
          ],
        },
        relationLoadStrategy: 'join',
        include: { centre: { select: { id: true, name: true, branchCode: true } } },
      });
    }
  }

  if (!user || !user.isActive || !(await bcrypt.compare(password, user.password))) {
    return res.status(401).json({ message: 'Invalid username or password' });
  }

  let studentRecord = null;
  let enquiryRecord = null;
  if (user.roleType === 'Student') {
    studentRecord = await findStudentForUser({ ...user, loginName: user.loginName });
    if (studentRecord) {
      if (!studentRecord.isActive || studentRecord.isDropped) {
        return res.status(403).json({ message: 'Student account is inactive or dropped. Please contact branch office.' });
      }
    } else {
      enquiryRecord = await findEnquiryForUser(user);
      if (!enquiryRecord || !enquiryRecord.isActive || enquiryRecord.isDead) {
        return res.status(403).json({ message: 'Account is inactive or not found. Please contact branch office.' });
      }
    }
  }

  const activeSession = session || defaultSession;
  const allowedKeys = await getAllowedKeys(user.roleType);

  res.json(
    buildUserSessionResponse({
      user,
      studentRecord,
      enquiryRecord,
      session: activeSession,
      allowedKeys,
    })
  );
}));

router.post('/candidate-login', asyncHandler(async (req, res) => {
  const { studentCode, password, examScheduleId } = req.body;
  if (!studentCode || !password) {
    return res.status(400).json({ message: 'Student code and exam password are required' });
  }

  const schedule = await prisma.examSchedule.findFirst({
    where: {
      studentCode: { equals: studentCode.trim(), mode: 'insensitive' },
      password: password.trim(),
      isActive: true,
      ...(examScheduleId ? { id: examScheduleId } : {}),
    },
    orderBy: { examDate: 'desc' },
    include: { course: { select: { id: true, name: true, fullName: true } } },
  });
  if (!schedule) {
    return res.status(401).json({ message: 'Invalid student code, exam PIN, or exam not activated by branch' });
  }

  const token = jwt.sign(
    {
      id: schedule.studentId,
      scheduleId: schedule.id,
      studentCode: schedule.studentCode,
      name: schedule.studentName,
      roleType: 'Student',
      centre: schedule.centreId,
      isCandidate: true,
    },
    env.jwtSecret,
    { expiresIn: '6h' }
  );

  const activeSession = await getActiveSession();

  res.json({
    token,
    session: activeSession,
    user: {
      id: schedule.studentId,
      _id: schedule.studentId,
      scheduleId: schedule.id,
      studentCode: schedule.studentCode,
      name: schedule.studentName,
      roleType: 'Student',
      isCandidate: true,
      courseName: schedule.courseName || schedule.course?.name,
      semester: schedule.semester,
      examDate: schedule.examDate,
      examTime: schedule.examTime,
      isCompleted: schedule.isCompleted,
      allowedKeys: ['candidate-exam'],
    },
  });
}));

router.post('/forgot-password', asyncHandler(async (req, res) => {
  const { identifier } = req.body;
  if (!identifier) return res.status(400).json({ message: 'Username or email is required' });
  const normalized = identifier.trim().toLowerCase();

  const user = await prisma.user.findFirst({
    where: {
      isActive: true,
      OR: [{ loginName: normalized }, { email: normalized }],
    },
  });
  if (!user) return res.status(404).json({ message: 'No active account found matching that username or email' });

  const resetToken = crypto.randomBytes(20).toString('hex');
  await prisma.user.update({
    where: { id: user.id },
    data: {
      resetToken,
      resetTokenExpiry: new Date(Date.now() + 30 * 60 * 1000),
    },
  });

  res.json({
    message: 'Reset token generated. Use the reset link below to set a new password.',
    resetToken,
    resetPath: `/reset-password?token=${resetToken}`,
    loginName: user.loginName,
  });
}));

router.post('/reset-password', asyncHandler(async (req, res) => {
  const { token, newPassword } = req.body;
  if (!token || !newPassword || newPassword.length < 4) {
    return res.status(400).json({ message: 'Valid reset token and password (min 4 chars) are required' });
  }
  const user = await prisma.user.findFirst({
    where: { resetToken: token, resetTokenExpiry: { gt: new Date() } },
  });
  if (!user) return res.status(400).json({ message: 'Reset link is invalid or has expired' });

  const passwordHash = await bcrypt.hash(newPassword, 10);
  await prisma.user.update({
    where: { id: user.id },
    data: { password: passwordHash, resetToken: null, resetTokenExpiry: null },
  });

  res.json({ message: 'Password reset successful. Please sign in with your new password.' });
}));

router.post('/change-password', protect, asyncHandler(async (req, res) => {
  const { currentPassword, newPassword } = req.body;
  if (!currentPassword || !newPassword || newPassword.length < 4) {
    return res.status(400).json({ message: 'Current password and valid new password are required' });
  }
  const user = await prisma.user.findUnique({ where: { id: req.user.id } });
  if (!user || !(await bcrypt.compare(currentPassword, user.password))) {
    return res.status(400).json({ message: 'Current password is incorrect' });
  }
  await prisma.user.update({
    where: { id: user.id },
    data: { password: await bcrypt.hash(newPassword, 10) },
  });
  res.json({ message: 'Password updated successfully' });
}));

router.put('/profile', protect, asyncHandler(async (req, res) => {
  if (req.user.isCandidate) {
    return res.status(403).json({ message: 'Candidate accounts cannot edit profile here' });
  }
  const cleanName = String(req.body.name || '').trim();
  if (!cleanName) {
    return res.status(400).json({ message: 'Full name is required' });
  }
  const updated = await prisma.user.update({
    where: { id: req.user.id },
    data: {
      name: cleanName,
      email: String(req.body.email || '').trim().toLowerCase(),
      mobile: String(req.body.mobile || '').trim(),
      otherContact: String(req.body.otherContact || '').trim(),
      modifiedById: req.user.id,
    },
    relationLoadStrategy: 'join',
    include: { centre: { select: { id: true, name: true, branchCode: true } } },
  });
  invalidateCache('users');
  let studentRecord = null;
  let enquiryRecord = null;
  if (updated.roleType === 'Student') {
    studentRecord = await findStudentForUser(updated);
    if (!studentRecord) enquiryRecord = await findEnquiryForUser(updated);
  }
  const allowedKeys = await getAllowedKeys(updated.roleType);
  const { user: sessionUser } = buildUserSessionResponse({
    user: updated,
    studentRecord,
    enquiryRecord,
    session: null,
    allowedKeys,
  });
  res.json({ message: 'Profile updated successfully', user: sessionUser });
}));

router.get('/me', protect, asyncHandler(async (req, res) => {
  if (req.user.isCandidate) {
    const schedule = await prisma.examSchedule.findUnique({
      where: { id: req.user.scheduleId },
      relationLoadStrategy: 'join',
      include: { course: { select: { id: true, name: true } } },
    });
    if (!schedule) return res.status(401).json({ message: 'Candidate session expired' });
    return res.json({
      id: schedule.studentId,
      _id: schedule.studentId,
      scheduleId: schedule.id,
      studentCode: schedule.studentCode,
      name: schedule.studentName,
      roleType: 'Student',
      isCandidate: true,
      courseName: schedule.courseName || schedule.course?.name,
      semester: schedule.semester,
      examDate: schedule.examDate,
      examTime: schedule.examTime,
      isCompleted: schedule.isCompleted,
      allowedKeys: ['candidate-exam'],
    });
  }

  const user = await prisma.user.findUnique({
    where: { id: req.user.id },
    relationLoadStrategy: 'join',
    include: { centre: { select: { id: true, name: true, branchCode: true } } },
  });
  if (!user || !user.isActive) return res.status(401).json({ message: 'Session expired. Please sign in again.' });
  let studentRecord = null;
  let enquiryRecord = null;
  if (user.roleType === 'Student') {
    studentRecord = await findStudentForUser(user);
    if (studentRecord) {
      if (!studentRecord.isActive || studentRecord.isDropped) {
        return res.status(401).json({ message: 'Student session inactive. Please contact branch office.' });
      }
    } else {
      enquiryRecord = await findEnquiryForUser(user);
      if (!enquiryRecord || !enquiryRecord.isActive || enquiryRecord.isDead) {
        return res.status(401).json({ message: 'Student session inactive. Please contact branch office.' });
      }
    }
  }
  const allowedKeys = await getAllowedKeys(user.roleType);
  const { user: sessionUser } = buildUserSessionResponse({
    user,
    studentRecord,
    enquiryRecord,
    session: null,
    allowedKeys,
  });
  res.json(sessionUser);
}));

export default router;
