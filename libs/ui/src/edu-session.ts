/** Error code of an Eduvidual call: desktop sends strings, the browser gateway an error with `kind`. */
export function eduErrorCode(error: unknown): string {
  if (typeof error === "string") return error;
  const kind = (error as { kind?: unknown } | null)?.kind;
  switch (kind) {
    case "auth":
      return "edu_auth";
    case "network":
      return "edu_network";
    case "permission":
      return "edu_denied";
    default:
      return "edu_failure";
  }
}

/** The token was rejected or is gone: the saved overview stays, a new sign-in is needed. */
export const eduSessionLost = (error: unknown): boolean => eduErrorCode(error) === "edu_auth";

export interface StorageEstimate {
  usage?: number;
  quota?: number;
}

/** Browsers may evict storage far below our own cap; stay within half of the granted quota. */
export function effectiveLimit(limit: number, estimate?: StorageEstimate): number {
  const quota = estimate?.quota;
  if (!Number.isFinite(quota) || !quota || quota <= 0) return limit;
  return Math.min(limit, Math.floor(quota / 2));
}

export interface BrowserStorage {
  estimate?: () => Promise<StorageEstimate>;
  persist?: () => Promise<boolean>;
  persisted?: () => Promise<boolean>;
}

/** Estimate and persistence state; every field is missing when the browser does not tell. */
export async function browserStorageInfo(
  manager?: BrowserStorage,
): Promise<{ usage?: number; quota?: number; persisted?: boolean }> {
  const [estimate, persisted] = await Promise.all([
    manager?.estimate?.().catch(() => undefined),
    manager?.persisted?.().catch(() => undefined),
  ]);
  return { usage: estimate?.usage, quota: estimate?.quota, persisted };
}

/** Asks the browser to keep saved files; harmless when refused or unsupported. */
export async function requestPersistence(manager?: BrowserStorage): Promise<boolean> {
  try {
    if (!manager?.persist) return false;
    if (await manager.persisted?.()) return true;
    return await manager.persist();
  } catch {
    return false;
  }
}
