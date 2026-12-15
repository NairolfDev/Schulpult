export const MAX_MATERIAL_BYTES = 25 * 1024 * 1024;

/** Total size of all offline files of this browser; the oldest are removed first. */
export const MAX_TOTAL_BYTES = 200 * 1024 * 1024;

export interface StoredMaterial {
  name: string;
  mime: string;
  bytes: Uint8Array;
  savedAt: number;
}

/** Minimal key-value backend; IndexedDB in the browser, a Map in tests. */
export interface FileKv {
  get(key: string): Promise<StoredMaterial | undefined>;
  put(key: string, value: StoredMaterial): Promise<void>;
  delete(key: string): Promise<void>;
  keys(): Promise<string[]>;
}

const sep = "\u0001";

/**
 * Offline copies of Eduvidual course files. Keys carry profile and account so
 * that a different account never sees another account's files.
 */
export class EduFileStore {
  private readonly kv: FileKv;
  private readonly profile: string;
  private readonly account: string;
  private readonly limit: number;
  constructor(kv: FileKv, profile: string, account: string, limit = MAX_TOTAL_BYTES) {
    this.limit = limit;
    this.kv = kv;
    this.profile = profile;
    this.account = account;
  }

  private prefix(courseId?: number) {
    return `${this.profile}${sep}${this.account}${sep}${courseId === undefined ? "" : `${courseId}${sep}`}`;
  }
  private key(courseId: number, moduleId: number, index: number, name: string) {
    return `${this.prefix(courseId)}${moduleId}${sep}${index}${sep}${name}`;
  }

  async get(courseId: number, m: { moduleId: number; index: number; name: string }) {
    return this.kv.get(this.key(courseId, m.moduleId, m.index, m.name));
  }

  async put(
    courseId: number,
    m: { moduleId: number; index: number; name: string; mime: string },
    bytes: Uint8Array,
  ) {
    if (!bytes.length || bytes.length > MAX_MATERIAL_BYTES) throw new Error("size");
    const key = this.key(courseId, m.moduleId, m.index, m.name);
    await this.makeRoom(bytes.length, key);
    await this.kv.put(this.key(courseId, m.moduleId, m.index, m.name), {
      name: m.name,
      mime: m.mime,
      bytes,
      savedAt: Date.now(),
    });
  }

  /**
   * Every saved file of this browser (all profiles), sorted oldest first.
   * ponytail: reads the values to get their size; keep a size index if there are many files.
   */
  private async entries() {
    const rows: { key: string; size: number; savedAt: number }[] = [];
    for (const key of await this.kv.keys()) {
      const v = await this.kv.get(key);
      if (v) rows.push({ key, size: v.bytes.length, savedAt: v.savedAt });
    }
    return rows.sort((a, b) => a.savedAt - b.savedAt);
  }

  /** Number and bytes of all offline files in this browser. */
  async usage(): Promise<{ files: number; bytes: number }> {
    const rows = await this.entries();
    return { files: rows.length, bytes: rows.reduce((n, r) => n + r.size, 0) };
  }

  /** Removes the oldest files until `need` more bytes fit under the total limit; `keep` is being replaced. */
  private async makeRoom(need: number, keep: string) {
    const rows = (await this.entries()).filter((r) => r.key !== keep);
    let used = rows.reduce((n, r) => n + r.size, 0);
    for (const r of rows) {
      if (used + need <= this.limit) break;
      await this.kv.delete(r.key);
      used -= r.size;
    }
  }

  /** Removes every offline file of every profile. */
  async clearAll() {
    for (const k of await this.kv.keys()) await this.kv.delete(k);
  }

  async remove(courseId: number, m: { moduleId: number; index: number; name: string }) {
    await this.kv.delete(this.key(courseId, m.moduleId, m.index, m.name));
  }

  /** Keys `module:index` of the saved files of one course. */
  async saved(courseId: number): Promise<Set<string>> {
    const prefix = this.prefix(courseId);
    return new Set(
      (await this.kv.keys())
        .filter((k) => k.startsWith(prefix))
        .map((k) => k.slice(prefix.length).split(sep).slice(0, 2).join(":")),
    );
  }

  /** Removes the files of this profile, for every account. */
  async clearProfile() {
    const prefix = `${this.profile}${sep}`;
    for (const k of await this.kv.keys()) if (k.startsWith(prefix)) await this.kv.delete(k);
  }
}

export function indexedDbKv(factory: IDBFactory | undefined): FileKv | undefined {
  if (!factory) return;
  const open = () =>
    new Promise<IDBDatabase>((resolve, reject) => {
      const request = factory.open("schulpult-edu-files", 1);
      request.onupgradeneeded = () => request.result.createObjectStore("files");
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
  const run = async <T>(mode: IDBTransactionMode, f: (s: IDBObjectStore) => IDBRequest<T>) => {
    const db = await open();
    try {
      return await new Promise<T>((resolve, reject) => {
        const request = f(db.transaction("files", mode).objectStore("files"));
        request.onsuccess = () => resolve(request.result);
        request.onerror = () => reject(request.error);
      });
    } finally {
      db.close();
    }
  };
  return {
    get: (k) => run("readonly", (s) => s.get(k)),
    put: async (k, v) => void (await run("readwrite", (s) => s.put(v, k))),
    delete: async (k) => void (await run("readwrite", (s) => s.delete(k))),
    keys: async () => (await run("readonly", (s) => s.getAllKeys())).map(String),
  };
}
