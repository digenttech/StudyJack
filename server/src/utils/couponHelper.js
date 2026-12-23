import { prisma } from '../config/db.js';

const round2 = (n) => Math.round(Number(n || 0) * 100) / 100;

export const normalizeCouponCode = (code) =>
  String(code || '')
    .trim()
    .toUpperCase()
    .replace(/\s+/g, '');

export async function evaluateCoupon({ code, courseId, purpose = 'FeePayment', baseAmount }) {
  const cleanCode = normalizeCouponCode(code);
  const base = Math.max(0, round2(baseAmount));
  if (!cleanCode) {
    return { coupon: null, couponCode: '', couponDiscount: 0, finalAmount: base };
  }

  const coupon = await prisma.coupon.findUnique({ where: { code: cleanCode } });
  if (!coupon || !coupon.isActive) {
    const err = new Error(`Coupon code "${cleanCode}" is invalid or inactive`);
    err.statusCode = 400;
    throw err;
  }

  if (coupon.expiresAt && new Date(coupon.expiresAt) < new Date()) {
    const err = new Error(`Coupon code "${cleanCode}" has expired`);
    err.statusCode = 400;
    throw err;
  }

  if (Number(coupon.usageLimit || 0) > 0 && Number(coupon.usedCount || 0) >= Number(coupon.usageLimit)) {
    const err = new Error(`Coupon code "${cleanCode}" usage limit reached`);
    err.statusCode = 400;
    throw err;
  }

  if (coupon.applicableScope && coupon.applicableScope !== 'All' && coupon.applicableScope !== purpose) {
    const err = new Error(
      `Coupon "${cleanCode}" is only valid for ${coupon.applicableScope === 'CoursePurchase' ? 'buying a new course' : 'fee payments'}`
    );
    err.statusCode = 400;
    throw err;
  }

  if (coupon.courseId && courseId && String(coupon.courseId) !== String(courseId)) {
    const err = new Error(`Coupon "${cleanCode}" does not apply to the selected course`);
    err.statusCode = 400;
    throw err;
  }

  if (Number(coupon.minAmount || 0) > 0 && base < Number(coupon.minAmount)) {
    const err = new Error(`Minimum amount of Rs. ${coupon.minAmount} is required for coupon "${cleanCode}"`);
    err.statusCode = 400;
    throw err;
  }

  let discount = 0;
  if (coupon.discountType === 'Percent') {
    const raw = round2((base * Number(coupon.discountValue || 0)) / 100);
    const maxCap = Number(coupon.maxDiscount || 0);
    discount = maxCap > 0 ? Math.min(raw, maxCap) : raw;
  } else {
    discount = round2(coupon.discountValue || 0);
  }

  discount = Math.min(base, Math.max(0, round2(discount)));
  return {
    coupon,
    couponCode: coupon.code,
    couponDiscount: discount,
    finalAmount: round2(Math.max(0, base - discount)),
  };
}

