import path from 'node:path';
import express from 'express';
import cors from 'cors';
import compression from 'compression';
import { env } from './config/env.js';
import { connectDB } from './config/db.js';
import { seedInitialData } from './config/seed.js';
import { protect, requirePermission } from './middleware/auth.js';
import { errorHandler } from './middleware/errorHandler.js';

import authRoutes from './routes/auth.routes.js';
import publicRoutes from './routes/public.routes.js';
import { lookupRouter, dashboardRouter, warmLookupsCache } from './routes/meta.routes.js';
import { enquiryRouter, onlineEnquiryRouter } from './routes/enquiry.routes.js';
import { seminarFormRouter, seminarPublicRouter } from './routes/seminar.routes.js';
import { studentRouter, formAllocationRouter } from './routes/student.routes.js';
import studentPortalRouter from './routes/studentPortal.routes.js';
import { batchDayRouter, classRoomRouter, timeScheduleRouter, batchRouter } from './routes/batch.routes.js';
import attendanceRoutes from './routes/attendance.routes.js';
import { courseRouter, moduleRouter, syllabusRouter, topicRouter, offerTypeRouter } from './routes/course.routes.js';
import feeRoutes from './routes/fee.routes.js';
import paymentRoutes from './routes/payment.routes.js';
import couponRoutes from './routes/coupon.routes.js';
import { centreRouter, questionRouter, examScheduleRouter, examDetailRouter, resultRouter, candidatePortalRouter, placementRouter, interviewTrainingRouter } from './routes/examPlacement.routes.js';
import { userRouter, menuRouter, roleMenuRouter, finYearRouter, messageTemplateRouter } from './routes/admin.routes.js';
import reportRoutes from './routes/report.routes.js';

const app = express();


const LOCAL_ORIGIN_RE =
  /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/i;

const corsOptions = {
  origin(origin, callback) {
    if (!origin) return callback(null, true);

    const normalized = origin.trim().replace(/\/+$/, '');

    const allowedOrigins = [
      ...(env.corsOrigins || []),
      'https://student-management-system-mern-1.onrender.com',
    ];

    if (
      allowedOrigins.includes('*') ||
      allowedOrigins.includes(normalized) ||
      LOCAL_ORIGIN_RE.test(normalized)
    ) {
      return callback(null, true);
    }

    return callback(null, false);
  },

  credentials: true,

  methods: [
    'GET',
    'HEAD',
    'PUT',
    'PATCH',
    'POST',
    'DELETE',
    'OPTIONS',
  ],

  allowedHeaders: [
    'Content-Type',
    'Authorization',
    'X-Session',
    'X-Fin-Year',
    'Accept',
  ],

  exposedHeaders: ['Content-Disposition'],

  optionsSuccessStatus: 204,
};

const publicCors = cors({
  origin: '*',
  methods: ['GET', 'POST', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Accept'],
  optionsSuccessStatus: 204,
});

const publicEnquiryPath = `${env.apiBasePath}${env.routes.public}`;
app.options(`${publicEnquiryPath}/*`, publicCors);
app.use(publicEnquiryPath, publicCors);

app.use(compression({ threshold: 1024 }));
app.use(cors(corsOptions));
app.options('*', cors(corsOptions));

app.use(express.json({ limit: '20mb' }));
app.use(express.urlencoded({ extended: true, limit: '20mb' }));

const uploadDirSlug = String(
  env.storage.uploadDir || 'uploads'
).replace(/^\/+|\/+$/g, '');

app.use(
  `/${uploadDirSlug}`,
  express.static(path.resolve(process.cwd(), uploadDirSlug), {
    maxAge: '7d',
    etag: true,
  })
);

const api = express.Router();

// Your API routes below


api.get(env.routes.health, (_req, res) =>
  res.json({
    status: 'ok',
    service: 'studyjack-api',
    appName: env.appName,
    appVersion: env.appUpdate.latestVersion,
    database: 'mongodb',
    sections: [
      'Auth & Candidate Portal',
      'Lead & Admissions',
      'Batches Management',
      'Student Attendance',
      'Course Master',
      'Fee Collection',
      'Centres & Placements',
      'Exams & Questions',
      'Users & Role Menus',
      'Reports & Certificates',
    ],
  })
);
api.use(env.routes.auth, authRoutes);
api.use(env.routes.public, publicRoutes);
api.use(env.routes.seminarPublic, seminarPublicRouter);
api.use(env.routes.lookups, protect, (_req, res, next) => {
  res.set('Cache-Control', 'private, max-age=60, stale-while-revalidate=300');
  next();
}, lookupRouter);
api.use(env.routes.dashboard, protect, dashboardRouter);

// Section 1: Lead & Admissions
api.use(env.routes.onlineEnquiries, protect, requirePermission('enquiries', 'online-enquiries'), onlineEnquiryRouter);
api.use(env.routes.enquiries, protect, requirePermission('enquiries', 'online-enquiries'), enquiryRouter);
api.use(env.routes.seminarForms, protect, requirePermission('seminar-forms'), seminarFormRouter);
api.use(
  env.routes.students,
  protect,
  requirePermission('students', 'batches', 'batch-schedule', 'pay-fee', 'pending-fee', 'attendance', 'attendance-mark', 'attendance-sheet', 'exams'),
  studentRouter
);
api.use(env.routes.formAllocations, protect, requirePermission('form-allocations'), formAllocationRouter);

// Section 2 & 3: Batches & Attendance
api.use(env.routes.batchDays, protect, requirePermission('batch-days', 'batches', 'batch-schedule', 'batch-timetable'), batchDayRouter);
api.use(env.routes.classRooms, protect, requirePermission('batch-days', 'batches', 'batch-schedule', 'batch-timetable'), classRoomRouter);
api.use(env.routes.timeSchedules, protect, requirePermission('batch-days', 'batches', 'batch-schedule', 'batch-timetable'), timeScheduleRouter);
api.use(env.routes.batches, protect, requirePermission('batches', 'batch-schedule', 'batch-timetable', 'attendance', 'attendance-mark', 'attendance-sheet', 'attendance-report'), batchRouter);
api.use(env.routes.attendance, protect, requirePermission('attendance', 'attendance-mark', 'attendance-sheet', 'attendance-report'), attendanceRoutes);

// Course Master (reads shared across portals; Faculty writes scoped inside courseRouter)
api.use(env.routes.courses, protect, courseRouter);
api.use(env.routes.modules, protect, moduleRouter);
api.use(env.routes.syllabus, protect, syllabusRouter);
api.use(env.routes.topics, protect, topicRouter);
api.use(env.routes.offerTypes, protect, offerTypeRouter);

// Fees & Receipts & Online Payments & Coupons
api.use(env.routes.fees, protect, (req, res, next) => {
  // Students may view their own receipt via /receipt/:id
  if (req.user?.roleType === 'Student' && req.method === 'GET' && req.path.startsWith('/receipt/')) return next();
  return requirePermission('pay-fee', 'pending-fee', 'students')(req, res, next);
}, feeRoutes);
api.use(env.routes.payments, protect, paymentRoutes);
api.use(env.routes.coupons, protect, (req, res, next) => {
  if (req.user?.roleType === 'Student' && req.path.startsWith('/validate')) return next();
  return requirePermission('pay-fee', 'pending-fee')(req, res, next);
}, couponRoutes);

// Centres, Exams, Placements, Candidate Portal
api.use(env.routes.centres, protect, requirePermission('centres', 'users'), centreRouter);
api.use(env.routes.questions, protect, requirePermission('exams'), questionRouter);
api.use(env.routes.exams, protect, requirePermission('exams'), examScheduleRouter);
api.use(env.routes.examDetails, protect, requirePermission('exams'), examDetailRouter);
api.use(env.routes.results, protect, requirePermission('exams'), resultRouter);
api.use(env.routes.candidatePortal, protect, candidatePortalRouter);
api.use(env.routes.studentPortal, protect, studentPortalRouter);
api.use(env.routes.placements, protect, requirePermission('centres'), placementRouter);
api.use(env.routes.interviewTraining, protect, requirePermission('centres'), interviewTrainingRouter);

// Admin, Users, Role Menus, FinYear, Templates, Reports
api.use(env.routes.users, protect, requirePermission('users'), userRouter);
api.use(env.routes.menus, protect, requirePermission('users'), menuRouter);
api.use(env.routes.roleMenus, protect, requirePermission('users'), roleMenuRouter);
api.use(env.routes.finYears, protect, requirePermission('users'), finYearRouter);
api.use(env.routes.messageTemplates, protect, requirePermission('users'), messageTemplateRouter);
api.use(env.routes.reports, protect, requirePermission('reports'), reportRoutes);

app.use(env.apiBasePath, api);
app.use((_req, res) => res.status(404).json({ message: 'API endpoint not found' }));
app.use(errorHandler);

const start = async () => {
  await connectDB();
  await seedInitialData();
  app.listen(env.port, () => {
    console.log(`${env.appName} API listening on http://localhost:${env.port}${env.apiBasePath}`);
    warmLookupsCache();
  });
};

start().catch((err) => {
  console.error('Failed to start server:', err);
  process.exit(1);
});
