import dotenv from 'dotenv';
import { appUpdateConfig } from './appUpdate.js';

dotenv.config();

const normalizeOrigin = (url = '') =>
  String(url)
    .trim()
    .replace(/^['"]|['"]$/g, '')
    .replace(/\/+$/, '');
const parseOrigins = (...values) =>
  Array.from(
    new Set(
      values
        .flatMap((v) => String(v || '').split(','))
        .map(normalizeOrigin)
        .filter(Boolean)
    )
  );

export const env = {
  port: Number(process.env.PORT) || 5000,
  nodeEnv: process.env.NODE_ENV || 'development',
  // Auto-update config is managed directly in code: server/src/config/appUpdate.js
  appName: appUpdateConfig.appName,
  appUpdate: appUpdateConfig,
  databaseUrl: process.env.DATABASE_URL || '',
  mongodbUri: process.env.MONGODB_URI || process.env.MONGO_URI || process.env.DATABASE_URL || '',
  s3: {
    endpoint: process.env.AWS_ENDPOINT_URL_S3 || '',
    accessKeyId: process.env.AWS_ACCESS_KEY_ID || '',
    secretAccessKey: process.env.AWS_SECRET_ACCESS_KEY || '',
    region: process.env.AWS_REGION || 'us-east-2',
  },
  storage: {
    provider: (process.env.STORAGE_PROVIDER || 'cloudinary').trim().toLowerCase(),
    uploadDir: (process.env.UPLOAD_DIR || 'uploads').trim(),
  },
  cloudinary: {
    cloudName: process.env.CLOUDINARY_CLOUD_NAME || '',
    apiKey: process.env.CLOUDINARY_API_KEY || '',
    apiSecret: process.env.CLOUDINARY_API_SECRET || '',
    uploadPreset: process.env.CLOUDINARY_UPLOAD_PRESET || '',
    folder: process.env.CLOUDINARY_FOLDER || 'ojdsms/courses',
  },
  r2: {
    accountId: process.env.R2_ACCOUNT_ID || '',
    endpoint: process.env.R2_ENDPOINT || process.env.AWS_ENDPOINT_URL_S3 || '',
    accessKeyId: process.env.R2_ACCESS_KEY_ID || process.env.AWS_ACCESS_KEY_ID || '',
    secretAccessKey: process.env.R2_SECRET_ACCESS_KEY || process.env.AWS_SECRET_ACCESS_KEY || '',
    bucket: process.env.R2_BUCKET || '',
    publicUrl: (process.env.R2_PUBLIC_URL || '').replace(/\/+$/, ''),
  },
  razorpay: {
    keyId: (process.env.RAZORPAY_KEY_ID || '').trim(),
    keySecret: (process.env.RAZORPAY_KEY_SECRET || '').trim(),
    currency: (process.env.RAZORPAY_CURRENCY || 'INR').trim().toUpperCase(),
  },
  jwtSecret: process.env.JWT_SECRET || 'ojdsms_dev_secret',
  jwtExpiresIn: process.env.JWT_EXPIRES_IN || '7d',
  clientUrl: normalizeOrigin(process.env.CLIENT_URL || 'http://localhost:5173'),
  corsOrigins: parseOrigins(
    process.env.CLIENT_URL,
    process.env.CORS_ORIGINS,
    'http://localhost:5173',
    'http://127.0.0.1:5173',
    'https://studyjack.onrender.com',
    'https://student-management-system-mern-1.onrender.com',
    'https://student-management-system-mern-mnmr.onrender.com'
  ),
  apiBasePath: process.env.API_BASE_PATH || '/api/v1',
  routes: {
    health: process.env.API_HEALTH_ROUTE || '/health',
    auth: process.env.API_AUTH_ROUTE || '/auth',
    public: process.env.API_PUBLIC_ROUTE || '/public',
    lookups: process.env.API_LOOKUP_ROUTE || '/lookups',
    dashboard: process.env.API_DASHBOARD_ROUTE || '/dashboard',
    enquiries: process.env.API_ENQUIRIES_ROUTE || '/enquiries',
    onlineEnquiries: process.env.API_ONLINE_ENQUIRIES_ROUTE || '/online-enquiries',
    seminarForms: process.env.API_SEMINAR_FORMS_ROUTE || '/seminar-forms',
    seminarPublic: process.env.API_SEMINAR_PUBLIC_ROUTE || '/seminar-public',
    students: process.env.API_STUDENTS_ROUTE || '/students',
    formAllocations: process.env.API_FORM_ALLOCATIONS_ROUTE || '/form-allocations',
    batchDays: process.env.API_BATCH_DAYS_ROUTE || '/batch-days',
    classRooms: process.env.API_CLASS_ROOMS_ROUTE || '/class-rooms',
    timeSchedules: process.env.API_TIME_SCHEDULES_ROUTE || '/time-schedules',
    batches: process.env.API_BATCHES_ROUTE || '/batches',
    attendance: process.env.API_ATTENDANCE_ROUTE || '/attendance',
    courses: process.env.API_COURSES_ROUTE || '/courses',
    modules: process.env.API_MODULES_ROUTE || '/modules',
    syllabus: process.env.API_SYLLABUS_ROUTE || '/syllabus',
    topics: process.env.API_TOPICS_ROUTE || '/topics',
    offerTypes: process.env.API_OFFER_TYPES_ROUTE || '/offer-types',
    centres: process.env.API_CENTRES_ROUTE || '/centres',
    fees: process.env.API_FEES_ROUTE || '/fees',
    payments: process.env.API_PAYMENTS_ROUTE || '/payments',
    coupons: process.env.API_COUPONS_ROUTE || '/coupons',
    exams: process.env.API_EXAMS_ROUTE || '/exams',
    examDetails: process.env.API_EXAM_DETAILS_ROUTE || '/exam-details',
    questions: process.env.API_QUESTIONS_ROUTE || '/questions',
    results: process.env.API_RESULTS_ROUTE || '/results',
    placements: process.env.API_PLACEMENTS_ROUTE || '/placements',
    interviewTraining: process.env.API_INTERVIEW_TRAINING_ROUTE || '/interview-training',
    users: process.env.API_USERS_ROUTE || '/users',
    menus: process.env.API_MENUS_ROUTE || '/menus',
    roleMenus: process.env.API_ROLE_MENUS_ROUTE || '/role-menus',
    finYears: process.env.API_FIN_YEARS_ROUTE || '/fin-years',
    messageTemplates: process.env.API_MESSAGE_TEMPLATES_ROUTE || '/message-templates',
    reports: process.env.API_REPORTS_ROUTE || '/reports',
    candidatePortal: process.env.API_CANDIDATE_PORTAL_ROUTE || '/candidate-portal',
    studentPortal: process.env.API_STUDENT_PORTAL_ROUTE || '/student-portal',
  },
  seed: {
    adminUser: process.env.SEED_ADMIN_USER || 'admin',
    adminPassword: process.env.SEED_ADMIN_PASSWORD || '111111',
  },
};
