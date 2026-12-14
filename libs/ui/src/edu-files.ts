export const MAX_MATERIAL_BYTES = 25 * 1024 * 1024;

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
  constructor(kv: FileKv, profile: string, account: string) {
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
    await this.kv.put(this.key(courseId, m.moduleId, m.index, m.name), {
      name: m.name,
      mime: m.mime,
      bytes,
      savedAt: Date.now(),
    });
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
