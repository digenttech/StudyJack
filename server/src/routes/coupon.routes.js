import express from 'express';
import { prisma } from '../config/db.js';
import { asyncHandler, buildPaginatedResponse, parsePagination } from '../utils/crudFactory.js';
import { formatApi, toDate, toNum } from '../utils/prismaFormat.js';
import { evaluateCoupon, normalizeCouponCode } from '../utils/couponHelper.js';

const router = express.Router();

const requireStaff = (req, res, next) => {
  if (req.user?.roleType === 'Student') {
    return res.status(403).json({ message: 'Staff or Admin access required' });
  }
  return next();
};

// Active promo offers available for checkout
router.get('/active', asyncHandler(async (req, res) => {
  const { courseId, purpose } = req.query;
  const now = new Date();
  const rows = await prisma.coupon.findMany({
    where: {
      isActive: true,
      OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
    },
    relationLoadStrategy: 'join',
    include: { course: { select: { id: true, name: true } } },
    orderBy: [{ discountValue: 'desc' }, { createdAt: 'desc' }],
  });

  const eligible = rows.filter((c) => {
    if (Number(c.usageLimit || 0) > 0 && Number(c.usedCount || 0) >= Number(c.usageLimit)) return false;
    if (purpose && c.applicableScope !== 'All' && c.applicableScope !== String(purpose)) return false;
    if (courseId && c.courseId && String(c.courseId) !== String(courseId)) return false;
    return true;
  });

  res.json(formatApi(eligible));
}));

// Validate a coupon code live against selected amount/course
router.post('/validate', asyncHandler(async (req, res) => {
  const { code, courseId, purpose = 'FeePayment', baseAmount = 0 } = req.body;
  if (!String(code || '').trim()) {
    return res.status(400).json({ message: 'Please enter a coupon code' });
  }
  const result = await evaluateCoupon({
    code,
    courseId,
    purpose,
    baseAmount: Number(baseAmount || 0),
  });
  res.json({
    valid: true,
    couponCode: result.couponCode,
    couponDiscount: result.couponDiscount,
    finalAmount: result.finalAmount,
    discountType: result.coupon.discountType,
    discountValue: result.coupon.discountValue,
    description: result.coupon.description,
  });
}));

// Admin/Staff full coupon management
router.get('/', asyncHandler(async (req, res) => {
  const pg = parsePagination(req);
  const where = req.user?.roleType === 'Student'
    ? { isActive: true, OR: [{ expiresAt: null }, { expiresAt: { gte: new Date() } }] }
    : {};
  if (pg.paginated) {
    const [total, rows] = await Promise.all([
      prisma.coupon.count({ where }),
      prisma.coupon.findMany({
        where,
        relationLoadStrategy: 'join',
        include: { course: { select: { id: true, name: true } } },
        orderBy: { createdAt: 'desc' },
        skip: pg.offset,
        take: pg.limit,
      }),
    ]);
    return res.json(buildPaginatedResponse(rows, total, pg));
  }

  const rows = await prisma.coupon.findMany({
    where,
    relationLoadStrategy: 'join',
    include: { course: { select: { id: true, name: true } } },
    orderBy: { createdAt: 'desc' },
    ...(pg.hasLimit ? { skip: pg.offset, take: pg.limit } : {}),
  });
  res.json(formatApi(rows));
}));

router.post('/', requireStaff, asyncHandler(async (req, res) => {
  const code = normalizeCouponCode(req.body.code);
  const discountValue = toNum(req.body.discountValue, 0);
  if (!code || !(discountValue > 0)) {
    return res.status(400).json({ message: 'Valid coupon code and positive discount value are required' });
  }
  if (req.body.discountType === 'Percent' && discountValue > 100) {
    return res.status(400).json({ message: 'Percentage discount cannot exceed 100%' });
  }

  const existing = await prisma.coupon.findUnique({ where: { code } });
  if (existing) {
    return res.status(409).json({ message: `Coupon code "${code}" already exists` });
  }

  const created = await prisma.coupon.create({
    data: {
      code,
      description: String(req.body.description || '').trim(),
      discountType: req.body.discountType === 'Percent' ? 'Percent' : 'Flat',
      discountValue,
      maxDiscount: Math.max(0, toNum(req.body.maxDiscount, 0)),
      minAmount: Math.max(0, toNum(req.body.minAmount, 0)),
      applicableScope: ['All', 'CoursePurchase', 'FeePayment'].includes(req.body.applicableScope)
        ? req.body.applicableScope
        : 'All',
      courseId: req.body.courseId || null,
      usageLimit: Math.max(0, Math.round(toNum(req.body.usageLimit, 0))),
      expiresAt: req.body.expiresAt ? toDate(req.body.expiresAt, null) : null,
      isActive: req.body.isActive !== false,
      createdById: req.user?.id || null,
    },
    include: { course: { select: { id: true, name: true } } },
  });
  res.status(201).json(formatApi(created));
}));

router.put('/:id', requireStaff, asyncHandler(async (req, res) => {
  const code = normalizeCouponCode(req.body.code);
  const discountValue = toNum(req.body.discountValue, 0);
  if (!code || !(discountValue > 0)) {
    return res.status(400).json({ message: 'Valid coupon code and positive discount value are required' });
  }
  const updated = await prisma.coupon.update({
    where: { id: req.params.id },
    data: {
      code,
      description: String(req.body.description || '').trim(),
      discountType: req.body.discountType === 'Percent' ? 'Percent' : 'Flat',
      discountValue,
      maxDiscount: Math.max(0, toNum(req.body.maxDiscount, 0)),
      minAmount: Math.max(0, toNum(req.body.minAmount, 0)),
      applicableScope: ['All', 'CoursePurchase', 'FeePayment'].includes(req.body.applicableScope)
        ? req.body.applicableScope
        : 'All',
      courseId: req.body.courseId || null,
      usageLimit: Math.max(0, Math.round(toNum(req.body.usageLimit, 0))),
      expiresAt: req.body.expiresAt ? toDate(req.body.expiresAt, null) : null,
      ...(req.body.isActive !== undefined ? { isActive: Boolean(req.body.isActive) } : {}),
    },
    include: { course: { select: { id: true, name: true } } },
  });
  res.json(formatApi(updated));
}));

router.patch('/:id/status', requireStaff, asyncHandler(async (req, res) => {
  const item = await prisma.coupon.findUnique({ where: { id: req.params.id } });
  if (!item) return res.status(404).json({ message: 'Coupon not found' });
  const updated = await prisma.coupon.update({
    where: { id: item.id },
    data: { isActive: !item.isActive },
    include: { course: { select: { id: true, name: true } } },
  });
  res.json(formatApi(updated));
}));

router.delete('/:id', requireStaff, asyncHandler(async (req, res) => {
  await prisma.coupon.delete({ where: { id: req.params.id } });
  res.json({ deleted: true });
}));

export default router;

