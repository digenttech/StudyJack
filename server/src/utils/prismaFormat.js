const PRIVATE_FIELDS = new Set(['password', 'resetToken', 'resetTokenExpiry']);

export const extractId = (val) => {
  if (!val) return null;
  if (typeof val === 'string') return val.trim() || null;
  if (typeof val === 'object') return val._id || val.id || null;
  return null;
};

export const extractIds = (arr) => {
  if (!Array.isArray(arr)) return [];
  const seen = new Set();
  for (const item of arr) {
    const id = extractId(item);
    if (id) seen.add(id);
  }
  return Array.from(seen);
};

export const toDate = (val, fallback = undefined) => {
  if (val === undefined) return fallback;
  if (val === null || val === '') return null;
  const d = new Date(val);
  return Number.isNaN(d.getTime()) ? fallback : d;
};

export const toNum = (val, fallback = 0) => {
  if (val === undefined || val === null || val === '') return fallback;
  const n = Number(val);
  return Number.isNaN(n) ? fallback : n;
};

export const pickFields = (body = {}, allowed = []) => {
  const out = {};
  for (const k of allowed) {
    if (body[k] !== undefined) out[k] = body[k];
  }
  return out;
};

/**
 * Recursively convert Prisma records to API JSON compatible with existing client expectations:
 * - Exposes `_id` alongside `id`
 * - Strips private credential fields (`password`, `resetToken`, `resetTokenExpiry`)
 * - Maps `O_Level` CourseCategory enum back to `'O Level'`
 * - Mirrors unpopulated `<rel>Id` foreign keys onto `<rel>` (matching unpopulated Mongoose refs)
 */
export const formatApi = (val) => {
  if (val === null || val === undefined || typeof val !== 'object' || val instanceof Date) {
    return val;
  }
  if (Array.isArray(val)) {
    return val.map(formatApi);
  }

  const out = {};
  if (typeof val.id === 'string') {
    out._id = val.id;
  }

  for (const [k, v] of Object.entries(val)) {
    if (PRIVATE_FIELDS.has(k)) continue;
    if (k === 'courseCategory' && v === 'O_Level') {
      out[k] = 'O Level';
    } else {
      out[k] = formatApi(v);
    }
  }

  // Mirror `<rel>Id` -> `<rel>` when relation object wasn't included
  for (const k of Object.keys(val)) {
    if (k.length > 2 && k.endsWith('Id')) {
      const rel = k.slice(0, -2);
      if (!(rel in val) && rel !== 'id') {
        out[rel] = val[k];
      }
    }
  }

  return out;
};

export const nextSeqSuffix = async (delegate, field, regex, offset = 0) => {
  const rows = await delegate.findMany({
    select: { [field]: true },
    orderBy: { createdAt: 'desc' },
    take: 250,
  });
  let max = offset;
  for (const row of rows) {
    const match = String(row[field] || '').match(regex);
    if (match) {
      const num = Number(match[1]);
      if (!Number.isNaN(num) && num > max) max = num;
    }
  }
  return max + 1;
};

export const mapCourseCategoryToDb = (val) => {
  if (val === 'O Level' || val === 'O_Level') return 'O_Level';
  if (val === 'CCC') return 'CCC';
  return 'Other';
};

export const relMany = (ids, isNew) => ({
  [isNew ? 'connect' : 'set']: extractIds(ids).map((id) => ({ id })),
});

export const assignFk = (target, source, bodyKey, fkKey = `${bodyKey}Id`) => {
  if (source[bodyKey] !== undefined) {
    target[fkKey] = extractId(source[bodyKey]) || null;
  } else if (source[fkKey] !== undefined) {
    target[fkKey] = extractId(source[fkKey]) || null;
  }
};
