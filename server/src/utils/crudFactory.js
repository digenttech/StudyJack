import express from 'express';
import { formatApi } from './prismaFormat.js';
import { getOrSetCache, invalidateCache } from './cache.js';

export const DEFAULT_PAGE_LIMIT = 25;
export const MAX_PAGE_LIMIT = 100;

export const asyncHandler = (fn) => (req, res, next) =>
  Promise.resolve(fn(req, res, next)).catch(next);

export function parsePagination(req, { defaultLimit = DEFAULT_PAGE_LIMIT, maxLimit = MAX_PAGE_LIMIT } = {}) {
  const paginated = req.query.paginated === '1' || req.query.page !== undefined;
  const hasLimit =
    paginated ||
    req.query.limit !== undefined ||
    req.query.offset !== undefined;

  const rawLimit = Number(req.query.limit ?? defaultLimit);
  const limit = Number.isFinite(rawLimit) && rawLimit > 0
    ? Math.min(maxLimit, Math.floor(rawLimit))
    : defaultLimit;

  let offset = 0;
  if (req.query.offset !== undefined) {
    const rawOffset = Number(req.query.offset);
    offset = Number.isFinite(rawOffset) && rawOffset > 0 ? Math.floor(rawOffset) : 0;
  } else if (req.query.page !== undefined) {
    const rawPage = Number(req.query.page);
    const page = Number.isFinite(rawPage) && rawPage > 1 ? Math.floor(rawPage) : 1;
    offset = (page - 1) * limit;
  }

  return { paginated, hasLimit, limit, offset };
}

export function buildPaginatedResponse(items, total, { limit, offset }, extra = {}) {
  const formatted = formatApi(items);
  return {
    items: formatted,
    total,
    limit,
    offset,
    hasMore: offset + formatted.length < total,
    ...extra,
  };
}

export const createCrudRouter = (delegate, opts = {}) => {
  const router = express.Router();
  const {
    searchFields = [],
    include = undefined,
    listInclude = undefined,
    orderBy = { createdAt: 'desc' },
    buildFilter,
    buildSummary,
    mapInput,
    beforeSave,
    afterSave,
    afterDelete,
    trackAudit = false,
    relationLoadStrategy = 'join',
    cachePrefix = '',
    cacheTtlMs = 60_000,
    invalidateKeys = [],
    needsExisting = undefined,
    defaultLimit = DEFAULT_PAGE_LIMIT,
  } = opts;

  const buildIncludeOpts = (inc) =>
    inc ? { include: inc, ...(relationLoadStrategy ? { relationLoadStrategy } : {}) } : {};

  const includeOpts = buildIncludeOpts(include);
  const listIncludeOpts = buildIncludeOpts(listInclude ?? include);

  const shouldFetchExistingOnPut =
    needsExisting ?? ((mapInput && mapInput.length >= 4) || (beforeSave && beforeSave.length >= 4));

  const bustCaches = () => {
    const keys = ['dashboard', ...invalidateKeys];
    if (cachePrefix) keys.push(cachePrefix, 'lookups');
    invalidateCache(...keys);
  };

  router.get('/', asyncHandler(async (req, res) => {
    const fetchList = async () => {
      const where = buildFilter ? await buildFilter(req) : {};
      const search = (req.query.search || '').trim();
      if (search && searchFields.length) {
        where.AND = [
          ...(Array.isArray(where.AND) ? where.AND : []),
          {
            OR: searchFields.map((f) => ({
              [f]: { contains: search, mode: 'insensitive' },
            })),
          },
        ];
      }

      const pg = parsePagination(req, { defaultLimit });
      if (pg.paginated) {
        const [total, items, summary] = await Promise.all([
          delegate.count({ where }),
          delegate.findMany({
            where,
            ...listIncludeOpts,
            orderBy,
            skip: pg.offset,
            take: pg.limit,
          }),
          buildSummary ? buildSummary(where, req) : Promise.resolve(undefined),
        ]);
        return buildPaginatedResponse(
          items,
          total,
          pg,
          summary !== undefined ? { summary } : {}
        );
      }

      const items = await delegate.findMany({
        where,
        ...listIncludeOpts,
        orderBy,
        ...(pg.hasLimit ? { skip: pg.offset, take: pg.limit } : {}),
      });
      return formatApi(items);
    };

    const search = (req.query.search || '').trim();
    if (cachePrefix && !search) {
      const sessKey = req.sessionCtx?.key || 'ALL';
      const key = `${cachePrefix}:list:${sessKey}:${req.originalUrl}`;
      const payload = await getOrSetCache(key, cacheTtlMs, fetchList);
      return res.json(payload);
    }

    res.json(await fetchList());
  }));

  router.get('/:id', asyncHandler(async (req, res) => {
    const item = await delegate.findUnique({
      where: { id: req.params.id },
      ...includeOpts,
    });
    if (!item) return res.status(404).json({ message: 'Record not found' });
    res.json(formatApi(item));
  }));

  const trackCreateAudit = Boolean(trackAudit);
  const trackUpdateAudit = trackAudit === true;

  router.post('/', asyncHandler(async (req, res) => {
    let data = mapInput ? await mapInput(req.body, req, true) : { ...req.body };
    if (trackCreateAudit && req.user?.id && data.createdById === undefined) {
      data.createdById = req.user.id;
    }
    if (beforeSave) {
      const next = await beforeSave(data, req, true);
      if (next) data = next;
    }
    const created = await delegate.create({
      data,
      ...includeOpts,
    });
    const extra = afterSave ? await afterSave(created, req, true) : null;
    bustCaches();
    res.status(201).json(extra ? { ...formatApi(created), ...extra } : formatApi(created));
  }));

  router.put('/:id', asyncHandler(async (req, res) => {
    let existing = null;
    if (shouldFetchExistingOnPut) {
      existing = await delegate.findUnique({ where: { id: req.params.id } });
      if (!existing) return res.status(404).json({ message: 'Record not found' });
    }

    let data = mapInput ? await mapInput(req.body, req, false, existing) : { ...req.body };
    if (trackUpdateAudit && req.user?.id && data.modifiedById === undefined) {
      data.modifiedById = req.user.id;
    }
    if (beforeSave) {
      const next = await beforeSave(data, req, false, existing);
      if (next) data = next;
    }
    const updated = await delegate.update({
      where: { id: req.params.id },
      data,
      ...includeOpts,
    });
    const extra = afterSave ? await afterSave(updated, req, false) : null;
    bustCaches();
    res.json(extra ? { ...formatApi(updated), ...extra } : formatApi(updated));
  }));

  router.patch('/:id/status', asyncHandler(async (req, res) => {
    let nextActive = typeof req.body.isActive === 'boolean' ? req.body.isActive : undefined;
    if (nextActive === undefined) {
      const existing = await delegate.findUnique({
        where: { id: req.params.id },
        select: { isActive: true },
      });
      if (!existing) return res.status(404).json({ message: 'Record not found' });
      nextActive = !existing.isActive;
    }

    const updated = await delegate.update({
      where: { id: req.params.id },
      data: {
        isActive: nextActive,
        ...(trackUpdateAudit && req.user?.id ? { modifiedById: req.user.id } : {}),
      },
      ...includeOpts,
    });
    bustCaches();
    res.json(formatApi(updated));
  }));

  router.delete('/:id', asyncHandler(async (req, res) => {
    const existing = afterDelete ? await delegate.findUnique({ where: { id: req.params.id } }) : null;
    await delegate.delete({ where: { id: req.params.id } });
    if (afterDelete && existing) await afterDelete(existing, req);
    bustCaches();
    res.json({ message: 'Deleted successfully', id: req.params.id });
  }));

  return router;
};
