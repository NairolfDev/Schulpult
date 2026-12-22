import type { EduEvent, EduPostFile } from "./edu-extras";
import type { CourseSection, EduMaterial, SchoolItem } from "./gateway";

export interface EduGroupRow {
  id: number;
  title: string;
  detail: string;
  lines?: string[];
  canStart?: boolean;
}

export interface EduDetailRow {
  id: number;
  title: string;
  detail: string;
  lines?: string[];
  files?: EduPostFile[];
  pinned: boolean;
  canReply: boolean;
}

export interface EduNotification {
  id: number;
  title: string;
  text: string;
  read: boolean;
  date?: number;
}

type Resources = {
  courses: SchoolItem[];
  notifications: { rows: EduNotification[]; unread: number };
  calendar: EduEvent[];
  contents: CourseSection[];
  files: EduMaterial[];
  group: EduGroupRow[];
  detail: EduDetailRow[];
};

type Resource = keyof Resources;
interface Snapshot<T> {
  savedAt: number;
  value: T;
}

interface StoredProfile {
  account: string;
  snapshots: Record<string, Snapshot<unknown>>;
}

const MAX_LENGTH = 500_000;
const MAX_ENTRIES = 50;
const MAX_TEXT_LENGTH = 16_000;

// Callers pass plain text from the rendered view. Remove visible credential URLs
// and their fragments as well as credentials rendered as standalone parameters.
export function cacheEduText(value: string): string {
  return value
    .replace(/(?:[a-z][a-z\d+.-]*:)?\/\/[^\s<>"']+/gi, "[link]")
    .replace(
      /(?<!\S)[^\s<>"']*(?:wstoken|token|password|passwd|authorization|api[_-]?key|sessionid)\s*[:=]\s*(?:(?:bearer|basic)\s+)?[^\s<>"']+/gi,
      "[redacted]",
    )
    .slice(0, MAX_TEXT_LENGTH);
}

export class EduvidualCache {
  private readonly key: string;
  private readonly storage?: Storage;

  constructor(profile: string, storage?: Storage) {
    this.storage = storage;
    this.key = `schulpult.eduvidual.v1.${profile}`;
  }

  private read(): StoredProfile | undefined {
    try {
      const raw = this.storage?.getItem(this.key);
      if (!raw || raw.length > MAX_LENGTH) return;
      const data = JSON.parse(raw) as StoredProfile;
      if (
        typeof data?.account === "string" &&
        Array.isArray(data.snapshots?.["courses"]?.value)
      ) return data;
    } catch {
      return;
    }
  }

  /** Newest stored profile that has a course snapshot, for a start without WebUntis. */
  static latest(storage?: Storage): { profile: string; account: string; savedAt: number } | undefined {
    let best: { profile: string; account: string; savedAt: number } | undefined;
    try {
      const prefix = "schulpult.eduvidual.v1.";
      for (let i = 0; storage && i < storage.length; i++) {
        const key = storage.key(i);
        if (!key?.startsWith(prefix) || key.length === prefix.length) continue;
        const profile = key.slice(prefix.length);
        const data = new EduvidualCache(profile, storage).read();
        const savedAt = Number(data?.snapshots["courses"]?.savedAt);
        if (data && Number.isFinite(savedAt) && (!best || savedAt > best.savedAt))
          best = { profile, account: data.account, savedAt };
      }
    } catch {
      return;
    }
    return best;
  }

  /** Removes the saved overviews of every profile in this browser. */
  static clearAll(storage?: Storage): void {
    const prefix = "schulpult.eduvidual.v1.";
    try {
      const keys: string[] = [];
      for (let i = 0; storage && i < storage.length; i++) {
        const key = storage.key(i);
        if (key?.startsWith(prefix)) keys.push(key);
      }
      keys.forEach((key) => storage?.removeItem(key));
    } catch {
      /* Disabled storage has nothing to clear. */
    }
  }

  /** Characters held by the saved overviews of every profile (about one byte each). */
  static size(storage?: Storage): number {
    const prefix = "schulpult.eduvidual.v1.";
    let n = 0;
    try {
      for (let i = 0; storage && i < storage.length; i++) {
        const key = storage.key(i);
        if (key?.startsWith(prefix)) n += (storage.getItem(key) ?? "").length;
      }
    } catch {
      /* Counts what was read. */
    }
    return n;
  }

  /** Everything stored, for the move into the shared cache. */
  all(): StoredProfile | undefined {
    return this.read();
  }

  get account(): string | undefined {
    return this.read()?.account;
  }

  load<K extends Resource>(account: string, kind: K, id?: string): Snapshot<Resources[K]> | undefined {
    const data = this.read();
    if (data?.account !== account) return;
    return data.snapshots[id ? `${kind}:${id}` : kind] as Snapshot<Resources[K]> | undefined;
  }

  save<K extends Resource>(account: string, kind: K, value: Resources[K], id?: string): void {
    const data = this.read();
    if (data?.account !== account && kind !== "courses") return;
    const snapshots = data?.account === account ? data.snapshots : {};
    const resource = id ? `${kind}:${id}` : kind;
    snapshots[resource] = { savedAt: Date.now(), value };
    const recent = Object.keys(snapshots)
      .filter((key) => key !== "courses" && key !== resource)
      .sort((a, b) => snapshots[b].savedAt - snapshots[a].savedAt);
    for (const key of recent.splice(MAX_ENTRIES - Number(kind !== "courses")))
      delete snapshots[key];
    try {
      if (data && data.account !== account) this.clear();
      let raw = JSON.stringify({ account, snapshots });
      while (raw.length > MAX_LENGTH && recent.length) {
        delete snapshots[recent.pop()!];
        raw = JSON.stringify({ account, snapshots });
      }
      if (raw.length <= MAX_LENGTH) this.storage?.setItem(this.key, raw);
    } catch {
      // Storage quotas and disabled local storage cannot interrupt online reads.
    }
  }

  clear(): void {
    this.storage?.removeItem(this.key);
  }
}
