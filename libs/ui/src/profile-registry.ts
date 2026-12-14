/** A school profile this browser or computer has seen. Never holds a password. */
export interface KnownProfile {
  id: string;
  server: string;
  school: string;
  username: string;
}

export const PROFILES_KEY = "schulpult.profiles.v1";
const MAX_PROFILES = 20;
const profileId = /^p_[0-9a-f]{20}$/;
const text = (value: unknown) => (typeof value === "string" ? value.trim().slice(0, 200) : "");

type Store = Pick<Storage, "getItem" | "setItem" | "removeItem" | "key" | "length">;

/** List of known profiles plus removal of everything stored for one of them. */
export class ProfileRegistry {
  private readonly storage?: Store;
  constructor(storage?: Store) {
    this.storage = storage;
  }

  list(): KnownProfile[] {
    try {
      const data: unknown = JSON.parse(this.storage?.getItem(PROFILES_KEY) ?? "[]");
      return (Array.isArray(data) ? data : []).flatMap((item) => {
        const profile = { id: text(item?.id), server: text(item?.server), school: text(item?.school), username: text(item?.username) };
        return profileId.test(profile.id) && profile.username ? [profile] : [];
      });
    } catch {
      return [];
    }
  }

  /** Adds the profile or updates its details; the newest one comes first. */
  remember(profile: KnownProfile): void {
    const clean = { id: text(profile.id), server: text(profile.server), school: text(profile.school), username: text(profile.username) };
    if (!profileId.test(clean.id) || !clean.username) return;
    this.save([clean, ...this.list().filter((known) => known.id !== clean.id)].slice(0, MAX_PROFILES));
  }

  /**
   * Forgets the profile and deletes its local data: every `schulpult.*` key that
   * ends in `.<id>` (personal data, sync state, Eduvidual cache and drafts).
   * Returns how many data keys were removed.
   */
  remove(id: string): number {
    if (!profileId.test(id)) return 0;
    this.save(this.list().filter((known) => known.id !== id));
    const keys: string[] = [];
    for (let i = 0; this.storage && i < this.storage.length; i++) {
      const key = this.storage.key(i);
      if (key?.startsWith("schulpult.") && key.endsWith(`.${id}`)) keys.push(key);
    }
    for (const key of keys) this.storage?.removeItem(key);
    return keys.length;
  }

  private save(list: KnownProfile[]): void {
    try {
      this.storage?.setItem(PROFILES_KEY, JSON.stringify(list));
    } catch {
      // Quota or disabled storage: the list is only a convenience.
    }
  }
}
