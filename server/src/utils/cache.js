const store = new Map();
const inFlight = new Map();

/**
 * Coalesced in-memory TTL cache for authenticated server read paths.
 * Prevents duplicate concurrent DB queries and clears entries immediately on mutations.
 */
export const getOrSetCache = async (key, ttlMs, loader) => {
  const now = Date.now();
  const hit = store.get(key);
  if (hit && hit.expiresAt > now) {
    return hit.value;
  }

  const pending = inFlight.get(key);
  if (pending) {
    return pending;
  }

  const promise = Promise.resolve()
    .then(loader)
    .then((value) => {
      store.set(key, { value, expiresAt: Date.now() + ttlMs });
      return value;
    })
    .finally(() => {
      if (inFlight.get(key) === promise) {
        inFlight.delete(key);
      }
    });

  inFlight.set(key, promise);
  return promise;
};

export const invalidateCache = (...prefixes) => {
  if (!prefixes.length) {
    store.clear();
    inFlight.clear();
    return;
  }
  for (const key of store.keys()) {
    if (prefixes.some((p) => key === p || key.startsWith(`${p}:`))) {
      store.delete(key);
    }
  }
  for (const key of inFlight.keys()) {
    if (prefixes.some((p) => key === p || key.startsWith(`${p}:`))) {
      inFlight.delete(key);
    }
  }
};

