import crypto from 'node:crypto';
import { env } from '../config/env.js';

const RAZORPAY_API = 'https://api.razorpay.com/v1';

const round2 = (n) => Math.round(Number(n || 0) * 100) / 100;

export const isRazorpayConfigured = () =>
  Boolean(env.razorpay?.keyId && env.razorpay?.keySecret);

const getAuthHeader = () => {
  if (!isRazorpayConfigured()) {
    const missing = [
      !env.razorpay?.keyId ? 'RAZORPAY_KEY_ID' : null,
      !env.razorpay?.keySecret ? 'RAZORPAY_KEY_SECRET' : null,
    ].filter(Boolean);
    const err = new Error(`Razorpay is not configured on this server (missing: ${missing.join(', ')}).`);
    err.statusCode = 503;
    throw err;
  }
  const token = Buffer.from(`${env.razorpay.keyId}:${env.razorpay.keySecret}`).toString('base64');
  return `Basic ${token}`;
};

export const razorpayRequest = async (path, { method = 'GET', body } = {}) => {
  const res = await fetch(`${RAZORPAY_API}${path}`, {
    method,
    headers: {
      Authorization: getAuthHeader(),
      ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}),
    },
    ...(body !== undefined ? { body: JSON.stringify(body) } : {}),
  });

  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const msg = data?.error?.description || data?.error?.reason || `Razorpay API error (${res.status})`;
    const err = new Error(msg);
    err.statusCode = res.status >= 400 && res.status < 500 ? 400 : 502;
    err.razorpayError = data?.error || null;
    throw err;
  }
  return data;
};

export const createRazorpayOrder = async ({ amountInr, receipt, notes = {} }) => {
  const amountPaise = Math.round(Number(amountInr || 0) * 100);
  if (amountPaise < 100) {
    const err = new Error('Minimum online payment amount is Rs. 1');
    err.statusCode = 400;
    throw err;
  }
  const cleanNotes = {};
  for (const [k, v] of Object.entries(notes || {})) {
    if (v !== undefined && v !== null && v !== '') {
      cleanNotes[String(k).slice(0, 40)] = String(v).slice(0, 200);
    }
  }
  return razorpayRequest('/orders', {
    method: 'POST',
    body: {
      amount: amountPaise,
      currency: env.razorpay.currency || 'INR',
      receipt: String(receipt || '').slice(0, 40),
      notes: cleanNotes,
    },
  });
};

export const verifyRazorpaySignature = ({ orderId, paymentId, signature }) => {
  if (!orderId || !paymentId || !signature || !env.razorpay?.keySecret) return false;
  const expected = crypto
    .createHmac('sha256', env.razorpay.keySecret)
    .update(`${orderId}|${paymentId}`)
    .digest('hex');
  const a = Buffer.from(expected, 'utf8');
  const b = Buffer.from(String(signature), 'utf8');
  return a.length === b.length && crypto.timingSafeEqual(a, b);
};

export const fetchAndEnsureCapturedPayment = async (paymentId, expectedAmountInr) => {
  let payment = await razorpayRequest(`/payments/${encodeURIComponent(paymentId)}`);
  if (payment.status === 'authorized') {
    const captureAmount = Math.round(Number(expectedAmountInr || 0) * 100) || payment.amount;
    payment = await razorpayRequest(`/payments/${encodeURIComponent(paymentId)}/capture`, {
      method: 'POST',
      body: {
        amount: captureAmount,
        currency: payment.currency || env.razorpay.currency || 'INR',
      },
    });
  }

  const amountInr = round2((payment.amount || 0) / 100);
  const gatewayFee = round2((payment.fee || 0) / 100);
  const gatewayTax = round2((payment.tax || 0) / 100);
  const settledAmount = round2(Math.max(0, amountInr - gatewayFee - gatewayTax));
  const acq = payment.acquirer_data || {};
  const acquirerRef = acq.rrn || acq.upi_transaction_id || acq.bank_transaction_id || acq.auth_code || '';

  return {
    id: payment.id,
    orderId: payment.order_id || '',
    status: payment.status || '',
    amountInr,
    method: payment.method || 'online',
    vpa: payment.vpa || '',
    bank: payment.bank || '',
    wallet: payment.wallet || '',
    cardLast4: payment.card?.last4 || '',
    cardNetwork: payment.card?.network || '',
    email: payment.email || '',
    contact: payment.contact || '',
    acquirerRef,
    gatewayFee,
    gatewayTax,
    settledAmount,
    settlementId: payment.settlement_id || '',
    raw: payment,
  };
};

export const fetchRazorpaySettlements = async ({ count = 25, skip = 0 } = {}) => {
  const [settlementsRes, paymentsRes] = await Promise.all([
    razorpayRequest(`/settlements?count=${count}&skip=${skip}`).catch(() => ({ items: [] })),
    razorpayRequest(`/payments?count=50`).catch(() => ({ items: [] })),
  ]);
  return {
    settlements: settlementsRes.items || [],
    payments: paymentsRes.items || [],
  };
};

