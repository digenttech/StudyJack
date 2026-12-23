import express from 'express';
import bcrypt from 'bcryptjs';
import { prisma } from '../config/db.js';
import { createCrudRouter, asyncHandler, parsePagination, buildPaginatedResponse } from '../utils/crudFactory.js';
import { assignFk, formatApi, pickFields, toNum } from '../utils/prismaFormat.js';
import { getOrSetCache, invalidateCache } from '../utils/cache.js';

export const userRouter = express.Router();

userRouter.get('/', asyncHandler(async (req, res) => {
  const where = {};
  if (req.query.roleType) where.roleType = String(req.query.roleType);
  if (req.query.search) {
    const q = req.query.search.trim();
    if (q) {
      where.OR = [
        { name: { contains: q, mode: 'insensitive' } },
        { loginName: { contains: q, mode: 'insensitive' } },
        { mobile: { contains: q, mode: 'insensitive' } },
        { email: { contains: q, mode: 'insensitive' } },
      ];
    }
  }
  const pg = parsePagination(req);
  if (pg.paginated) {
    const [total, users] = await Promise.all([
      prisma.user.count({ where }),
      prisma.user.findMany({
        where,
        relationLoadStrategy: 'join',
        include: { centre: { select: { id: true, name: true, branchCode: true } } },
        orderBy: [{ roleType: 'asc' }, { name: 'asc' }],
        skip: pg.offset,
        take: pg.limit,
      }),
    ]);
    return res.json(buildPaginatedResponse(users, total, pg));
  }
  const users = await prisma.user.findMany({
    where,
    relationLoadStrategy: 'join',
    include: { centre: { select: { id: true, name: true, branchCode: true } } },
    orderBy: [{ roleType: 'asc' }, { name: 'asc' }],
    ...(pg.hasLimit ? { skip: pg.offset, take: pg.limit } : {}),
  });
  res.json(formatApi(users));
}));

userRouter.post('/', asyncHandler(async (req, res) => {
  const { name, loginName, password, roleType, centre, mobile, otherContact, email, backColor } = req.body;
  if (!name || !loginName || !password) return res.status(400).json({ message: 'Name, loginName and password are required' });

  const data = {
    name,
    loginName: loginName.trim().toLowerCase(),
    password: await bcrypt.hash(password, 10),
    roleType: roleType || 'Counselor',
    mobile: mobile || '',
    otherContact: otherContact || '',
    email: (email || '').trim().toLowerCase(),
    backColor: backColor || '#177bbb',
    createdById: req.user?.id || null,
  };
  assignFk(data, { centre }, 'centre');

  const created = await prisma.user.create({
    data,
    include: { centre: { select: { id: true, name: true, branchCode: true } } },
  });
  invalidateCache('lookups', 'dashboard', 'auth:ctx');
  res.status(201).json(formatApi(created));
}));

userRouter.put('/:id', asyncHandler(async (req, res) => {
  const user = await prisma.user.findUnique({ where: { id: req.params.id } });
  if (!user) return res.status(404).json({ message: 'User not found' });

  const data = pickFields(req.body, ['name', 'roleType', 'mobile', 'otherContact', 'backColor', 'isActive']);
  if (req.body.loginName !== undefined) data.loginName = req.body.loginName.trim().toLowerCase();
  if (req.body.email !== undefined) data.email = String(req.body.email || '').trim().toLowerCase();
  assignFk(data, req.body, 'centre');
  if (req.body.password) data.password = await bcrypt.hash(req.body.password, 10);
  data.modifiedById = req.user?.id || null;

  const updated = await prisma.user.update({
    where: { id: user.id },
    data,
    include: { centre: { select: { id: true, name: true, branchCode: true } } },
  });
  invalidateCache('lookups', 'dashboard', 'auth:ctx');
  res.json(formatApi(updated));
}));

userRouter.patch('/:id/status', asyncHandler(async (req, res) => {
  const user = await prisma.user.findUnique({ where: { id: req.params.id } });
  if (!user) return res.status(404).json({ message: 'User not found' });
  const updated = await prisma.user.update({
    where: { id: user.id },
    data: { isActive: typeof req.body.isActive === 'boolean' ? req.body.isActive : !user.isActive },
  });
  invalidateCache('lookups', 'dashboard', 'auth:ctx');
  res.json(formatApi(updated));
}));

export const menuRouter = createCrudRouter(prisma.menuItem, {
  searchFields: ['key', 'menuName', 'menuPath', 'section'],
  orderBy: { seqNo: 'asc' },
  cachePrefix: 'menus',
  invalidateKeys: ['roleMenus'],
  mapInput: (body) => {
    const data = pickFields(body, ['key', 'menuName', 'menuPath', 'section', 'parentMenu', 'isActive']);
    if (body.seqNo !== undefined) data.seqNo = Math.round(toNum(body.seqNo, 1));
    return data;
  },
});

export const roleMenuRouter = express.Router();

roleMenuRouter.get('/', asyncHandler(async (_req, res) => {
  const payload = await getOrSetCache('roleMenus:matrix', 60_000, async () => {
    const [roles, menus] = await Promise.all([
      prisma.rolePermission.findMany({ orderBy: { roleType: 'asc' } }),
      prisma.menuItem.findMany({ where: { isActive: true }, orderBy: { seqNo: 'asc' } }),
    ]);
    return { roles: formatApi(roles), menus: formatApi(menus) };
  });
  res.json(payload);
}));

roleMenuRouter.put('/:roleType', asyncHandler(async (req, res) => {
  const { allowedKeys } = req.body;
  if (!Array.isArray(allowedKeys)) return res.status(400).json({ message: 'allowedKeys array is required' });

  const perm = await prisma.rolePermission.upsert({
    where: { roleType: req.params.roleType },
    create: { roleType: req.params.roleType, allowedKeys },
    update: { allowedKeys },
  });
  invalidateCache('rolePerm', 'roleMenus');
  res.json(formatApi(perm));
}));

export const finYearRouter = express.Router();
finYearRouter.patch('/:id/set-current', asyncHandler(async (req, res) => {
  const existing = await prisma.financialYear.findUnique({ where: { id: req.params.id } });
  if (!existing) return res.status(404).json({ message: 'Financial Year not found' });

  const [, fy] = await prisma.$transaction([
    prisma.financialYear.updateMany({ data: { isCurrent: false } }),
    prisma.financialYear.update({
      where: { id: req.params.id },
      data: { isCurrent: true, isActive: true },
    }),
  ]);
  invalidateCache('finYears', 'lookups', 'activeFinYear');
  res.json(formatApi(fy));
}));

finYearRouter.use('/', createCrudRouter(prisma.financialYear, {
  searchFields: ['finYear'],
  orderBy: { finYear: 'asc' },
  cachePrefix: 'finYears',
  invalidateKeys: ['activeFinYear'],
  mapInput: (body) => pickFields(body, ['finYear', 'isCurrent', 'isActive']),
}));

export const messageTemplateRouter = createCrudRouter(prisma.messageTemplate, {
  searchFields: ['code', 'title', 'channel', 'body'],
  orderBy: { code: 'asc' },
  cachePrefix: 'messageTemplates',
  mapInput: (body) => pickFields(body, ['code', 'title', 'channel', 'subject', 'body', 'isActive']),
});
