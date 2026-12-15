export interface SyncEntry {
  t: number;
  v: string | null;
}

export type ProfileValues = ReadonlyMap<string, string>;
export type ProfileStorage = Pick<Storage, "getItem" | "setItem">;

export function isProfileField(key: string): boolean {
  if (key === "gk:gradeKey" || key === "gk:defaultWeights") return true;
  return /^(g|gw|gg|gt|t|n):.+$/u.test(key) || /^(gd|h):\d+$/u.test(key);
}

export async function schoolProfileId(
  server: string,
  school: string,
  user: string,
): Promise<string> {
  const normalize = (text: string) => text.trim().toLowerCase();
  const host = normalize(server)
    .replace(/^https?:\/\//u, "")
    .split("/", 1)[0];
  const input = new TextEncoder().encode(
    `${host}|${normalize(school)}|${normalize(user)}`,
  );
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-1", input));
  return `p_${[...digest.subarray(0, 10)].map((byte) => byte.toString(16).padStart(2, "0")).join("")}`;
}

function importedGrade(key: string, value: string): boolean {
  if (!key.startsWith("g:")) return false;
  try {
    const data: unknown = JSON.parse(value);
    return (
      !!data &&
      typeof data === "object" &&
      "source" in data &&
      typeof data.source === "string" &&
      data.source !== "manual"
    );
  } catch {
    return false;
  }
}

export class ProfileSyncState {
  private observed?: Map<string, string>;
  private shadow = new Map<string, SyncEntry>();
  private pending = new Map<string, SyncEntry>();
  private readonly storage?: ProfileStorage;
  private readonly key?: string;

  constructor(storage?: ProfileStorage, key?: string) {
    this.storage = storage;
    this.key = key;
    if (!storage || !key) return;
    try {
      const state = JSON.parse(storage.getItem(key) ?? "null");
      if (!state) return;
      const observed = new Map<string, string>(state.observed);
      const shadow = new Map<string, SyncEntry>(state.shadow);
      const pending = new Map<string, SyncEntry>(state.pending);
      this.observed = observed;
      this.shadow = shadow;
      this.pending = pending;
    } catch {
      /* Without a usable shadow, remote values win first-sync ties. */
    }
  }

  private persist(): void {
    if (!this.storage || !this.key) return;
    try {
      this.storage.setItem(
        this.key,
        JSON.stringify({
          observed: [...(this.observed ?? [])],
          shadow: [...this.shadow],
          pending: [...this.pending],
        }),
      );
    } catch {
      /* The current session still has its conflict state. */
    }
  }

  prepare(
    local: ProfileValues,
    now: number,
    editedAt?: ReadonlyMap<string, number>,
  ): Map<string, SyncEntry> {
    for (const [key, value] of local) {
      if (!isProfileField(key) || value === this.observed?.get(key)) continue;
      if (this.observed && editedAt && !editedAt.has(key)) continue;
      const old =
        !this.observed || (!this.shadow.has(key) && importedGrade(key, value));
      this.pending.set(key, {
        t: old ? 0 : (editedAt?.get(key) ?? now),
        v: value,
      });
    }
    for (const key of this.observed?.keys() ?? []) {
      if (
        isProfileField(key) &&
        !local.has(key) &&
        (!editedAt || editedAt.has(key))
      ) {
        this.pending.set(key, { t: editedAt?.get(key) ?? now, v: null });
      }
    }
    this.observed = new Map(local);
    this.persist();
    return new Map([...this.shadow, ...this.pending]);
  }

  finish(merged: ReadonlyMap<string, SyncEntry>): Map<string, string> {
    this.shadow = new Map(merged);
    this.pending.clear();
    const observed = new Map<string, string>();
    for (const [key, entry] of merged) {
      if (isProfileField(key) && entry.v !== null) observed.set(key, entry.v);
    }
    this.observed = observed;
    this.persist();
    return new Map(observed);
  }
}
