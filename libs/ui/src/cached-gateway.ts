import { KEEP_WEEKS, WEEKS_AFTER, WEEKS_BEFORE, codeOf, failureOf, isFresh, loadState, type Failure, type LoadState, type PolicyName } from "./cache-policy.ts";
import type { AbsenceContext, Lesson, MasterData, SchoolGateway, SchoolSummary } from "./gateway";
import { classRows, untisMessage, untisMessages, type UntisMessage, type UntisMessageDetail } from "./untis-extras.ts";
import { SchoolCache, limiter, type RefreshOptions, type Saved } from "./school-cache.ts";

/** Ein Datensatz mit Schlüssel, Frist und Anfrage. Neue Bereiche brauchen nur einen weiteren Eintrag. */
export interface Resource<T> {
  key: string;
  policy: PolicyName;
  load: () => Promise<T>;
  merge?: RefreshOptions<T>["merge"];
  keep?: number;
  /** Ein Teil fehlt: schon nach einer Minute neu versuchen statt nach der Frist. */
  incomplete?: (value: T) => boolean;
}

/** Was die Oberfläche von einem Datensatz zeigt. */
export class Live<T = unknown> {
  saved: Saved<T> | null = null;
  loading = false;
  failure: Failure | null = null;
  /** Letzter Versuch, damit Verbotenes nicht bei jedem Blick neu gefragt wird. */
  triedAt = 0;
  /** „Erneut versuchen“ für genau diesen Datensatz. */
  retry: () => void = () => undefined;
  get value(): T | undefined {
    return this.saved?.value;
  }
  /** Speicherzeit der gezeigten Daten („Stand“). */
  get at(): number | undefined {
    return this.saved?.at;
  }
  get state(): LoadState {
    return loadState(this);
  }
}

/**
 * Gespeichertes zuerst, danach frisch. Jeder Datensatz hat sein eigenes `Live` je Schlüssel,
 * deshalb kann eine späte Antwort nie unter einer anderen Woche oder einem anderen Profil landen.
 */
export class LiveData {
  readonly cache: SchoolCache;
  private readonly changed: () => void;
  private readonly now: () => number;
  private lives = new Map<string, Live>();
  scope = "";
  /** `connecting`: Anmeldung läuft noch, `offline`: nur Gespeichertes. */
  mode: "offline" | "connecting" | "online" = "offline";
  onAuthLost: () => void = () => undefined;

  constructor(cache: SchoolCache, changed: () => void = () => undefined) {
    this.cache = cache;
    this.changed = changed;
    this.now = cache.now;
  }

  /** Anderes Profil: alles Gezeigte und jede laufende Antwort des alten zählt nicht mehr. */
  open(scope: string): void {
    if (scope === this.scope) return;
    if (this.scope) this.cache.close(this.scope);
    this.scope = scope;
    this.mode = "offline";
    this.lives = new Map();
  }

  live<T>(key: string): Live<T> {
    let live = this.lives.get(key) as Live<T> | undefined;
    if (!live) {
      live = new Live<T>();
      live.saved = this.cache.inMemory<T>(this.scope, key);
      this.lives.set(key, live as Live);
    }
    return live;
  }

  /** Nur Gespeichertes lesen, ohne Anfrage. */
  async peek<T>(key: string): Promise<Live<T>> {
    const live = this.live<T>(key);
    if (!live.saved && this.scope) {
      const saved = await this.cache.peek<T>(this.scope, key);
      live.saved ??= saved;
      if (saved) this.changed();
    }
    return live;
  }

  async show<T>(resource: Resource<T>, options: RefreshOptions<T> = {}): Promise<Live<T>> {
    const scope = this.scope;
    const live = this.live<T>(resource.key);
    if (!scope) return live;
    live.retry = () => void this.show(resource, { force: true });
    if (live.failure === "forbidden" && !options.force && !options.afterWrite && isFresh(resource.policy, (this.now() - live.triedAt) / 1000))
      return live;
    if (!live.saved && !options.background) {
      live.loading = true;
      live.failure = null;
    }
    await this.peek(resource.key);
    if (scope !== this.scope) return live;
    if (this.mode !== "online") {
      live.loading = this.mode === "connecting";
      live.failure = live.saved || live.loading ? null : "auth";
      this.changed();
      return live;
    }
    if (!options.background) live.loading = true;
    const { merge, keep } = resource;
    const force =
      options.force ||
      (!!live.saved && !!resource.incomplete?.(live.saved.value) && this.now() - live.saved.at > 60_000);
    const entry = await this.cache.refresh(scope, resource.key, resource.policy, resource.load, { merge, keep, ...options, force });
    if (scope !== this.scope) return live;
    live.loading = false;
    live.triedAt = this.now();
    live.failure = entry.failure;
    // Eine frische Antwort ist ein neues Objekt; Übersprungenes und Fehler liefern den Stand im Speicher.
    if (!live.saved || entry.saved !== this.cache.inMemory(scope, resource.key)) live.saved = entry.saved ?? live.saved;
    if (entry.failure === "auth" && this.mode === "online") this.onAuthLost();
    this.changed();
    return live;
  }

  /** Im Hintergrund, in dieser Reihenfolge, mit den Vorladefristen. */
  prefetch(resources: Resource<any>[]): Promise<unknown> {
    if (this.mode !== "online") return Promise.resolve();
    return Promise.all(resources.map((resource) => this.show(resource, { background: true })));
  }

  /** Schon geladenen Wert zeigen und speichern. */
  put<T>(key: string, value: T): void {
    if (!this.scope) return;
    this.live<T>(key).saved = { at: this.now(), value };
    this.cache.put(this.scope, key, value);
    this.changed();
  }

  /** Örtliche Änderung an Gezeigtem und Gespeichertem, z. B. „gelesen“. */
  update<T>(key: string, change: (value: T) => T): void {
    const live = this.live<T>(key);
    if (live.saved) live.saved = { at: live.saved.at, value: change(live.saved.value) };
    void this.cache.update(this.scope, key, change);
    this.changed();
  }

  /** Gespeichertes löschen und das Gezeigte vergessen. */
  async clear(): Promise<void> {
    this.lives = new Map();
    if (this.scope) await this.cache.clear(this.scope);
  }
}

/** `yyyymmdd` plus Tage. */
export function shiftDay(stamp: number, days: number): number {
  const date = new Date(Date.UTC(Math.floor(stamp / 10000), (Math.floor(stamp / 100) % 100) - 1, (stamp % 100) + days));
  return date.getUTCFullYear() * 10000 + (date.getUTCMonth() + 1) * 100 + date.getUTCDate();
}

/** Montage der vorauszuladenden Wochen, die gezeigte zuerst. */
export function weeksAround(monday: number): number[] {
  const offsets = [
    ...Array.from({ length: WEEKS_AFTER + 1 }, (_, i) => i),
    ...Array.from({ length: WEEKS_BEFORE }, (_, i) => -i - 1),
  ].sort((a, b) => Math.abs(a) - Math.abs(b) || b - a);
  return offsets.map((offset) => shiftDay(monday, offset * 7));
}

/** Teile, die diesmal nicht kamen, bleiben vom letzten Mal, mit ihrer eigenen Zeit. */
function mergeWeek(fresh: SchoolSummary, saved: Saved<SchoolSummary>): SchoolSummary {
  const result = { ...fresh };
  for (const part of fresh.failed ?? []) {
    const at = saved.value.savedAt?.[part] ?? (saved.value.failed?.includes(part) ? undefined : saved.at);
    if (at === undefined) continue;
    result[part] = saved.value[part];
    result.savedAt = { ...result.savedAt, [part]: at };
  }
  return result;
}

export interface DayPlan {
  lessons: Lesson[];
  /** So viele Stundenpläne kamen nicht an. */
  missing: number;
}

/** Alle Stunden der Schule an einem Tag: aus den Klassenplänen, sonst aus den Raumplänen. */
export async function dayPlan(gateway: SchoolGateway, master: MasterData, date: number): Promise<DayPlan> {
  let failure: unknown = "network";
  for (const [type, list] of [[1, master.classes], [4, master.rooms]] as const) {
    if (!gateway.timetableFor || !list.length) continue;
    const found = new Map<string, Lesson>();
    const run = limiter();
    let missing = 0, denied = false;
    await Promise.all(list.map((entity) => run(async () => {
      if (denied) return void missing++;
      try {
        for (const lesson of await gateway.timetableFor!(type, entity.id, date, date))
          found.set(`${lesson.id}:${lesson.date}:${lesson.startTime}:${lesson.endTime}`, lesson);
      } catch (error) {
        missing++;
        failure = error;
        denied ||= failureOf(error) !== "network";
      }
    })));
    if (missing < list.length) return { lessons: [...found.values()], missing };
  }
  throw failure;
}

/** Neue Schnittstelle zuerst; erlaubt die Schule sie nicht, gilt der bisherige Weg. Antwortet auch der nur mit einer Webseite, ist es nicht freigegeben. */
async function orElse<T>(load: (() => Promise<unknown>) | undefined, parse: (value: unknown) => T, old: () => Promise<T>): Promise<T> {
  let refused: unknown;
  try {
    if (load) return parse(await load());
  } catch (error) {
    if (failureOf(error) !== "forbidden" && codeOf(error) !== "response") throw error;
    refused = error;
  }
  return old().catch((error) => {
    throw failureOf(refused) === "forbidden" && codeOf(error) === "response" ? refused : error;
  });
}

/** Alle WebUntis-Datensätze eines Profils. */
export const schoolResources = (gateway: SchoolGateway) => ({
  week: (monday: number): Resource<SchoolSummary> => ({
    key: `week:${monday}`,
    policy: "timetable",
    load: () => gateway.week(monday, shiftDay(monday, 6)),
    merge: mergeWeek,
    keep: KEEP_WEEKS,
    incomplete: (week) => !!week.failed?.length,
  }),
  /** Schuljahr, Stundenraster und Ferien; einzelne Teile können fehlen. */
  context: (): Resource<AbsenceContext> => ({
    key: "context",
    policy: "master",
    load: () => gateway.absenceContext(),
    merge: (fresh, { value }) => ({
      schoolYear: fresh.schoolYear ?? value.schoolYear,
      timegrid: fresh.timegrid ?? value.timegrid,
      holidays: fresh.holidays ?? value.holidays,
    }),
    incomplete: (context) => !context.schoolYear || !context.timegrid || !context.holidays,
  }),
  absences: (start: number, end: number) => ({
    key: `absences:${start}`,
    policy: "school" as const,
    load: () => gateway.absences(start, end),
    keep: 2,
  }),
  messages: (): Resource<UntisMessage[]> => ({
    key: "messages",
    policy: "school",
    load: () => orElse(gateway.untisRead?.bind(gateway, "rest/view/v1/messages"), untisMessages, () => gateway.messages()),
  }),
  /** Nur beim Öffnen laden: der Abruf markiert die Nachricht an der Schule als gelesen. */
  message: (id: number): Resource<UntisMessageDetail> => ({
    key: `message:${id}`,
    policy: "school",
    load: () => orElse<UntisMessageDetail>(gateway.untisRead?.bind(gateway, `rest/view/v1/messages/${id}`), untisMessage, () => gateway.messageDetail!(id)),
    keep: 50,
  }),
  news: (date: number) => ({
    key: `news:${date}`,
    policy: "school" as const,
    load: () => gateway.news!(date),
    keep: 3,
  }),
  /** Prüfungen, Noten und Klassenbuch der letzten zwölf Monate. */
  planner: (today: number) => ({
    key: "planner-data",
    policy: "school" as const,
    load: async () => {
      const [startDate, endDate] = [shiftDay(today, -365), shiftDay(today, 90)];
      const data = await gateway.plannerData!(startDate, endDate);
      if (data.classbook !== null || !gateway.untisRead || !gateway.untisSelf) return data;
      // Die gewohnte Klassenbuch-Abfrage ist gesperrt: Ersatz, sonst bleibt der Teil leer.
      const events = await gateway.untisSelf()
        .then(({ personId }) => gateway.untisRead!("classreg/classregevents", { startDate, endDate, studentId: personId }))
        .then((value) => classRows(value).map((row) => ({ date: row.from, subjectname: row.text ? row.title : "", text: row.text ?? row.title })))
        .catch(() => null);
      return { ...data, classbook: events };
    },
  }),
  lesson: (lesson: Lesson) => ({
    key: `lesson:${lesson.date}:${lesson.startTime}:${lesson.endTime}:${lesson.id}`,
    policy: "school" as const,
    // „Nicht angeboten“ ist auch eine Antwort; null gilt im Cache als fehlend.
    load: async () => (await gateway.lessonInfo!(lesson)) ?? { topic: "", homework: [], notes: "", attachments: [] },
    keep: 60,
  }),
  master: () => ({ key: "master", policy: "master" as const, load: () => gateway.masterData!(), 
    // Vor den Looks gespeicherte Fächer haben noch kein Feld für die Farbe.
    incomplete: (m: MasterData) => (!m.classes.length && !m.rooms.length) || m.subjects.some((subject) => subject.color === undefined) }),
  plan: (type: number, id: number, monday: number) => ({
    key: `plan:${type}:${id}:${monday}`,
    policy: "foreign" as const,
    load: () => gateway.timetableFor!(type, id, monday, shiftDay(monday, 6)),
    keep: 40,
  }),
  day: (master: MasterData, date: number) => ({
    key: `day:${date}`,
    policy: "foreign" as const,
    load: () => dayPlan(gateway, master, date),
    keep: 7,
  }),
});
export type SchoolResources = ReturnType<typeof schoolResources>;
