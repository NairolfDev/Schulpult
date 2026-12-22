/** Gemeinsame Cache-Regeln; `spec/fixtures/cache_policy.json` ist die Quelle, der Test vergleicht beide. */
export type PolicyName = "timetable" | "school" | "eduvidual" | "master" | "foreign";
export type LoadState = "firstLoad" | "failed" | "forbidden" | "content" | "contentStale";
export type Failure = "network" | "auth" | "forbidden";

export const MAX_PARALLEL = 4;
export const WEEKS_BEFORE = 1;
export const WEEKS_AFTER = 4;
export const KEEP_WEEKS = 12;

/** `prefetchMinutes` null: wird nie vorausgeladen. */
export const POLICIES: Record<PolicyName, { freshMinutes: number; prefetchMinutes: number | null }> = {
  timetable: { freshMinutes: 5, prefetchMinutes: 360 },
  school: { freshMinutes: 5, prefetchMinutes: 5 },
  eduvidual: { freshMinutes: 15, prefetchMinutes: 360 },
  master: { freshMinutes: 10080, prefetchMinutes: 10080 },
  foreign: { freshMinutes: 15, prefetchMinutes: null },
};

/** Ein Eintrag aus der Zukunft (verstellte Uhr) ist nie frisch. */
export function isFresh(policy: PolicyName, ageSeconds: number, prefetch = false): boolean {
  const { freshMinutes, prefetchMinutes } = POLICIES[policy];
  return ageSeconds >= 0 && ageSeconds < (prefetch ? (prefetchMinutes ?? 0) : freshMinutes) * 60;
}

export function loadState(entry: { saved: unknown; loading: boolean; failure: string | null }): LoadState {
  if (entry.failure === "forbidden") return "forbidden";
  if (entry.saved) return entry.failure ? "contentStale" : "content";
  return entry.failure ? "failed" : "firstLoad";
}

export type FilePrefetch = "wifi" | "always" | "off";
export const FILE_PREFETCH_DEFAULT: FilePrefetch = "off";
export const FILE_LIMIT_MB = 500;
export const FILE_LIMIT_MB_WEB = 200;

export function filePrefetchAllowed(setting: FilePrefetch, metered: boolean): boolean {
  return setting === "always" || (setting === "wifi" && !metered);
}

/** Kennung eines Fehlers: der Desktop wirft Texte, der Browser Objekte. */
export const codeOf = (error: unknown): string =>
  typeof error === "string" ? error : String((error as { kind?: unknown } | null)?.kind ?? (error as Error | null)?.message ?? "");

/** Fehler der Gateways: der Browser wirft ein Objekt mit `kind`, der Desktop einen Kurztext. */
export function failureOf(error: unknown): Failure {
  const code = codeOf(error);
  if (code === "permission" || code === "edu_denied") return "forbidden";
  return code === "auth" || code === "edu_auth" ? "auth" : "network";
}
