import { callFailure, type CallParams } from "./calls.ts";
import { quizGate } from "./edu-course.ts";
import { htmlToPlain } from "./edu-extras.ts";

/** Ablauf eines Moodle-Tests ohne Oberfläche: eine Warteschlange, also nie zwei Schreibaufrufe gleichzeitig. */
type Fields = Record<string, unknown>;
const record = (v: unknown): Fields => (v !== null && typeof v === "object" && !Array.isArray(v) ? (v as Fields) : {});
const list = (v: unknown): Fields[] => (Array.isArray(v) ? v.map(record) : []);
const strings = (v: unknown): string[] => (Array.isArray(v) ? v.filter((x): x is string => typeof x === "string") : []);
const text = (v: unknown): string => (typeof v === "string" ? v : typeof v === "number" ? String(v) : "");
const int = (v: unknown): number => {
  const n = Number(v ?? 0);
  return Number.isFinite(n) ? Math.trunc(n) : 0;
};

export interface QuizField {
  name: string;
  value: string;
}
export interface QuizPort {
  read(fn: string, params: CallParams): Promise<unknown>;
  write(fn: string, params: CallParams): Promise<unknown>;
  now(): number;
  later(run: () => void, ms: number): () => void;
  /** Örtliche Entwürfe; `null` löscht. */
  load(key: string): unknown;
  keep(key: string, value: unknown): void;
  changed(): void;
}
export interface RunningAttempt {
  id: number;
  state: string;
  page: number;
}
export interface QuizIntro {
  gate: "app" | "browser" | "blocked";
  /** Regeln und Gründe im Wortlaut von Moodle. */
  rules: string[];
  reasons: string[];
  password: boolean;
  used: number;
  running?: RunningAttempt;
}
export interface QuizQuestion {
  slot: number;
  html: string;
  sequence: number;
}
export interface QuizOverviewRow {
  slot: number;
  number: string;
  page: number;
  status: string;
  open: boolean;
}
export interface QuizReview {
  grade: string;
  info: { title: string; content: string }[];
  questions: QuizQuestion[];
}
export type QuizNotice = "" | "offline" | "uncertain" | "notsent" | "changed" | "overdue" | "auth" | "refused";

const SAVE_AFTER_MS = 3000;
const RETRY_MS = 15_000;

async function runningAttempt(port: QuizPort, quizid: number): Promise<RunningAttempt | undefined> {
  const attempts = list(record(await port.read("mod_quiz_get_user_attempts", { quizid, status: "unfinished" }))["attempts"]);
  const a = attempts.at(-1);
  return a && int(a["id"]) > 0 ? { id: int(a["id"]), state: text(a["state"]), page: Math.max(0, int(a["currentpage"])) } : undefined;
}

/** Alles, was der Startdialog wissen muss. */
export async function quizIntro(port: Pick<QuizPort, "read">, quizid: number): Promise<QuizIntro> {
  const read = port as QuizPort;
  const [access, types, running, finished, next] = await Promise.all([
    port.read("mod_quiz_get_quiz_access_information", { quizid }).then(record),
    port.read("mod_quiz_get_quiz_required_qtypes", { quizid }).then(record),
    runningAttempt(read, quizid),
    port.read("mod_quiz_get_user_attempts", { quizid, status: "finished" }).then(record),
    port.read("mod_quiz_get_attempt_access_information", { quizid, attemptid: 0 }).then(record),
  ]);
  const rules = strings(access["activerulenames"]);
  // „Keine weiteren Versuche“ gilt nicht für einen Versuch, der schon läuft.
  const reasons = [...strings(access["preventaccessreasons"]), ...(running ? [] : strings(next["preventnewattemptreasons"]))];
  return {
    gate: quizGate(strings(types["questiontypes"]), rules, access["canattempt"] === true, reasons),
    rules: strings(access["accessrules"]).map(htmlToPlain),
    reasons: reasons.map(htmlToPlain),
    password: rules.includes("quizaccess_password"),
    used: list(finished["attempts"]).length + (running ? 1 : 0),
    running,
  };
}

/** Bricht einen Schreibaufruf ab, weil sich der Stand am Server geändert hat. */
const STOP = Symbol("stop");
const questionsOf = (data: Fields): QuizQuestion[] =>
  list(data["questions"]).map((q) => ({ slot: int(q["slot"]), html: text(q["html"]), sequence: int(q["sequencecheck"]) }));

export class QuizRun {
  phase: "loading" | "page" | "overview" | "closed" = "loading";
  notice: QuizNotice = "";
  /** Hinweis von Moodle zu `refused` oder zur gesperrten Durchsicht. */
  detail = "";
  busy = false;
  attempt = 0;
  page = 0;
  nextPage = -1;
  questions: QuizQuestion[] = [];
  /** Zählt mit jeder neu geladenen Seite; dann baut die Ansicht den Rahmen neu auf. */
  version = 0;
  /** Nach dem Aufbau einzusetzen: ungesendeter Entwurf dieser Seite. */
  restore: QuizField[] | null = null;
  /** Eigene Eingaben, die einem neueren Stand am Server weichen mussten. */
  mine: QuizField[] | null = null;
  /** Ungesendetes, das nach der Abgabe nicht mehr ankommen kann. */
  lost = false;
  expired = false;
  summary: QuizOverviewRow[] = [];
  review: QuizReview | null = null;
  savedAt = 0;

  private readonly port: QuizPort;
  private readonly quizId: number;
  private readonly password: string;
  readonly sequential: boolean;
  private fields: QuizField[] = [];
  private dirty = false;
  /** Auf dieser Seite wurde etwas eingegeben, auch wenn es schon zwischengespeichert ist. */
  private edited = false;
  /** Ein Aufruf ging schief: vor dem nächsten Schreiben zuerst den Server lesen. */
  private stale = false;
  private leaving = false;
  private submitting = false;
  private closedByUser = false;
  private wanted: number | null = null;
  private endsAt = 0;
  private skew = 0;
  private triedAt = 0;
  private queue: Promise<void> = Promise.resolve();
  private stopTimer: () => void = () => undefined;

  constructor(port: QuizPort, options: { quizId: number; sequential: boolean; password: string }) {
    this.port = port;
    this.quizId = options.quizId;
    this.sequential = options.sequential;
    this.password = options.password;
  }

  /** Laufenden Versuch fortsetzen, sonst einen neuen beginnen. */
  start(running?: RunningAttempt): Promise<void> {
    return this.run(async () => {
      let attempt = running;
      if (!attempt) {
        try {
          const a = record(record(await this.port.write("mod_quiz_start_attempt", { quizid: this.quizId, forcenew: 0, ...this.preflight() }))["attempt"]);
          attempt = { id: int(a["id"]), state: text(a["state"]), page: Math.max(0, int(a["currentpage"])) };
          // Gerade begonnen: `timestart` ist die Uhrzeit des Servers.
          const started = int(a["timestart"]) * 1000;
          if (started > 0 && Math.abs(started - this.port.now()) > 2000) this.port.keep(`${attempt.id}:clock`, started - this.port.now());
        } catch (error) {
          const { kind, code } = callFailure(error);
          if (kind !== "uncertain" && code !== "attemptstillinprogress") throw error;
          attempt = await runningAttempt(this.port, this.quizId);
          if (!attempt) throw error;
        }
      }
      if (attempt.id <= 0) throw new Error("response");
      this.attempt = attempt.id;
      this.skew = Number(this.port.load(`${attempt.id}:clock`)) || 0;
      this.wanted = attempt.page;
      await this.access();
      if (attempt.state === "overdue") return this.showOverview("overdue");
      await this.show(attempt.page);
      // Während die App zu war, lief die Zeit ab: samt Entwurf gleich abgeben.
      if (this.expired) await this.finish(1);
    });
  }

  /** Die Ansicht hat die Seite aufgebaut und den Entwurf eingesetzt. */
  ready(fields: QuizField[]): void {
    this.fields = fields;
    if (this.restore) this.schedule();
    this.restore = null;
  }

  /** Jede Eingabe: sofort örtlich, drei Sekunden nach der letzten am Server. */
  input(fields: QuizField[]): void {
    if (this.phase !== "page" || this.expired) return;
    this.fields = fields;
    this.dirty = this.edited = true;
    this.port.keep(this.key(), fields);
    this.schedule();
  }

  /** Seite wechseln: erst abgeben, was hier steht, dann die nächste frisch laden. */
  go(page: number): Promise<void> {
    return this.leave(() => this.show(page));
  }
  overview(): Promise<void> {
    return this.leave(() => this.showOverview(""));
  }
  /** Aus der Übersicht zurück; dort ist nichts mehr ungesendet. */
  back(page: number): Promise<void> {
    return this.run(() => this.show(page));
  }

  /** Endgültig abgeben, nur nach Bestätigung. */
  submit(): Promise<void> {
    if (this.submitting || this.phase !== "overview") return Promise.resolve();
    this.submitting = true;
    return this.run(() => this.finish(0)).finally(() => (this.submitting = false));
  }

  takeMine(): QuizField[] | null {
    const mine = this.mine;
    this.mine = null;
    if (this.notice === "changed") this.notice = "";
    this.port.keep(this.key(), null);
    return mine;
  }

  /** Wieder online, wieder im Vordergrund oder „Erneut versuchen“: erst der Server, dann das Ungesendete. */
  resume(): Promise<void> {
    if (this.phase === "closed" ? this.notice === "" : !this.attempt) return Promise.resolve();
    return this.run(async () => {
      if (this.phase === "closed") return this.close_();
      await this.refresh();
      if (this.dirty) await this.save();
    });
  }

  /** Verbleibende Zeit nach der Uhr des Servers, oder null ohne Zeitlimit. */
  left(): number | null {
    return this.endsAt ? Math.max(0, this.endsAt - this.port.now() - this.skew) : null;
  }

  /** Jede Sekunde: Ende der Zeit und erneute Versuche nach einem Ausfall. */
  tick(): void {
    if (this.busy || this.phase === "closed" || !this.attempt) return;
    const over = this.left() === 0;
    if (over && !this.expired) this.expired = true;
    else if (!(over || this.stale || this.wanted !== null) || this.port.now() - this.triedAt < RETRY_MS) return;
    void this.resume();
  }

  /** Ansicht geschlossen; Entwürfe bleiben. */
  close(): void {
    this.closedByUser = true;
    this.stopTimer();
  }

  private key = () => `${this.attempt}:${this.page}`;
  private preflight = (): CallParams => (this.password ? { "preflightdata[0][name]": "quizpassword", "preflightdata[0][value]": this.password } : {});
  private data(): CallParams {
    return Object.fromEntries(this.fields.flatMap((f, i) => [[`data[${i}][name]`, f.name], [`data[${i}][value]`, f.value]]));
  }

  private schedule(): void {
    this.stopTimer();
    this.stopTimer = this.port.later(() => void this.run(() => this.save()), SAVE_AFTER_MS);
  }

  private run(work: () => Promise<void>): Promise<void> {
    return (this.queue = this.queue.then(async () => {
      if (this.closedByUser) return;
      this.busy = true;
      this.triedAt = this.port.now();
      this.port.changed();
      try {
        await work();
      } catch (error) {
        if (error !== STOP) await this.failed(error);
      } finally {
        this.busy = false;
        this.port.changed();
      }
    }));
  }

  private async failed(error: unknown): Promise<void> {
    const { kind, code, detail } = callFailure(error);
    this.detail = "";
    if (kind === "moodle" && code === "attemptalreadyclosed") {
      try {
        return await this.close_();
      } catch {
        this.notice = "offline";
        return;
      }
    }
    this.stale = true;
    if (kind === "moodle" && code === "submissionoutofsequencefriendlymessage") {
      try {
        return await this.refresh();
      } catch (again) {
        if (again !== STOP) this.notice = "offline";
        return;
      }
    }
    if (kind === "network" || kind === "uncertain") this.notice = kind === "uncertain" && this.phase === "overview" ? "uncertain" : "offline";
    else if (kind === "auth") this.notice = "auth";
    else {
      this.notice = "refused";
      this.detail = htmlToPlain(detail);
    }
  }

  private async write(fn: string, params: CallParams): Promise<Fields> {
    if (this.stale) await this.refresh();
    this.stopTimer();
    return record(await this.port.write(fn, { attemptid: this.attempt, ...params, ...this.preflight() }));
  }

  private async access(): Promise<void> {
    const info = record(await this.port.read("mod_quiz_get_attempt_access_information", { quizid: this.quizId, attemptid: this.attempt }));
    this.endsAt = int(info["endtime"]) * 1000;
    if (info["isfinished"] === true) {
      await this.close_();
      throw STOP;
    }
    this.expired = this.left() === 0;
  }

  /** Stand am Server lesen; bricht ab, wenn der Versuch zu Ende ist oder anderswo weiterging. */
  private async refresh(): Promise<void> {
    await this.access();
    if (this.expired) {
      this.stale = false;
      await this.finish(1);
      throw STOP;
    }
    if (this.phase === "overview") {
      const uncertain = this.notice === "uncertain";
      await this.showOverview(uncertain ? "notsent" : this.notice === "overdue" ? "overdue" : "");
      if (uncertain) throw STOP;
      return;
    }
    if (this.wanted !== null) {
      await this.show(this.wanted);
      throw STOP;
    }
    const data = await this.load(this.page);
    const conflict = this.moved(this.fields, questionsOf(data));
    this.stale = false;
    this.notice = "";
    if (conflict) {
      const mine = this.edited ? this.fields : null;
      if (mine) this.port.keep(this.key(), mine);
      this.adopt(data, mine);
      // Auch ohne eigene Eingaben sagen, warum die Seite plötzlich anders aussieht.
      this.notice = "changed";
      throw STOP;
    }
  }

  /** `sequencecheck` am Server weiter als hier: Jemand hat inzwischen geantwortet. */
  private moved(fields: QuizField[], questions: QuizQuestion[]): boolean {
    return fields.some((f) => {
      const slot = /:(\d+)_:sequencecheck$/.exec(f.name)?.[1];
      const now = slot && questions.find((q) => q.slot === Number(slot));
      return !!now && now.sequence > 0 && now.sequence !== Number(f.value);
    });
  }

  private load(page: number): Promise<Fields> {
    return this.port.read("mod_quiz_get_attempt_data", { attemptid: this.attempt, page, ...this.preflight() }).then(record);
  }

  /** Neuer Stand vom Server; `mine` sind verdrängte eigene Eingaben. */
  private adopt(data: Fields, mine: QuizField[] | null): void {
    this.questions = questionsOf(data);
    this.nextPage = data["nextpage"] == null ? -1 : int(data["nextpage"]);
    this.fields = [];
    this.dirty = this.edited = false;
    this.restore = null;
    this.mine = mine;
    this.notice = mine ? "changed" : "";
    this.phase = "page";
    this.version++;
  }

  private async show(page: number): Promise<void> {
    this.wanted = page;
    this.phase = "loading";
    const data = await this.load(page);
    this.wanted = null;
    this.stale = false;
    this.page = page;
    const draft = this.port.load(this.key());
    const saved = Array.isArray(draft) ? (draft as QuizField[]) : null;
    const old = saved && this.moved(saved, questionsOf(data));
    this.adopt(data, old ? saved : null);
    if (saved && !old) {
      this.restore = this.fields = saved;
      this.dirty = this.edited = true;
    }
  }

  private async showOverview(notice: QuizNotice): Promise<void> {
    const data = record(await this.port.read("mod_quiz_get_attempt_summary", { attemptid: this.attempt, ...this.preflight() }));
    this.summary = list(data["questions"]).map((q) => ({
      slot: int(q["slot"]),
      number: text(q["questionnumber"] ?? q["number"]),
      page: int(q["page"]),
      status: htmlToPlain(text(q["status"])),
      open: ["notyetanswered", "invalidanswer"].includes(text(q["stateclass"])) || ["todo", "invalid"].includes(text(q["state"])),
    }));
    this.wanted = null;
    this.stale = false;
    this.notice = notice;
    this.phase = "overview";
  }

  private async save(): Promise<void> {
    if (!this.dirty || this.phase !== "page") return;
    const sent = this.fields;
    await this.write("mod_quiz_save_attempt", this.data());
    this.savedAt = this.port.now();
    this.notice = "";
    if (this.fields === sent) this.settled();
    else this.schedule();
  }

  /** Bestätigt am Server: der Entwurf wird nicht mehr gebraucht. */
  private settled(): void {
    this.dirty = false;
    this.port.keep(this.key(), null);
  }

  private leave(then: () => Promise<void>): Promise<void> {
    if (this.leaving || this.phase !== "page") return Promise.resolve();
    this.leaving = true;
    return this.run(async () => {
      if (this.phase !== "page") return;
      const result = await this.write("mod_quiz_process_attempt", { ...this.data(), finishattempt: 0, timeup: 0 });
      this.settled();
      if (text(result["state"]) === "overdue") return this.showOverview("overdue");
      if (text(result["state"]) && result["state"] !== "inprogress") return this.close_();
      await then();
    }).finally(() => (this.leaving = false));
  }

  private async finish(timeup: 0 | 1): Promise<void> {
    const onPage = this.phase === "page", end = { finishattempt: 1, timeup };
    let result: Fields;
    try {
      result = await this.write("mod_quiz_process_attempt", { ...(onPage ? this.data() : {}), ...end });
      if (onPage) this.settled();
    } catch (error) {
      // Anderswo beantwortet und die Zeit ist um: ohne die eigenen Eingaben abgeben, der Stand am Server zählt.
      if (!onPage || callFailure(error).code !== "submissionoutofsequencefriendlymessage") throw error;
      this.dirty = this.edited;
      if (this.edited) this.port.keep(this.key(), this.fields);
      result = await this.write("mod_quiz_process_attempt", end);
    }
    if (result["state"] === "overdue") return this.showOverview("overdue");
    await this.close_();
  }

  /** Abgegeben, egal von wo: Durchsicht zeigen, wenn die Schule sie erlaubt. */
  private async close_(): Promise<void> {
    this.stopTimer();
    this.lost ||= this.dirty;
    this.phase = "closed";
    this.endsAt = 0;
    this.notice = "";
    this.detail = "";
    this.port.keep(`${this.attempt}:clock`, null);
    try {
      const data = record(await this.port.read("mod_quiz_get_attempt_review", { attemptid: this.attempt, page: -1 }));
      this.review = {
        grade: htmlToPlain(text(data["grade"])),
        info: list(data["additionaldata"]).map((row) => ({ title: htmlToPlain(text(row["title"])), content: htmlToPlain(text(row["content"])) })).filter((row) => row.content),
        questions: questionsOf(data),
      };
    } catch (error) {
      const { kind, detail } = callFailure(error);
      if (kind === "network") this.notice = "offline";
      else this.detail = htmlToPlain(detail) || "-";
    }
  }
}
