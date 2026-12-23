import jwt from 'jsonwebtoken';
import { env } from '../config/env.js';
import { prisma } from '../config/db.js';
import { getOrSetCache } from '../utils/cache.js';
import { resolveSessionForRequest } from '../utils/sessionFilter.js';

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
    return next();
  } catch {
    return res.status(401).json({ message: 'Invalid or expired token' });
  }
};
