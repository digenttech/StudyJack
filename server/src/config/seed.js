import bcrypt from 'bcryptjs';
import { env } from './env.js';
import { prisma } from './db.js';
import { syncMissingStudentAccounts } from '../utils/studentPortalAuth.js';

export const DEFAULT_SEMINAR_FIELDS = [
  { key: 'name', label: 'Full Name', type: 'text', placeholder: 'Enter your full name', required: true },
  { key: 'phone', label: 'Mobile Number', type: 'tel', placeholder: '10-digit mobile number', required: true },
  { key: 'email', label: 'Email Address', type: 'email', placeholder: 'you@example.com', required: false },
  { key: 'college', label: 'College / School Name', type: 'text', placeholder: 'Current school or college', required: false },
  { key: 'course', label: 'Interested Course', type: 'select', useInstituteCourses: true, options: [], required: false },
  { key: 'city', label: 'City / Area', type: 'text', placeholder: 'Your city or locality', required: false },
];

const DEFAULT_MENUS = [
  { key: 'dashboard', menuName: 'Dashboard', menuPath: '/', section: 'Overview', seqNo: 1 },
  { key: 'enquiries', menuName: 'Enquiry', menuPath: '/enquiries', section: 'Lead', seqNo: 2 },
  { key: 'online-enquiries', menuName: 'Online Enquiry (Enquiry Tab)', menuPath: '/enquiries?tab=online', section: 'Lead', seqNo: 3 },
  { key: 'seminar-forms', menuName: 'Seminar Forms', menuPath: '/seminar-forms', section: 'Lead', seqNo: 4 },
  { key: 'students', menuName: 'Student Admission', menuPath: '/students', section: 'Lead', seqNo: 5 },
  { key: 'batches', menuName: 'Batches List', menuPath: '/batches', section: 'Batches Management', seqNo: 7 },
  { key: 'batch-days', menuName: 'Batch Days', menuPath: '/batch-days', section: 'Batches Management', seqNo: 8 },
  { key: 'batch-schedule', menuName: 'Batch Schedule', menuPath: '/batches/schedule', section: 'Batches Management', seqNo: 9 },
  { key: 'batch-timetable', menuName: 'Batch Time Table', menuPath: '/batches/timetable', section: 'Batches Management', seqNo: 10 },
  { key: 'attendance', menuName: 'Batch Attendance', menuPath: '/attendance', section: 'Student Attendance', seqNo: 11 },
  { key: 'attendance-mark', menuName: 'Mark Attendance', menuPath: '/attendance/mark', section: 'Student Attendance', seqNo: 12 },
  { key: 'attendance-sheet', menuName: 'Attendance Sheet', menuPath: '/attendance/sheet', section: 'Student Attendance', seqNo: 13 },
  { key: 'attendance-report', menuName: 'Attendance Report', menuPath: '/attendance/report', section: 'Student Attendance', seqNo: 14 },
  { key: 'pay-fee', menuName: 'Pay Fee & Receipt', menuPath: '/fees/pay', section: 'Fee Collection', seqNo: 15 },
  { key: 'pending-fee', menuName: 'Pending Fee & EMI', menuPath: '/fees/pending', section: 'Fee Collection', seqNo: 16 },
  { key: 'courses', menuName: 'Courses & Structure', menuPath: '/courses', section: 'Courses', seqNo: 17 },
  { key: 'centres', menuName: 'Centres & Infra', menuPath: '/centres', section: 'Centres & Placements', seqNo: 18 },
  { key: 'form-allocations', menuName: 'Form Allocation', menuPath: '/form-allocations', section: 'Centres & Placements', seqNo: 19 },
  { key: 'exams', menuName: 'Exams & Questions', menuPath: '/exams', section: 'Exams & Portal', seqNo: 20 },
  { key: 'users', menuName: 'Users & Access Control', menuPath: '/admin/users', section: 'Users & Control', seqNo: 21 },
  { key: 'reports', menuName: 'Reports & Certificate', menuPath: '/reports', section: 'Reports', seqNo: 22 },
];

/**
 * Minimal bootstrap on startup: ensures only core system config
 * (Financial Years, Sidebar Menu definitions, Role Permissions, and Admin login
 * if zero Admin accounts exist) without auto-creating sample demo data.
 */
export const seedInitialData = async () => {
  if ((await prisma.financialYear.count()) === 0) {
    await prisma.financialYear.createMany({
      data: [
        { finYear: '2024-2025', isCurrent: false },
        { finYear: '2025-2026', isCurrent: false },
        { finYear: '2026-2027', isCurrent: true },
      ],
    });
  }

  const adminCount = await prisma.user.count({ where: { roleType: 'Admin' } });
  if (adminCount === 0) {
    const login = String(env.seed.adminUser || 'admin').trim().toLowerCase();
    const defaultHash = await bcrypt.hash(String(env.seed.adminPassword || '111111'), 10);
    await prisma.user.create({
      data: {
        name: 'Super Administrator',
        loginName: login,
        email: 'admin@ojdeducation.com',
        password: defaultHash,
        roleType: 'Admin',
        mobile: '',
        backColor: '#177bbb',
        isActive: true,
      },
    });
  }

  if ((await prisma.menuItem.count()) === 0) {
    await prisma.menuItem.createMany({ data: DEFAULT_MENUS });
  }
  await prisma.menuItem.deleteMany({ where: { key: 'applications' } });

  if ((await prisma.rolePermission.count()) === 0) {
    const allKeys = DEFAULT_MENUS.map((m) => m.key);
    await prisma.rolePermission.createMany({
      data: [
        { roleType: 'Admin', allowedKeys: allKeys },
        { roleType: 'BranchHead', allowedKeys: allKeys.filter((k) => k !== 'users') },
        { roleType: 'Counselor', allowedKeys: ['dashboard', 'enquiries', 'online-enquiries', 'seminar-forms', 'students', 'form-allocations', 'pay-fee', 'pending-fee', 'courses'] },
        { roleType: 'Faculty', allowedKeys: ['dashboard', 'batches', 'batch-days', 'batch-schedule', 'batch-timetable', 'attendance', 'attendance-mark', 'attendance-sheet', 'attendance-report', 'courses', 'exams'] },
        { roleType: 'Student', allowedKeys: ['dashboard'] },
      ],
    });
  }

  // Do not block startup hashing 4,000+ student accounts sequentially;
  // student accounts are auto-provisioned lazily on first login in POST /auth/login.
  if (process.env.SYNC_STUDENTS_ON_BOOT === 'true') {
    syncMissingStudentAccounts().catch((err) => console.warn('Student sync warning:', err.message));
  }
};
