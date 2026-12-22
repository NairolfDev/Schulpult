import { MAX_PARALLEL, POLICIES, failureOf, isFresh, type Failure, type PolicyName } from "./cache-policy.ts";

/** Ein gespeicherter Datensatz; `at` ist der Zeitpunkt, zu dem er geladen wurde. */
export interface Saved<T = unknown> {
  at: number;
  value: T;
}
export interface Entry<T = unknown> {
  saved: Saved<T> | null;
  loading: boolean;
  failure: Failure | null;
}

/** Ablage je Bereich (Profil): IndexedDB im Browser, `SnapshotStore` am Desktop. */
export interface CacheStore {
  get(scope: string, key: string): Promise<Saved | null>;
  set(scope: string, key: string, value: Saved): Promise<void>;
  delete(scope: string, key: string): Promise<void>;
  clear(scope: string): Promise<void>;
  /** Belegter Platz aller Bereiche in Bytes, ungefähr. */
  size(): Promise<number>;
}

export interface RefreshOptions<T> {
  /** Auch laden, wenn der Eintrag noch frisch ist. */
  force?: boolean;
  /** Vorausladen: eigene Frist, wartet hinter allem Sichtbaren. */
  background?: boolean;
  /** Nach einem Schreibvorgang: nicht an eine Anfrage hängen, die davor begonnen hat. */
  afterWrite?: boolean;
  /** Teile, die der Server diesmal nicht geliefert hat, aus dem alten Stand übernehmen. */
  merge?: (fresh: T, saved: Saved<T>) => T;
  /** Höchstzahl der Einträge mit demselben Schlüsselanfang (`week:…`). */
  keep?: number;
}

interface Job {
  force: boolean;
  background: boolean;
  go?: () => void;
  done: Promise<Entry<unknown>>;
}

const valid = (entry: unknown): entry is Saved =>
  !!entry && Number.isFinite((entry as Saved).at) && (entry as Saved).value !== undefined && (entry as Saved).value !== null;

/** Gespeichertes zuerst, Frist, eine laufende Anfrage je Datensatz, höchstens `maxParallel` gleichzeitig. */
export class SchoolCache {
  private readonly store: CacheStore;
  readonly now: () => number;
  private readonly maxParallel: number;
  /** Was in diesem Lauf schon gelesen wurde, ohne auf die Ablage zu warten. */
  private readonly memory = new Map<string, Map<string, Saved>>();
  private readonly running = new Map<string, Job>();
  private readonly epochs = new Map<string, number>();
  private waiting: Job[] = [];
  private active = 0;
  private writes: Promise<unknown> = Promise.resolve();

  constructor(store: CacheStore, now: () => number = Date.now, maxParallel = MAX_PARALLEL) {
    this.store = store;
    this.now = now;
    this.maxParallel = maxParallel;
  }

  /** Sofort verfügbarer Stand; null heißt nur „noch nicht gelesen“. */
  inMemory<T>(scope: string, key: string): Saved<T> | null {
    return (this.memory.get(scope)?.get(key) as Saved<T> | undefined) ?? null;
  }

  async peek<T>(scope: string, key: string): Promise<Saved<T> | null> {
    const known = this.inMemory<T>(scope, key);
    if (known) return known;
    const epoch = this.epoch(scope);
    await this.writes;
    const saved = await this.store.get(scope, key).catch(() => null);
    if (epoch !== this.epoch(scope) || !valid(saved)) return this.inMemory<T>(scope, key);
    return this.inMemory<T>(scope, key) ?? this.remember<T>(scope, key, saved as Saved<T>);
  }

  refresh<T>(
    scope: string,
    key: string,
    policy: PolicyName,
    fetch: () => Promise<T>,
    options: RefreshOptions<T> | boolean = {},
  ): Promise<Entry<T>> {
    const { force = false, background = false, afterWrite = false, merge, keep } =
      typeof options === "boolean" ? { force: options } as RefreshOptions<T> : options;
    const id = `${scope}\n${key}`;
    const shared = this.running.get(id);
    if (shared && !afterWrite) {
      shared.force ||= force;
      if (!background) shared.background = false;
      this.pump();
      return shared.done as Promise<Entry<T>>;
    }
    const job = { force: force || afterWrite, background } as Job;
    const epoch = this.epoch(scope);
    const run = async (): Promise<Entry<T>> => {
      if (shared) await shared.done;
      const saved = await this.peek<T>(scope, key);
      const age = (this.now() - (saved?.at ?? 0)) / 1000;
      const skip = saved ? isFresh(policy, age, job.background) : false;
      if (!job.force && (skip || (job.background && POLICIES[policy].prefetchMinutes === null)))
        return { saved, loading: false, failure: null };
      await this.slot(job);
      try {
        if (epoch !== this.epoch(scope)) return { saved: null, loading: false, failure: null };
        const answer = await fetch();
        // Profil inzwischen gewechselt oder abgemeldet: verwerfen.
        if (epoch !== this.epoch(scope)) return { saved: null, loading: false, failure: null };
        const value = merge && saved ? merge(answer, saved) : answer;
        const at = this.now();
        this.write(scope, key, { at, value: withoutSecrets(value) }, keep);
        return { saved: { at, value }, loading: false, failure: null };
      } catch (error) {
        return { saved, loading: false, failure: failureOf(error) };
      } finally {
        this.active--;
        this.pump();
      }
    };
    job.done = run().finally(() => {
      if (this.running.get(id) === job) this.running.delete(id);
    });
    this.running.set(id, job);
    return job.done as Promise<Entry<T>>;
  }

  /** Ändert den gespeicherten Wert (z. B. „gelesen“), ohne seinen Stand zu verändern. */
  async update<T>(scope: string, key: string, change: (value: T) => T): Promise<void> {
    const epoch = this.epoch(scope);
    const saved = await this.peek<T>(scope, key);
    if (saved && epoch === this.epoch(scope))
      this.write(scope, key, { at: saved.at, value: withoutSecrets(change(saved.value)) });
  }

  /** Legt einen Wert ohne Anfrage ab, z. B. bei der Übernahme alter Daten. */
  put<T>(scope: string, key: string, value: T, at = this.now()): void {
    this.write(scope, key, { at, value: withoutSecrets(value) });
  }

  /** Laufende Anfragen dieses Bereichs zählen nicht mehr; Gespeichertes bleibt. */
  close(scope: string): void {
    this.epochs.set(scope, this.epoch(scope) + 1);
    for (const id of this.running.keys()) if (id.startsWith(`${scope}\n`)) this.running.delete(id);
  }

  clear(scope: string): Promise<void> {
    this.close(scope);
    this.memory.delete(scope);
    return this.queue(() => this.store.clear(scope));
  }

  size(): Promise<number> {
    return this.writes.then(() => this.store.size()).catch(() => 0);
  }

  private epoch(scope: string): number {
    return this.epochs.get(scope) ?? 0;
  }

  private remember<T>(scope: string, key: string, saved: Saved<T>): Saved<T> {
    if (!this.memory.has(scope)) this.memory.set(scope, new Map());
    this.memory.get(scope)!.set(key, saved);
    return saved;
  }

  private write(scope: string, key: string, saved: Saved, keep?: number): void {
    this.remember(scope, key, saved);
    void this.queue(() => this.store.set(scope, key, saved));
    if (keep) void this.prune(scope, key, keep);
  }

  /** Schreibvorgänge laufen nacheinander, damit Löschen nie von einem älteren Speichern überholt wird. */
  private queue(work: () => Promise<void>): Promise<void> {
    const next = this.writes.then(work).catch(() => undefined); // volle oder gesperrte Ablage: der Speicher dieses Laufs reicht
    this.writes = next;
    return next;
  }

  private async prune(scope: string, key: string, keep: number): Promise<void> {
    const index = `index:${key.split(":")[0]}`;
    const epoch = this.epoch(scope);
    const known = (await this.peek<string[]>(scope, index))?.value;
    if (epoch !== this.epoch(scope)) return;
    const current = this.inMemory<string[]>(scope, index)?.value ?? known;
    const keys = [key, ...(Array.isArray(current) ? current : []).filter((other) => other !== key)];
    for (const old of keys.splice(keep)) {
      this.memory.get(scope)?.delete(old);
      void this.queue(() => this.store.delete(scope, old));
    }
    this.write(scope, index, { at: this.now(), value: keys });
  }

  private slot(job: Job): Promise<void> {
    return new Promise((resolve) => {
      job.go = resolve;
      this.waiting.push(job);
      this.pump();
    });
  }

  /** Sichtbares zuerst; Vorausladen lässt immer einen Platz für den nächsten Klick frei. */
  private pump(): void {
    while (this.active < this.maxParallel) {
      let next = this.waiting.findIndex((job) => !job.background);
      if (next < 0 && this.active < Math.max(1, this.maxParallel - 1)) next = this.waiting.length ? 0 : -1;
      if (next < 0) return;
      const [job] = this.waiting.splice(next, 1);
      this.active++;
      job.go?.();
    }
  }
}

const secretParameter = /[?&;#][^=&\s]*(?:token|sesskey|session|passw|secret|signature|sig|credential|apikey|api_key|auth|key)[^=&\s]*=/i;

/** Letzte Sperre vor der Ablage: Adressen mit Zugangsdaten und einzelne Tokens werden ersetzt. */
export function withoutSecrets<T>(value: T): T {
  if (typeof value === "string")
    return value
      .replace(/(?:[a-z][a-z\d+.-]*:)?\/\/[^\s<>"']+/gi, (url) =>
        secretParameter.test(url) || /\/\/[^/?#]*@/.test(url) || /tokenpluginfile/i.test(url) ? "[link]" : url)
      .replace(/(?<![^\s?&"'>])(?:wstoken|sesskey|jsessionid|authorization|token)=[^\s<>"'&]+/gi, "[redacted]") as T;
  if (Array.isArray(value)) return value.map(withoutSecrets) as T;
  if (value && typeof value === "object")
    return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, withoutSecrets(item)])) as T;
  return value;
}

export function memoryStore(): CacheStore {
  const scopes = new Map<string, Map<string, string>>();
  return {
    async get(scope, key) {
      const raw = scopes.get(scope)?.get(key);
      return raw === undefined ? null : JSON.parse(raw);
    },
    async set(scope, key, value) {
      if (!scopes.has(scope)) scopes.set(scope, new Map());
      scopes.get(scope)!.set(key, JSON.stringify(value));
    },
    async delete(scope, key) {
      scopes.get(scope)?.delete(key);
    },
    async clear(scope) {
      scopes.delete(scope);
    },
    async size() {
      return [...scopes.values()].flatMap((entries) => [...entries.values()]).reduce((sum, raw) => sum + raw.length, 0);
    },
  };
}

export function indexedDbStore(factory: IDBFactory): CacheStore {
  let db: Promise<IDBDatabase> | undefined;
  const open = () =>
    (db ??= new Promise<IDBDatabase>((resolve, reject) => {
      const request = factory.open("schulpult-cache", 1);
      request.onupgradeneeded = () => request.result.createObjectStore("entries");
      request.onsuccess = () => {
        request.result.onversionchange = () => request.result.close();
        request.result.onclose = () => (db = undefined);
        resolve(request.result);
      };
      request.onerror = () => {
        db = undefined;
        reject(request.error);
      };
    }));
  const run = async <T>(mode: IDBTransactionMode, work: (entries: IDBObjectStore) => IDBRequest<T>): Promise<T> => {
    const database = await open();
    return new Promise<T>((resolve, reject) => {
      const transaction = database.transaction("entries", mode);
      const request = work(transaction.objectStore("entries"));
      transaction.oncomplete = () => resolve(request.result);
      transaction.onabort = transaction.onerror = () => reject(transaction.error ?? request.error);
    });
  };
  return {
    get: async (scope, key) => (await run("readonly", (entries) => entries.get(`${scope}\n${key}`))) ?? null,
    set: async (scope, key, value) => void (await run("readwrite", (entries) => entries.put(value, `${scope}\n${key}`))),
    delete: async (scope, key) => void (await run("readwrite", (entries) => entries.delete(`${scope}\n${key}`))),
    clear: async (scope) =>
      void (await run("readwrite", (entries) => entries.delete(IDBKeyRange.bound(`${scope}\n`, `${scope}\n\uffff`)))),
    size: async () => (await run("readonly", (entries) => entries.getAll())).reduce((sum, entry) => sum + JSON.stringify(entry).length, 0),
  };
}

/** IndexedDB des Fensters; gesperrt oder nicht vorhanden heißt: nur für diesen Lauf merken. */
export function browserStore(window: { indexedDB?: IDBFactory } | null | undefined): CacheStore {
  try {
    if (window?.indexedDB) return indexedDbStore(window.indexedDB);
  } catch {
    /* Zugriff verboten */
  }
  return memoryStore();
}

/** Höchstens `max` gleichzeitige Netzanfragen; die neueste (der letzte Klick) kommt zuerst dran. */
export function limiter(max = MAX_PARALLEL): <T>(work: () => Promise<T>) => Promise<T> {
  let active = 0;
  const waiting: (() => void)[] = [];
  return async (work) => {
    if (active >= max) await new Promise<void>((resolve) => waiting.push(resolve));
    else active++;
    try {
      return await work();
    } finally {
      const next = waiting.pop();
      if (next) next();
      else active--;
    }
  };
}
