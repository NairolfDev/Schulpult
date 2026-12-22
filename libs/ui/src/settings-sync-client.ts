import { isProfileField, ProfileSyncState } from "./profile-sync.ts";
import { LOOK_KEYS, type Look } from "./looks.ts";
import type {
  ProfileStorage,
  ProfileValues,
  SyncEntry,
} from "./profile-sync.ts";

export interface SyncSettings {
  themeMode: "system" | "light" | "dark";
  languageCode: "system" | "de" | "en";
  /** Fehlt, solange niemand gewählt hat; dann gilt der Linienplan und nichts wird hochgeladen. */
  look?: Look;
  /** Hat keine Wirkung mehr, bleibt aber für ältere Geräte im Abgleich. */
  accentColor?: "blue" | "teal" | "green" | "orange" | "pink" | "system";
  compactDensity?: boolean;
  reduceMotion?: boolean;
  amoledDark?: boolean;
  dimPastLessons?: boolean;
  defaultTimetableView?: "week" | "day";
  /** Open absence units before the warning level; Flutter range 1..500. */
  absenceThresholdHours?: number;
  /** Days to hand in an excuse by default; Flutter range 1..60. */
  excuseDeadlineDays?: number;
  subjectColorSource?: "units" | "webuntis";
  mergeDoubleLessons?: boolean;
  timeAxisMode?: "time" | "periods";
  showLegend?: boolean;
  preferLongTeacherNames?: boolean;
  startTab?: StartTab;
  gradePromptsEnabled?: boolean;
  haptics?: boolean;
  accentHue?: number;
  notifyCancellations?: boolean;
  notifySubstitutions?: boolean;
  notifyRoomChanges?: boolean;
  notifyNewExams?: boolean;
  remindBriefing?: boolean;
  remindBriefingMinutes?: number;
  remindNextLesson?: boolean;
  remindNextLessonLead?: number;
  remindExams?: boolean;
  remindExamDays?: number;
  remindHomework?: boolean;
  remindTodos?: boolean;
  remindExcuse?: boolean;
  remindEveningMinutes?: number;
  liveLesson?: boolean;
  homeCardOrder?: string[];
  homeHiddenCards?: string[];
}

export const START_TABS = ["/home", "/timetable", "/grades", "/absences", "/tasks", "/messages", "/filter"] as const;
export type StartTab = (typeof START_TABS)[number];
/** Flutter's home cards in their default order. */
export const HOME_CARDS = ["now", "day", "news", "absences", "exams", "changes", "homework", "eduvidual", "holidays", "messages"] as const;
/** Known ids from `raw` in that order, then the missing ones (like Flutter). */
export function homeCardOrder(raw: unknown): string[] {
  const known = [...new Set(Array.isArray(raw) ? raw.map(String) : [])].filter((id) => (HOME_CARDS as readonly string[]).includes(id));
  return [...known, ...HOME_CARDS.filter((id) => !known.includes(id))];
}
export function homeHiddenCards(raw: unknown): string[] {
  return (Array.isArray(raw) ? raw.map(String) : []).filter((id) => (HOME_CARDS as readonly string[]).includes(id));
}

// Settings the web app only carries through the sync (or shows partly), by kind.
const choiceSettings: Record<string, readonly string[]> = {
  look: LOOK_KEYS,
  subjectColorSource: ["units", "webuntis"],
  timeAxisMode: ["time", "periods"],
  startTab: START_TABS,
};
const flagSettings = [
  "mergeDoubleLessons", "showLegend", "preferLongTeacherNames", "gradePromptsEnabled", "haptics",
  "notifyCancellations", "notifySubstitutions", "notifyRoomChanges", "notifyNewExams",
  "remindBriefing", "remindNextLesson", "remindExams", "remindHomework", "remindTodos", "remindExcuse", "liveLesson",
];
export const rangeSettings: Record<string, { min: number; max: number; fallback: number }> = {
  accentHue: { min: 0, max: 359, fallback: 221 },
  remindBriefingMinutes: { min: 0, max: 1439, fallback: 405 },
  remindNextLessonLead: { min: 1, max: 30, fallback: 5 },
  remindExamDays: { min: 1, max: 7, fallback: 1 },
  remindEveningMinutes: { min: 0, max: 1439, fallback: 1080 },
};

export const ABSENCE_THRESHOLD = { min: 1, max: 500, fallback: 32 } as const;
export const EXCUSE_DEADLINE = { min: 1, max: 60, fallback: 7 } as const;
export function clampSetting(
  value: unknown,
  range: { min: number; max: number; fallback: number },
): number {
  const number = typeof value === "number" ? Math.trunc(value) : NaN;
  return Number.isFinite(number)
    ? Math.min(range.max, Math.max(range.min, number))
    : range.fallback;
}

type Key = keyof SyncSettings;
type Entry = SyncEntry;
const keys = [
  "themeMode", "languageCode", "accentColor", "compactDensity", "reduceMotion", "amoledDark", "dimPastLessons", "defaultTimetableView", "absenceThresholdHours", "excuseDeadlineDays",
  ...Object.keys(choiceSettings), ...flagSettings, ...Object.keys(rangeSettings), "homeCardOrder", "homeHiddenCards",
] as Key[];

function record(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {};
}

/** In-memory Firebase session and Flutter-compatible settings shadow. */
export class SettingsSyncClient {
  private token = "";
  private refreshToken = "";
  private uid = "";
  private expiresAt = 0;
  private shadow: Partial<Record<Key, Entry>> | null = null;
  private generation = 0;
  private session = new AbortController();
  private pending: Partial<Record<Key, Entry>> = {};
  private observed: SyncSettings | null = null;
  private readonly profiles = new Map<string, ProfileSyncState>();
  private readonly busyProfiles = new Set<string>();

  private readonly config: { projectId: string; apiKey: string };
  private readonly request: typeof fetch;
  private readonly clock: () => number;
  private readonly profileStorage?: ProfileStorage;

  constructor(
    config: { projectId: string; apiKey: string },
    request: typeof fetch = globalThis.fetch.bind(globalThis),
    clock: () => number = Date.now,
    profileStorage?: ProfileStorage,
  ) {
    this.config = config;
    this.request = request;
    this.clock = clock;
    this.profileStorage = profileStorage;
  }

  disconnect(): void {
    this.generation++;
    this.session.abort();
    this.session = new AbortController();
    this.pending = {};
    this.observed = null;
    this.token = this.refreshToken = this.uid = "";
    this.expiresAt = 0;
    this.shadow = null;
    this.profiles.clear();
    this.busyProfiles.clear();
  }

  async connect(
    email: string,
    password: string,
    local: SyncSettings,
  ): Promise<SyncSettings> {
    this.disconnect();
    const generation = this.generation;
    const data = await this.json(
      `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${encodeURIComponent(this.config.apiKey)}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          email: email.trim(),
          password,
          returnSecureToken: true,
        }),
      },
    );
    this.checkGeneration(generation);
    if (
      typeof data.localId !== "string" ||
      typeof data.idToken !== "string" ||
      typeof data.refreshToken !== "string"
    )
      throw new Error("Invalid authentication response");
    this.uid = data.localId;
    this.token = data.idToken;
    this.refreshToken = data.refreshToken;
    this.expiresAt =
      this.clock() + (Number(data.expiresIn) || 3600) * 1000 - 300000;
    return this.sync(local);
  }

  async sync(local: SyncSettings): Promise<SyncSettings> {
    if (!this.uid) throw new Error("Not connected");
    const generation = this.generation;
    for (const key of keys) {
      if (local[key] === undefined) continue;
      const v = JSON.stringify(local[key]);
      if (!this.observed) this.pending[key] = { t: 0, v };
      else if (v !== JSON.stringify(this.observed[key]))
        this.pending[key] = { t: this.clock(), v };
    }
    this.observed = { ...local };
    const mine = new Map(Object.entries({ ...this.shadow, ...this.pending }));
    const entries = await this.mergeDocument(
      "settings",
      mine,
      (key) => keys.includes(key as Key),
      generation,
    );
    const merged = Object.fromEntries(entries) as Partial<Record<Key, Entry>>;
    const result = { ...local };
    for (const key of keys) {
      try {
        const value = JSON.parse(merged[key]?.v ?? "null");
        if (key === "themeMode" && ["system", "light", "dark"].includes(value))
          result.themeMode = value;
        if (key === "languageCode" && ["system", "de", "en"].includes(value))
          result.languageCode = value;
        if (key === "accentColor" && ["blue", "teal", "green", "orange", "pink", "system"].includes(value))
          result.accentColor = value;
        if (key === "compactDensity" && typeof value === "boolean") result.compactDensity = value;
        if (key === "reduceMotion" && typeof value === "boolean") result.reduceMotion = value;
        if (key === "amoledDark" && typeof value === "boolean") result.amoledDark = value;
        if (key === "dimPastLessons" && typeof value === "boolean") result.dimPastLessons = value;
        if (key === "defaultTimetableView" && ["week", "day"].includes(value)) result.defaultTimetableView = value;
        if (key === "absenceThresholdHours" && typeof value === "number") result.absenceThresholdHours = clampSetting(value, ABSENCE_THRESHOLD);
        if (key === "excuseDeadlineDays" && typeof value === "number") result.excuseDeadlineDays = clampSetting(value, EXCUSE_DEADLINE);
        const out = result as Record<string, unknown>;
        if (choiceSettings[key]?.includes(value)) out[key] = value;
        if (flagSettings.includes(key) && typeof value === "boolean") out[key] = value;
        if (rangeSettings[key] && typeof value === "number") out[key] = clampSetting(value, rangeSettings[key]);
        if (key === "homeCardOrder" && Array.isArray(value)) result.homeCardOrder = homeCardOrder(value);
        if (key === "homeHiddenCards" && Array.isArray(value)) result.homeHiddenCards = homeHiddenCards(value);
      } catch {
        /* Preserve the local fallback for an unknown wire value. */
      }
    }
    this.shadow = merged;
    this.pending = {};
    this.observed = { ...result };
    return result;
  }

  async syncProfile(
    id: string,
    local: ProfileValues,
    editedAt?: ReadonlyMap<string, number>,
  ): Promise<Map<string, string>> {
    if (!this.uid || !/^p_[0-9a-f]{20}$/u.test(id))
      throw new Error("Invalid sync profile");
    if (this.busyProfiles.has(id)) throw new Error("Profile sync in progress");
    const generation = this.generation;
    let profile = this.profiles.get(id);
    if (!profile) {
      profile = new ProfileSyncState(
        this.profileStorage,
        `schulpult.profile-sync.${this.uid}.${id}`,
      );
      this.profiles.set(id, profile);
    }
    this.busyProfiles.add(id);
    try {
      const mine = profile.prepare(local, this.clock(), editedAt);
      return profile.finish(
        await this.mergeDocument(id, mine, isProfileField, generation),
      );
    } finally {
      if (generation === this.generation) this.busyProfiles.delete(id);
    }
  }

  private async mergeDocument(
    id: string,
    mine: ReadonlyMap<string, Entry>,
    accepts: (key: string) => boolean,
    generation: number,
  ): Promise<Map<string, Entry>> {
    const base = `projects/${encodeURIComponent(this.config.projectId)}/databases/(default)/documents`;
    const name = `${base}/users/${encodeURIComponent(this.uid)}/schulpult/${id}`;
    for (let attempt = 0; attempt <= 3; attempt++) {
      const token = await this.getToken(generation);
      const response = await this.send(
        `https://firestore.googleapis.com/v1/${name}`,
        { headers: { Authorization: `Bearer ${token}` } },
      );
      this.checkGeneration(generation);
      const document =
        response.status === 404 ? {} : await this.decode(response);
      const remote = new Map<string, Entry>();
      for (const [key, raw] of Object.entries(record(document.fields))) {
        if (!accepts(key)) continue;
        const field = record(record(record(raw).mapValue).fields);
        const timestamp = record(field.t).integerValue;
        const value = record(field.v);
        if (
          typeof timestamp === "string" &&
          (typeof value.stringValue === "string" || value.nullValue === null)
        ) {
          const t = Number(timestamp);
          if (Number.isSafeInteger(t))
            remote.set(key, {
              t,
              v:
                typeof value.stringValue === "string"
                  ? value.stringValue
                  : null,
            });
        }
      }
      const merged = new Map(remote);
      const changed = new Map<string, unknown>();
      for (const [key, entry] of mine) {
        if (
          accepts(key) &&
          (!remote.has(key) || entry.t > remote.get(key)!.t)
        ) {
          merged.set(key, entry);
          changed.set(key, {
            mapValue: {
              fields: {
                t: { integerValue: String(entry.t) },
                v:
                  entry.v === null
                    ? { nullValue: null }
                    : { stringValue: entry.v },
              },
            },
          });
        }
      }
      if (changed.size) {
        try {
          await this.json(
            `https://firestore.googleapis.com/v1/${base}:commit`,
            {
              method: "POST",
              headers: {
                Authorization: `Bearer ${token}`,
                "Content-Type": "application/json",
              },
              body: JSON.stringify({
                writes: [
                  {
                    update: { name, fields: Object.fromEntries(changed) },
                    updateMask: {
                      fieldPaths: [...changed.keys()].map(
                        (key) =>
                          `\`${key.replaceAll("\\", "\\\\").replaceAll("`", "\\`")}\``,
                      ),
                    },
                    currentDocument:
                      typeof document.updateTime === "string"
                        ? { updateTime: document.updateTime }
                        : { exists: false },
                  },
                ],
              }),
            },
          );
        } catch (error) {
          this.checkGeneration(generation);
          if (
            attempt < 3 &&
            error instanceof SyncError &&
            ["FAILED_PRECONDITION", "ALREADY_EXISTS", "ABORTED"].includes(
              error.code,
            )
          )
            continue;
          throw error;
        }
      }
      this.checkGeneration(generation);
      return merged;
    }
    throw new Error("Sync conflict");
  }

  private checkGeneration(generation: number): void {
    if (generation !== this.generation) throw new Error("Sync disconnected");
  }

  private async getToken(generation: number): Promise<string> {
    if (this.token && this.clock() < this.expiresAt) return this.token;
    const data = await this.json(
      `https://securetoken.googleapis.com/v1/token?key=${encodeURIComponent(this.config.apiKey)}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({
          grant_type: "refresh_token",
          refresh_token: this.refreshToken,
        }).toString(),
      },
    );
    this.checkGeneration(generation);
    if (typeof data.id_token !== "string")
      throw new Error("Invalid refresh response");
    this.token = data.id_token;
    if (typeof data.refresh_token === "string")
      this.refreshToken = data.refresh_token;
    this.expiresAt =
      this.clock() + (Number(data.expires_in) || 3600) * 1000 - 300000;
    return this.token;
  }

  private async send(url: string, init: RequestInit): Promise<Response> {
    const session = this.session;
    const controller = new AbortController();
    const abort = () => controller.abort();
    session.signal.addEventListener("abort", abort, { once: true });
    if (session.signal.aborted) abort();
    const timer = setTimeout(abort, 20_000);
    try {
      return await this.request(url, {
        ...init,
        signal: controller.signal,
        redirect: "error",
        cache: "no-store",
        credentials: "omit",
        referrerPolicy: "no-referrer",
      });
    } finally {
      clearTimeout(timer);
      session.signal.removeEventListener("abort", abort);
    }
  }

  private async json(
    url: string,
    init: RequestInit,
  ): Promise<Record<string, unknown>> {
    return this.decode(await this.send(url, init));
  }

  private async decode(response: Response): Promise<Record<string, unknown>> {
    let data: Record<string, unknown>;
    try {
      data = record(await response.json());
    } catch {
      throw new Error("Invalid sync response");
    }
    if (!response.ok) {
      const error = record(data.error);
      const code =
        typeof error.status === "string"
          ? error.status
          : String(error.message || response.status).split(" ")[0];
      throw new SyncError(code);
    }
    return data;
  }
}

class SyncError extends Error {
  readonly code: string;
  constructor(code: string) {
    super("Sync request failed");
    this.code = code;
  }
}
