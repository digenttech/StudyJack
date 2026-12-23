import path from 'node:path';
import express from 'express';
import cors from 'cors';
import { env } from './config/env.js';
import { connectDB } from './config/db.js';
import { seedInitialData } from './config/seed.js';
import { protect } from './middleware/auth.js';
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

app.use(cors(corsOptions));
app.options('*', cors(corsOptions));

app.use(express.json({ limit: '20mb' }));
app.use(express.urlencoded({ extended: true, limit: '20mb' }));

const uploadDirSlug = String(
  env.storage.uploadDir || 'uploads'
).replace(/^\/+|\/+$/g, '');

app.use(
  `/${uploadDirSlug}`,
  express.static(path.resolve(process.cwd(), uploadDirSlug))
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
api.use(env.routes.lookups, protect, lookupRouter);
api.use(env.routes.dashboard, protect, dashboardRouter);

// Section 1: Lead & Admissions
api.use(env.routes.onlineEnquiries, protect, onlineEnquiryRouter);
api.use(env.routes.enquiries, protect, enquiryRouter);
api.use(env.routes.seminarForms, protect, seminarFormRouter);
api.use(env.routes.students, protect, studentRouter);
api.use(env.routes.formAllocations, protect, formAllocationRouter);

// Section 2 & 3: Batches & Attendance
api.use(env.routes.batchDays, protect, batchDayRouter);
api.use(env.routes.classRooms, protect, classRoomRouter);
api.use(env.routes.timeSchedules, protect, timeScheduleRouter);
api.use(env.routes.batches, protect, batchRouter);
api.use(env.routes.attendance, protect, attendanceRoutes);

// Course Master
api.use(env.routes.courses, protect, courseRouter);
api.use(env.routes.modules, protect, moduleRouter);
api.use(env.routes.syllabus, protect, syllabusRouter);
api.use(env.routes.topics, protect, topicRouter);
api.use(env.routes.offerTypes, protect, offerTypeRouter);

// Fees & Receipts & Online Payments & Coupons
api.use(env.routes.fees, protect, feeRoutes);
api.use(env.routes.payments, protect, paymentRoutes);
api.use(env.routes.coupons, protect, couponRoutes);

// Centres, Exams, Placements, Candidate Portal
api.use(env.routes.centres, protect, centreRouter);
api.use(env.routes.questions, protect, questionRouter);
api.use(env.routes.exams, protect, examScheduleRouter);
api.use(env.routes.examDetails, protect, examDetailRouter);
api.use(env.routes.results, protect, resultRouter);
api.use(env.routes.candidatePortal, protect, candidatePortalRouter);
api.use(env.routes.studentPortal, protect, studentPortalRouter);
api.use(env.routes.placements, protect, placementRouter);
api.use(env.routes.interviewTraining, protect, interviewTrainingRouter);

// Admin, Users, Role Menus, FinYear, Templates, Reports
api.use(env.routes.users, protect, userRouter);
api.use(env.routes.menus, protect, menuRouter);
api.use(env.routes.roleMenus, protect, roleMenuRouter);
api.use(env.routes.finYears, protect, finYearRouter);
api.use(env.routes.messageTemplates, protect, messageTemplateRouter);
api.use(env.routes.reports, protect, reportRoutes);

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
