import express from 'express';
import { prisma } from '../config/db.js';
import { asyncHandler } from '../utils/crudFactory.js';
import { formatApi } from '../utils/prismaFormat.js';
import { getOrSetCache, invalidateCache } from '../utils/cache.js';
import { normalizeBatchMode } from '../utils/batchAssignment.js';
import { DEEP_COURSE_INCLUDE, formatCourseStructure, loadCourseStructure } from '../utils/courseStructure.js';
import { isRazorpayConfigured } from '../utils/razorpay.js';

const router = express.Router();

router.get('/courses', asyncHandler(async (req, res) => {
  const category = String(req.query.category || '').trim();
  const search = String(req.query.search || '').trim();

  const loadList = async () => {
    const where = { isActive: true };
    if (category) where.category = category;
    if (search) {
      where.OR = ['name', 'fullName', 'shortName', 'category', 'eligibility', 'description'].map((f) => ({
        [f]: { contains: search, mode: 'insensitive' },
      }));
    }
    const items = await prisma.course.findMany({
      where,
      include: DEEP_COURSE_INCLUDE,
      orderBy: [{ category: 'asc' }, { name: 'asc' }],
    });
    return Promise.all(items.map((item) => formatCourseStructure(item)));
  };

  const courses = search
    ? await loadList()
    : await getOrSetCache(`public:courses:${category || 'all'}`, 60_000, loadList);

  const centres = await getOrSetCache('public:centres', 60_000, async () =>
    formatApi(
      await prisma.centre.findMany({
        where: { isActive: true },
        select: { id: true, name: true, branchCode: true, address: true, contact: true, email: true },
        orderBy: { name: 'asc' },
      })
    )
  );

  res.json({
    courses,
    centres,
    razorpayConfigured: isRazorpayConfigured(),
  });
}));

router.get('/courses/:id', asyncHandler(async (req, res) => {
  const structured = await loadCourseStructure(req.params.id);
  if (!structured || !structured.isActive) {
    return res.status(404).json({ message: 'Course not found' });
  }
  res.json({
    ...structured,
    isEnrolled: false,
    razorpayConfigured: isRazorpayConfigured(),
  });
}));

router.post('/enquiry', asyncHandler(async (req, res) => {
  const b = req.body || {};
  const name = String(b.fullname ?? b.fullName ?? b.full_name ?? b.name ?? '').trim();
  const phone = String(b.phonenumber ?? b.phoneNumber ?? b.phone_number ?? b.phone ?? b.mobile ?? '').trim();
  const email = String(b.email ?? '').trim().toLowerCase();
  const rawCourses = b.courses ?? b.course ?? '';
  const course = Array.isArray(rawCourses)
    ? rawCourses.map((c) => String(c || '').trim()).filter(Boolean).join(', ')
    : String(rawCourses || '').trim();
  const location = String(b.location ?? b.city ?? b.address ?? '').trim();
  const remark = String(b.msg ?? b.message ?? b.remark ?? '').trim();
  const batchMode = normalizeBatchMode(b.batchMode || 'Online');

  if (!name || phone.replace(/\D/g, '').length < 10) {
    return res.status(400).json({ message: 'Fullname and a valid 10-digit phonenumber are required' });
  }

  const created = await prisma.onlineEnquiry.create({
    data: {
      name,
      phone,
      email,
      course,
      location,
      batchMode,
      remark: remark || 'Website Online Enquiry',
    },
  });

  invalidateCache('onlineEnquiries', 'enquiries', 'dashboard');
  res.status(201).json({
    saved: true,
    enquiry: formatApi(created),
    message: 'Thank you! Our counseling team will call you shortly.',
  });
}));

export default router;

