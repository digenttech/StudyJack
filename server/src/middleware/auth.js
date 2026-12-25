import jwt from 'jsonwebtoken';
import { env } from '../config/env.js';
import { prisma } from '../config/db.js';
import { getOrSetCache } from '../utils/cache.js';
import { resolveSessionForRequest } from '../utils/sessionFilter.js';
import { getStudentAllowedKeys } from '../utils/studentPortalAuth.js';

const WRITE_METHODS = new Set(['POST', 'PUT', 'PATCH', 'DELETE']);
const FACULTY_ALLOWED_WRITE_PREFIXES = [
  '/auth/change-password',
  '/auth/profile',
  '/courses',
  '/modules',
  '/syllabus',
  '/topics',
  '/exams',
  '/questions',
  '/exam-details',
];

export const protect = async (req, res, next) => {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) return res.status(401).json({ message: 'Authentication required' });

  try {
    const decoded = jwt.verify(token, env.jwtSecret);
    if (!decoded?.id) {
      return res.status(401).json({ message: 'Session expired. Please sign in again.' });
    }

    if (decoded.isCandidate) {
      req.user = decoded;
      req.sessionCtx = resolveSessionForRequest(req);
      return next();
    }

    const liveUser = await getOrSetCache(`auth:ctx:${decoded.id}`, 15_000, async () =>
      prisma.user.findUnique({
        where: { id: decoded.id },
        select: { id: true, name: true, loginName: true, roleType: true, centreId: true, isActive: true },
      })
    );

    if (!liveUser || !liveUser.isActive) {
      return res.status(401).json({ message: 'Session expired. Please sign in again.' });
    }

    req.user = {
      ...decoded,
      loginName: liveUser.loginName,
      name: liveUser.name,
      roleType: liveUser.roleType,
      centre: liveUser.centreId || null,
    };
    req.sessionCtx = resolveSessionForRequest(req);

    // Teachers (Faculty) cannot create/edit/delete anything except their own courses & account profile
    if (liveUser.roleType === 'Faculty' && WRITE_METHODS.has(req.method)) {
      const urlPath = (req.originalUrl || '').split('?')[0].replace(/^\/api\/v\d+/, '');
      const allowed = FACULTY_ALLOWED_WRITE_PREFIXES.some(
        (prefix) => urlPath === prefix || urlPath.startsWith(`${prefix}/`)
      );
      if (!allowed) {
        return res.status(403).json({
          message: 'Teachers can only view data and manage their own courses.',
        });
      }
    }

    return next();
  } catch {
    return res.status(401).json({ message: 'Invalid or expired token' });
  }
};

/**
 * Role-wise route access middleware.
 * Admin always passes. Other roles must have at least one of `requiredKeys` in RolePermission.allowedKeys.
 */
export const requirePermission = (...requiredKeys) => async (req, res, next) => {
  if (!req.user) return res.status(401).json({ message: 'Authentication required' });
  if (req.user.roleType === 'Admin') return next();
  if (requiredKeys.length === 0) return next();
  try {
    const allowed = await getStudentAllowedKeys(req.user.roleType);
    const hasAccess = requiredKeys.some((k) => allowed.includes(k));
    if (!hasAccess) {
      return res.status(403).json({
        message: 'Access denied. You do not have permission to access this route.',
      });
    }
    return next();
  } catch {
    return res.status(500).json({ message: 'Permission check failed' });
  }
};
