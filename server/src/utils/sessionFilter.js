export const getComputedFinancialYear = () => {
  const now = new Date();
  const y = now.getMonth() >= 3 ? now.getFullYear() : now.getFullYear() - 1;
  return `${y}-${y + 1}`;
};

export const getAprMarFyFromDate = (val) => {
  const d = val ? new Date(val) : new Date();
  if (Number.isNaN(d.getTime())) return getComputedFinancialYear();
  const y = d.getUTCMonth() >= 3 ? d.getUTCFullYear() : d.getUTCFullYear() - 1;
  return `${y}-${y + 1}`;
};

export const parseSessionWindow = (raw) => {
  const cleaned = String(raw || '').trim();
  if (cleaned.toUpperCase() === 'ALL') {
    return { isAll: true, key: 'ALL', session: 'ALL', startYear: null, endYear: null, start: null, end: null };
  }
  const m = cleaned.match(/^(\d{4})-(\d{4})$/);
  const effective = m ? cleaned : getComputedFinancialYear();
  const [startYear, endYear] = effective.split('-').map(Number);
  return {
    isAll: false,
    key: effective,
    session: effective,
    startYear,
    endYear,
    start: new Date(Date.UTC(startYear, 3, 1, 0, 0, 0, 0)),
    end: new Date(Date.UTC(endYear, 2, 31, 23, 59, 59, 999)),
  };
};

export const resolveSessionForRequest = (req) => {
  if (req.user?.roleType === 'Student' || req.user?.isCandidate) {
    return { isAll: true, key: 'PORTAL', session: 'PORTAL', startYear: null, endYear: null, start: null, end: null };
  }
  const raw = req.query?.session || req.headers['x-session'] || '';
  return parseSessionWindow(raw);
};

export const getSessionContext = (req) => req.sessionCtx || resolveSessionForRequest(req);

export const sessionDateFilter = (ctx, field) =>
  ctx?.start && ctx?.end ? { [field]: { gte: ctx.start, lte: ctx.end } } : {};

export const sessionOverlapFilter = (ctx, startField = 'startDate', endField = 'endDate') =>
  ctx?.start && ctx?.end ? { [startField]: { lte: ctx.end }, [endField]: { gte: ctx.start } } : {};

