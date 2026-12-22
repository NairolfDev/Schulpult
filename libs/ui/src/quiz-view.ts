import { CommonModule, DOCUMENT } from "@angular/common";
import { ChangeDetectorRef, Component, EventEmitter, Input, OnDestroy, OnInit, Output, inject } from "@angular/core";
import { FormsModule } from "@angular/forms";
import "../../../assets/quiz/form.js";
import { AskBox } from "./ask-box";
import { EDU_SITE, type CourseItem } from "./edu-course";
import { quizzes, type EduQuiz } from "./edu-extras";
import { ForeignHtml } from "./foreign-html";
import { SCHOOL_GATEWAY } from "./gateway";
import type { LocalDrafts } from "./local-drafts";
import { openLink } from "./open-link";
import { QuizRun, quizIntro, type QuizField, type QuizIntro, type QuizNotice, type QuizPort, type QuizQuestion } from "./quiz-flow";
import { failureText, superWords, type Lang } from "./super-words";

/** Gemeinsame Feldlogik aller Apps aus `assets/quiz/form.js`. */
interface QuizForm {
  collect(root: ParentNode): QuizField[];
  restore(root: ParentNode, saved: QuizField[]): void;
  watch(root: EventTarget, changed: (fields: QuizField[]) => void): void;
  needsBrowser(root: ParentNode): boolean;
}
const form = (globalThis as unknown as { SchulpultQuiz: QuizForm }).SchulpultQuiz;

const labels = {
  de: {
    limit: "Zeitlimit",
    noLimit: "Kein Zeitlimit",
    minutes: (n: number) => (n === 1 ? "1 Minute" : `${n} Minuten`),
    attempts: "Versuche",
    used: (used: number, max: number) => (max ? `${used} von ${max} benutzt` : `${used} benutzt, unbegrenzt erlaubt`),
    rules: "Regeln der Schule",
    autoSubmit: "Wenn die Zeit um ist, wird der Test automatisch abgegeben, auch wenn die App geschlossen ist und du zurückkommst.",
    sequential: "Die Fragen kommen in fester Reihenfolge. Zurück geht es nicht.",
    password: "Passwort des Tests",
    passwordHint: "Es wird nicht gespeichert.",
    start: "Test starten",
    resume: "Versuch fortsetzen",
    starting: "Wird gestartet …",
    browserOnly: "Dieser Test hat Fragen oder Regeln, die nur im Browser gehen.",
    blocked: "Du kannst diesen Test gerade nicht starten.",
    left: "Verbleibende Zeit",
    page: (n: number) => `Seite ${n}`,
    saving: "Wird gespeichert …",
    savedAt: (time: string) => `Gespeichert um ${time}`,
    local: "Eingaben sind auf diesem Gerät gesichert",
    previous: "Zurück",
    next: "Weiter",
    toOverview: "Zur Übersicht",
    overview: "Übersicht",
    question: (n: string) => `Frage ${n}`,
    info: "Hinweistext",
    openCount: (n: number) => (n === 0 ? "Alle Fragen sind beantwortet." : n === 1 ? "Eine Frage ist noch offen." : `${n} Fragen sind noch offen.`),
    backTo: "Zurück zu den Fragen",
    submit: "Abgeben",
    ask: (name: string, open: string) => `„${name}“ endgültig abgeben? ${open} Danach kannst du nichts mehr ändern.`,
    submitted: "Der Test ist abgegeben.",
    lost: "Deine letzten Eingaben kamen vor der Abgabe nicht mehr an. Sie liegen noch auf diesem Gerät, zählen aber nicht.",
    grade: "Bewertung",
    review: "Durchsicht",
    noReview: "Eine Durchsicht ist gerade nicht möglich.",
    finish: "Fertig",
    onlyBrowser: "Nur im Browser: Diese Frage braucht eine Oberfläche, die es nur auf Eduvidual gibt.",
    sameAttempt: "Diesen Versuch im Browser öffnen",
    mine: "Meine Eingaben einsetzen",
    theirs: "Stand von Eduvidual behalten",
    notices: {
      offline: "Keine Verbindung. Deine Antworten bleiben auf diesem Gerät und werden gespeichert, sobald Eduvidual wieder erreichbar ist.",
      uncertain: "Unklar, ob die Abgabe angekommen ist. Der Stand wird bei Eduvidual nachgefragt; es wird nichts doppelt abgegeben.",
      notsent: "Die Abgabe ist nicht angekommen, der Test ist noch offen. Du kannst jetzt noch einmal abgeben.",
      changed: "Diese Seite wurde inzwischen anderswo beantwortet, zum Beispiel im Browser. Du siehst den Stand von Eduvidual.",
      overdue: "Die Zeit ist um. Du kannst nur noch abgeben.",
      auth: "Deine Anmeldung bei Eduvidual ist abgelaufen. Melde dich neu an; deine Antworten bleiben auf diesem Gerät.",
      refused: "Eduvidual hat das abgelehnt.",
    } as Record<Exclude<QuizNotice, "">, string>,
  },
  en: {
    limit: "Time limit",
    noLimit: "No time limit",
    minutes: (n: number) => (n === 1 ? "1 minute" : `${n} minutes`),
    attempts: "Attempts",
    used: (used: number, max: number) => (max ? `${used} of ${max} used` : `${used} used, unlimited allowed`),
    rules: "School rules",
    autoSubmit: "When the time is up the quiz is submitted automatically, even if the app was closed and you come back later.",
    sequential: "The questions come in a fixed order. You cannot go back.",
    password: "Quiz password",
    passwordHint: "It is not saved.",
    start: "Start quiz",
    resume: "Continue attempt",
    starting: "Starting …",
    browserOnly: "This quiz has questions or rules that only work in the browser.",
    blocked: "You cannot start this quiz right now.",
    left: "Time left",
    page: (n: number) => `Page ${n}`,
    saving: "Saving …",
    savedAt: (time: string) => `Saved at ${time}`,
    local: "Your input is kept on this device",
    previous: "Back",
    next: "Next",
    toOverview: "To the overview",
    overview: "Overview",
    question: (n: string) => `Question ${n}`,
    info: "Information",
    openCount: (n: number) => (n === 0 ? "All questions are answered." : n === 1 ? "One question is still open." : `${n} questions are still open.`),
    backTo: "Back to the questions",
    submit: "Submit",
    ask: (name: string, open: string) => `Submit “${name}” for good? ${open} You cannot change anything afterwards.`,
    submitted: "The quiz has been submitted.",
    lost: "Your last input did not arrive before submission. It is still on this device but does not count.",
    grade: "Grade",
    review: "Review",
    noReview: "A review is not available right now.",
    finish: "Done",
    onlyBrowser: "Browser only: this question needs an interface that exists only on Eduvidual.",
    sameAttempt: "Open this attempt in the browser",
    mine: "Use my input",
    theirs: "Keep the state from Eduvidual",
    notices: {
      offline: "No connection. Your answers stay on this device and are saved as soon as Eduvidual can be reached again.",
      uncertain: "It is unclear whether the submission arrived. Eduvidual is being asked; nothing is submitted twice.",
      notsent: "The submission did not arrive, the quiz is still open. You can submit again now.",
      changed: "This page was answered elsewhere in the meantime, for example in the browser. You see the state from Eduvidual.",
      overdue: "The time is up. You can only submit now.",
      auth: "Your Eduvidual sign-in has expired. Please sign in again; your answers stay on this device.",
      refused: "Eduvidual refused this.",
    } as Record<Exclude<QuizNotice, "">, string>,
  },
};

/** Moodle-Test: Startdialog, Seiten, Übersicht, Abgabe und Durchsicht. Der Ablauf selbst steht in `quiz-flow.ts`. */
@Component({
  selector: "quiz-view",
  standalone: true,
  imports: [CommonModule, FormsModule, AskBox, ForeignHtml],
  host: { "(window:online)": "wake()", "(window:focus)": "wake()", "(document:visibilitychange)": "wake()" },
  styleUrl: "./parts.css",
  styles: `
    :host { display: grid; gap: 14px; }
    dl { display: grid; grid-template-columns: max-content 1fr; gap: 8px 18px; margin: 0; font-size: 0.9375rem; }
    dt { color: var(--muted); }
    dd { margin: 0; }
    ul { margin: 0; padding-left: 1.2em; font-size: 0.875rem; line-height: 1.5; }
    .start { display: grid; gap: 14px; }
    .start label { display: grid; gap: 6px; font-size: 0.8125rem; font-weight: 600; color: var(--muted); max-width: 360px; }
    .bar { position: sticky; top: 0; z-index: 5; display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 6px 16px; padding: 10px 0; background: var(--panel); border-bottom: 1px solid var(--line); }
    .clock { font-weight: var(--w-strong); font-variant-numeric: tabular-nums; }
    .clock.soon { color: var(--k-cancelled); }
    .moving { opacity: 0.55; }
    .turn { justify-content: space-between; }
    .alert, .notice { margin: 0; }
    .notice .edu-actions { margin-top: 10px; }
    .row { display: flex; align-items: center; gap: 12px; width: 100%; min-height: 44px; padding: 10px 0; border: 0; border-top: 1px solid var(--line); background: none; text-align: left; font-size: 0.9375rem; }
    .row span:first-child { flex: 1; font-weight: 600; }
    button.row:disabled { opacity: 1; cursor: default; }
  `,
  template: `
    <p *ngIf="error" class="alert" role="alert">
      {{ error }}
      <button *ngIf="!intro" type="button" class="text-button" (click)="load()">{{ words[language].retry }}</button>
    </p>
    <p *ngIf="!intro && !error" class="muted" role="status">{{ words[language].loading }}</p>

    <form *ngIf="intro && !run" class="start" (ngSubmit)="start()">
      <p *ngIf="quiz?.intro" class="muted">{{ quiz!.intro }}</p>
      <dl>
        <dt>{{ t.limit }}</dt><dd>{{ quiz?.timeLimitMinutes ? t.minutes(quiz!.timeLimitMinutes!) : t.noLimit }}</dd>
        <dt>{{ t.attempts }}</dt><dd>{{ t.used(intro.used, quiz?.maxAttempts ?? 0) }}</dd>
      </dl>
      <div *ngIf="intro.rules.length"><p class="muted">{{ t.rules }}</p><ul><li *ngFor="let rule of intro.rules">{{ rule }}</li></ul></div>
      <ng-container *ngIf="intro.gate === 'app'">
        <p *ngIf="sequential" class="notice">{{ t.sequential }}</p>
        <p *ngIf="quiz?.timeLimitMinutes" class="notice">{{ t.autoSubmit }}</p>
        <label *ngIf="intro.password">{{ t.password }}
          <input type="password" name="quizpassword" [(ngModel)]="password" autocomplete="off" required />
          <span>{{ t.passwordHint }}</span>
        </label>
        <div class="edu-actions">
          <button type="submit" class="primary" [disabled]="starting || !online || (intro.password && !password)">{{ starting ? t.starting : intro.running ? t.resume : t.start }}</button>
          <button type="button" class="secondary" (click)="closed.emit()">{{ words[language].cancel }}</button>
        </div>
        <p *ngIf="!online" class="muted">{{ words[language].needsOnline }}</p>
      </ng-container>
      <ng-container *ngIf="intro.gate === 'browser'">
        <p class="notice">{{ t.browserOnly }}</p>
        <div class="edu-actions"><button type="button" class="primary" (click)="browser(item.link)">{{ words[language].openBrowser }} ↗</button></div>
      </ng-container>
      <div *ngIf="intro.gate === 'blocked'" class="notice">{{ t.blocked }}<ul><li *ngFor="let reason of intro.reasons">{{ reason }}</li></ul></div>
    </form>

    <ng-container *ngIf="run as r">
      <div *ngIf="r.phase !== 'closed'" class="bar">
        <span *ngIf="r.left() !== null" class="clock" [class.soon]="r.left()! < 60000" role="timer" [attr.aria-label]="t.left">{{ t.left }}: {{ clock(r.left()!) }}</span>
        <span class="muted" role="status">{{ r.busy ? t.saving : r.savedAt ? t.savedAt(time(r.savedAt)) : draftFailed ? words[language].draftFailed : t.local }}</span>
      </div>
      <div *ngIf="r.notice as notice" [class]="notice === 'changed' ? 'notice' : 'alert'" role="alert">
        {{ notice === 'refused' && r.detail ? r.detail : t.notices[notice] }}
        <div *ngIf="notice === 'changed' && r.mine" class="edu-actions">
          <button type="button" class="secondary" (click)="useMine(true)">{{ t.mine }}</button>
          <button type="button" class="secondary" (click)="useMine(false)">{{ t.theirs }}</button>
        </div>
        <button *ngIf="notice !== 'changed' && notice !== 'overdue' && notice !== 'notsent'" type="button" class="text-button" [disabled]="r.busy" (click)="r.resume()">{{ words[language].retry }}</button>
      </div>

      <p *ngIf="r.phase === 'loading' && !r.notice" class="muted" role="status">{{ words[language].loading }}</p>
      <ng-container *ngIf="r.phase === 'page'">
        <foreign-html
          [html]="pageHtml"
          [label]="item.title + ', ' + t.page(r.page + 1)"
          [class.moving]="moving"
          [attr.inert]="moving || r.expired ? '' : null"
          [language]="language"
          [look]="look"
          [dark]="dark"
          (ready)="pageReady($event)"
        />
        <div class="edu-actions turn">
          <button *ngIf="!r.sequential && r.page > 0; else gap" type="button" class="secondary" [disabled]="moving" (click)="go(r.page - 1)">‹ {{ t.previous }}</button>
          <ng-template #gap><span></span></ng-template>
          <span class="edu-actions">
            <button *ngIf="r.nextPage >= 0 && !r.sequential" type="button" class="secondary" [disabled]="moving" (click)="go(null)">{{ t.toOverview }}</button>
            <button type="button" class="primary" [disabled]="moving" (click)="go(r.nextPage >= 0 ? r.nextPage : null)">{{ r.nextPage >= 0 ? t.next : t.toOverview }}</button>
          </span>
        </div>
      </ng-container>

      <ng-container *ngIf="r.phase === 'overview'">
        <h3 class="edu-section-title">{{ t.overview }}</h3>
        <div>
          <button *ngFor="let row of r.summary" type="button" class="row" [disabled]="r.busy || r.notice === 'overdue' || r.expired || (r.sequential && row.page !== r.page)" (click)="r.back(row.page)">
            <span>{{ row.number && row.number !== 'i' ? t.question(row.number) : t.info }}</span>
            <span class="status-pill" [attr.data-state]="row.open ? 'open' : 'excused'">{{ row.status || '-' }}</span>
          </button>
        </div>
        <p>{{ t.openCount(openCount) }}</p>
        <ask-box *ngIf="asking" [language]="language" [action]="t.submit" [busy]="r.busy" (yes)="submit()" (no)="asking = false">{{ t.ask(item.title, t.openCount(openCount)) }}</ask-box>
        <div *ngIf="!asking" class="edu-actions">
          <button *ngIf="r.notice !== 'overdue' && !r.expired" type="button" class="secondary" [disabled]="r.busy" (click)="r.back(r.page)">{{ t.backTo }}</button>
          <button type="button" class="primary" [disabled]="r.busy" (click)="asking = true">{{ t.submit }}</button>
        </div>
      </ng-container>

      <ng-container *ngIf="r.phase === 'closed'">
        <p class="notice" role="status">{{ t.submitted }}</p>
        <p *ngIf="r.lost" class="alert" role="alert">{{ t.lost }}</p>
        <ng-container *ngIf="r.review as review; else noReview">
          <dl>
            <ng-container *ngIf="review.grade"><dt>{{ t.grade }}</dt><dd>{{ review.grade }}</dd></ng-container>
            <ng-container *ngFor="let row of review.info"><dt>{{ row.title }}</dt><dd>{{ row.content }}</dd></ng-container>
          </dl>
          <ng-container *ngIf="review.questions.length">
            <h3 class="edu-section-title">{{ t.review }}</h3>
            <foreign-html [html]="reviewHtml" [label]="t.review" [language]="language" [look]="look" [dark]="dark" />
          </ng-container>
        </ng-container>
        <ng-template #noReview><p *ngIf="r.detail" class="muted">{{ r.detail === '-' ? t.noReview : r.detail }}</p></ng-template>
        <div class="edu-actions"><button type="button" class="primary" (click)="closed.emit()">{{ t.finish }}</button></div>
      </ng-container>
    </ng-container>
  `,
})
export class QuizView implements OnInit, OnDestroy {
  @Input({ required: true }) courseId = 0;
  @Input({ required: true }) item!: CourseItem;
  @Input({ required: true }) drafts!: LocalDrafts;
  @Input() language: Lang = "de";
  @Input() look?: unknown;
  @Input() dark?: unknown;
  @Input() online = false;
  @Output() closed = new EventEmitter<void>();
  protected quiz?: EduQuiz;
  protected sequential = false;
  protected intro?: QuizIntro;
  protected run?: QuizRun;
  protected password = "";
  protected error = "";
  protected starting = false;
  protected moving = false;
  protected asking = false;
  protected draftFailed = false;
  protected readonly words = superWords;
  private page?: Document;
  /** Zuletzt gemeldete Eingaben; fängt auch ab, wo der Rahmen keine Ereignisse meldet. */
  private seen = "";
  private timer?: ReturnType<typeof setInterval>;
  private readonly gateway = inject(SCHOOL_GATEWAY);
  private readonly document = inject(DOCUMENT);
  private readonly changes = inject(ChangeDetectorRef);
  private readonly port: QuizPort = {
    read: (fn, params) => this.gateway.eduRead!(fn, params),
    write: (fn, params) => this.gateway.eduSend!(fn, params),
    now: () => Date.now(),
    later: (run, ms) => {
      const id = setTimeout(run, ms);
      return () => clearTimeout(id);
    },
    load: (key) => this.drafts.get(`quiz:${key}`),
    keep: (key, value) => {
      this.draftFailed = !this.drafts.set(`quiz:${key}`, value);
    },
    changed: () => this.changes.markForCheck(),
  };

  protected get t() {
    return labels[this.language];
  }
  ngOnInit(): void {
    void this.load();
    this.timer = setInterval(() => {
      if (!this.run || this.run.phase === "closed") return;
      this.poll();
      this.run.tick();
      this.changes.markForCheck();
    }, 1000);
  }
  ngOnDestroy(): void {
    this.poll();
    this.run?.close();
    clearInterval(this.timer);
  }
  protected wake(): void {
    if (this.document.visibilityState === "hidden") return;
    if (this.run) void this.run.resume();
    else if (!this.intro) void this.load();
  }

  protected async load(): Promise<void> {
    this.error = "";
    try {
      const [raw, intro] = await Promise.all([
        this.gateway.eduRead!("mod_quiz_get_quizzes_by_courses", { "courseids[0]": this.courseId }),
        quizIntro(this.port, this.item.instance),
      ]);
      this.quiz = quizzes(raw).find((quiz) => quiz.id === this.item.instance);
      const own = (raw as { quizzes?: { id?: unknown; navmethod?: unknown }[] } | null)?.quizzes?.find((quiz) => quiz?.id === this.item.instance);
      this.sequential = own?.navmethod === "sequential";
      this.intro = intro;
    } catch (error) {
      this.error = this.online ? failureText(error, this.language) : superWords[this.language].needsOnline;
    }
    this.changes.markForCheck();
  }

  protected async start(): Promise<void> {
    if (this.starting || !this.intro) return;
    this.starting = true;
    this.error = "";
    const run = new QuizRun(this.port, { quizId: this.item.instance, sequential: this.sequential, password: this.password });
    await run.start(this.intro.running);
    this.starting = false;
    this.password = "";
    // Ohne Versuch ging der Start selbst schief: im Startdialog bleiben und nachsehen, wo der Server steht.
    if (run.attempt) this.run = run;
    else {
      const notice = run.notice;
      const reason = notice === "refused" && run.detail ? run.detail : notice === "auth" ? this.t.notices.auth : superWords[this.language].offline;
      run.close();
      await this.load();
      this.error ||= reason;
    }
    this.changes.markForCheck();
  }

  // --- Seite
  private built?: { version: number; html: string };
  protected get pageHtml(): string {
    const { version, questions } = this.run!;
    if (this.built?.version !== version) {
      this.built = { version, html: sections(questions) };
      this.page = undefined;
    }
    return this.built!.html;
  }
  private reviewed?: { questions: QuizQuestion[]; html: string };
  protected get reviewHtml(): string {
    const questions = this.run!.review!.questions;
    if (this.reviewed?.questions !== questions) this.reviewed = { questions, html: sections(questions) };
    return this.reviewed!.html;
  }
  protected pageReady(doc: Document): void {
    const run = this.run;
    if (run?.phase !== "page") return;
    for (const section of doc.querySelectorAll('section[id^="slot-"]')) {
      if (!form.needsBrowser(section)) continue;
      const box = doc.createElement("p"), link = doc.createElement("a");
      box.className = "only-browser";
      link.href = `${EDU_SITE}/mod/quiz/attempt.php?attempt=${run.attempt}&cmid=${this.item.id}&page=${run.page}`;
      link.textContent = this.t.sameAttempt;
      box.append(`${this.t.onlyBrowser} `, link);
      section.replaceChildren(box);
    }
    if (run.restore) form.restore(doc, run.restore);
    const fields = form.collect(doc);
    this.page = doc;
    this.seen = JSON.stringify(fields);
    run.ready(fields);
    form.watch(doc, () => this.poll());
  }
  private poll(): void {
    if (!this.page || this.moving || this.run?.phase !== "page") return;
    const fields = form.collect(this.page), now = JSON.stringify(fields);
    if (now === this.seen) return;
    this.seen = now;
    this.run.input(fields);
  }
  /** `null`: zur Übersicht. */
  protected async go(page: number | null): Promise<void> {
    this.poll();
    this.moving = true;
    this.asking = false;
    await (page === null ? this.run!.overview() : this.run!.go(page));
    this.moving = false;
    this.changes.markForCheck();
  }
  protected useMine(mine: boolean): void {
    const fields = this.run!.takeMine();
    if (!mine || !fields || !this.page) return;
    form.restore(this.page, fields);
    this.poll();
  }

  protected get openCount(): number {
    return this.run!.summary.filter((row) => row.open).length;
  }
  protected async submit(): Promise<void> {
    await this.run!.submit();
    this.asking = false;
    this.changes.markForCheck();
  }
  protected browser(link?: string): void {
    if (link) openLink(this.gateway, this.document, link);
  }
  protected clock(ms: number): string {
    const s = Math.ceil(ms / 1000), two = (n: number) => String(n).padStart(2, "0");
    return s >= 3600 ? `${Math.floor(s / 3600)}:${two(Math.floor(s / 60) % 60)}:${two(s % 60)}` : `${Math.floor(s / 60)}:${two(s % 60)}`;
  }
  protected time(ms: number): string {
    return new Intl.DateTimeFormat(this.language, { timeStyle: "medium" }).format(ms);
  }
}

const sections = (questions: QuizQuestion[]) => questions.map((q) => `<section id="slot-${q.slot}">${q.html}</section>`).join("");
