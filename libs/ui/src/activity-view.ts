import { CommonModule } from "@angular/common";
import { ChangeDetectionStrategy, ChangeDetectorRef, Component, Input, OnChanges, SimpleChanges, inject, DOCUMENT } from "@angular/core";
import { FormsModule } from "@angular/forms";
import { AskBox } from "./ask-box";
import type { Live, LiveData, Resource } from "./cached-gateway";
import { callFailure } from "./calls";
import type { CourseItem } from "./edu-course";
import { ForeignHtml } from "./foreign-html";
import { SCHOOL_GATEWAY, type EduMaterial } from "./gateway";
import { openLink } from "./open-link";
import type { ActivityPage, ChoiceState, EduExtras } from "./super-resources";
import { failureText, superWords, type Lang } from "./super-words";

const labels = {
  de: {
    chapter: "Kapitel",
    previous: "Vorheriges Kapitel",
    next: "Nächstes Kapitel",
    vote: "Abstimmen",
    ask: (name: string, option: string) => `Bei „${name}“ für „${option}“ stimmen?`,
    voted: "Deine Stimme ist gezählt.",
    fixed: "Du hast schon abgestimmt.",
    full: "nicht wählbar",
    results: "Ergebnis",
    votes: (n: number) => (n === 1 ? "1 Stimme" : `${n} Stimmen`),
    feedback: "Diese Rückmeldung füllst du im Browser aus. Das wird gefragt:",
    feedbackNone: "Diese Rückmeldung ist gerade nicht offen oder hat keine Fragen.",
    saved: (at: string) => `Gespeicherter Stand von ${at}`,
  },
  en: {
    chapter: "Chapter",
    previous: "Previous chapter",
    next: "Next chapter",
    vote: "Vote",
    ask: (name: string, option: string) => `Vote for “${option}” in “${name}”?`,
    voted: "Your vote has been counted.",
    fixed: "You have already voted.",
    full: "not available",
    results: "Result",
    votes: (n: number) => (n === 1 ? "1 vote" : `${n} votes`),
    feedback: "You fill in this feedback in the browser. It asks:",
    feedbackNone: "This feedback is not open right now or has no questions.",
    saved: (at: string) => `Saved copy from ${at}`,
  },
};

/** Seite, Buch, Glossar, Wiki, Umfrage und Feedback eines Kurses. */
@Component({
  selector: "activity-view",
  standalone: true,
  // Die Datenschicht meldet Neues an die Hülle; diese Ansicht muss dann mitgeprüft werden.
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [CommonModule, FormsModule, AskBox, ForeignHtml],
  styleUrl: "./parts.css",
  styles: `
    :host { display: grid; gap: 14px; }
    .chapters { display: flex; flex-wrap: wrap; align-items: end; gap: 10px; }
    .chapters label { display: grid; gap: 6px; flex: 1 1 220px; color: var(--muted); font-size: 0.8125rem; font-weight: 600; }
    fieldset { display: grid; gap: 4px; margin: 0; padding: 0; border: 0; }
    .option { display: flex; align-items: center; gap: 12px; min-height: 44px; cursor: pointer; }
    .option input { width: 20px; height: 20px; margin: 0; flex: none; accent-color: var(--accent); }
    .option span { flex: 1; min-width: 0; overflow-wrap: anywhere; }
    .result { display: grid; grid-template-columns: 1fr auto; gap: 4px 12px; font-size: 0.875rem; }
    .result i { grid-column: 1 / -1; height: 8px; border-radius: var(--r-control); background: var(--soft); overflow: hidden; }
    .result i::before { content: ""; display: block; height: 100%; width: var(--part); background: var(--accent); }
  `,
  template: `
    <p *ngIf="live.state === 'firstLoad'" class="muted" role="status">{{ words[language].loading }}</p>
    <p *ngIf="live.state === 'forbidden'" class="muted" role="status">{{ words[language].denied }}</p>
    <p *ngIf="live.state === 'failed'" class="alert" role="alert">
      {{ live.failure === 'auth' ? words[language].needsOnline : words[language].offline }}
      <button type="button" class="text-button" (click)="live.retry()">{{ words[language].retry }}</button>
    </p>
    <p *ngIf="live.value && (live.failure || !online)" class="muted" role="status">
      {{ t.saved(when(live.at)) }}
      <button *ngIf="online" type="button" class="text-button" (click)="live.retry()">{{ words[language].retry }}</button>
    </p>

    <div *ngIf="item.opens === 'book' && item.chapters?.length" class="chapters">
      <label>{{ t.chapter }}
        <select [ngModel]="chapter" (ngModelChange)="turn($event)">
          <option *ngFor="let c of item.chapters; let i = index" [ngValue]="i">{{ c.title }}</option>
        </select>
      </label>
      <button type="button" class="secondary" [disabled]="chapter === 0" (click)="turn(chapter - 1)">{{ t.previous }}</button>
      <button type="button" class="secondary" [disabled]="chapter >= item.chapters!.length - 1" (click)="turn(chapter + 1)">{{ t.next }}</button>
    </div>
    <p *ngIf="item.opens === 'book' && !item.chapters?.length" class="muted">{{ words[language].empty }}</p>

    <ng-container *ngIf="page as shown">
      <p *ngIf="item.opens === 'feedback'" class="muted">{{ shown.html ? t.feedback : t.feedbackNone }}</p>
      <p *ngIf="item.opens !== 'feedback' && !shown.html" class="muted">{{ words[language].empty }}</p>
      <foreign-html *ngIf="shown.html" [html]="shown.html" [label]="item.title" [language]="language" [look]="look" [dark]="dark" [localImage]="localImage" />
    </ng-container>

    <ng-container *ngIf="choice as state">
      <fieldset [disabled]="busy || !online || (given.length > 0 && !state.changeable)">
        <label *ngFor="let option of state.options" class="option">
          <input [type]="state.multiple ? 'checkbox' : 'radio'" name="choice" [value]="option.id" [checked]="picked.includes(option.id)" [disabled]="!option.open && !option.checked" (change)="pick(option.id, $any($event.target).checked)" />
          <span>{{ option.text }}<small *ngIf="!option.open && !option.checked" class="muted"> · {{ t.full }}</small></span>
        </label>
      </fieldset>
      <ask-box *ngIf="asking" [language]="language" [action]="t.vote" [busy]="busy" (yes)="vote()" (no)="asking = false">{{ t.ask(item.title, pickedText) }}</ask-box>
      <p *ngIf="given.length && !state.changeable" class="muted">{{ t.fixed }}</p>
      <div *ngIf="!asking && (!given.length || state.changeable)" class="edu-actions">
        <button type="button" class="primary" [disabled]="!online || busy || !picked.length || picked.join() === given.join()" (click)="asking = true">{{ t.vote }}</button>
      </div>
      <p *ngIf="message" [class]="failed ? 'alert' : 'notice'" [attr.role]="failed ? 'alert' : 'status'">{{ message }}</p>
      <div *ngIf="state.results.length" class="edu-stack">
        <h3 class="edu-section-title">{{ t.results }}</h3>
        <div *ngFor="let row of state.results" class="edu-row result">
          <span>{{ row.text }}</span><span>{{ t.votes(row.count) }}</span>
          <i aria-hidden="true" [style.--part]="share(state, row.count)"></i>
        </div>
      </div>
    </ng-container>

    <div class="edu-actions" *ngIf="item.link">
      <button type="button" [class]="item.opens === 'feedback' ? 'primary' : 'secondary'" (click)="browser()">{{ words[language].openBrowser }} ↗</button>
    </div>
  `,
})
export class ActivityView implements OnChanges {
  @Input({ required: true }) courseId = 0;
  @Input({ required: true }) item!: CourseItem;
  @Input({ required: true }) data!: LiveData;
  @Input({ required: true }) resources!: EduExtras;
  /** Dateien des Kurses, für Bilder in Büchern. */
  @Input() files: EduMaterial[] = [];
  @Input() language: Lang = "de";
  @Input() look?: unknown;
  @Input() dark?: unknown;
  @Input() online = false;
  protected chapter = 0;
  protected picked: number[] = [];
  protected asking = false;
  protected busy = false;
  protected failed = false;
  protected message = "";
  protected readonly words = superWords;
  private readonly gateway = inject(SCHOOL_GATEWAY);
  private readonly document = inject(DOCUMENT);
  private readonly changes = inject(ChangeDetectorRef);

  protected get t() {
    return labels[this.language];
  }
  private get resource() {
    const { item } = this;
    if (item.opens === "choice") return this.resources.choice(this.courseId, item);
    if (item.opens !== "book") return this.resources.activity(this.courseId, item);
    const chapter = item.chapters?.[this.chapter];
    return chapter && this.resources.chapter(this.courseId, item.id, chapter.index);
  }
  protected get live(): Live<ActivityPage | ChoiceState> {
    return this.data.live(this.resource?.key ?? "activity:none");
  }
  protected get page(): ActivityPage | undefined {
    return this.item.opens === "choice" ? undefined : (this.live.value as ActivityPage | undefined);
  }
  protected get choice(): ChoiceState | undefined {
    return this.item.opens === "choice" ? (this.live.value as ChoiceState | undefined) : undefined;
  }
  protected get given(): number[] {
    return this.choice?.options.filter((option) => option.checked).map((option) => option.id) ?? [];
  }
  protected get pickedText(): string {
    return this.choice?.options.filter((option) => this.picked.includes(option.id)).map((option) => option.text).join(", ") ?? "";
  }

  ngOnChanges(changed: SimpleChanges): void {
    if (changed["item"] && changed["item"].previousValue?.id !== this.item.id) {
      this.chapter = 0;
      this.asking = false;
      this.message = "";
      void this.load().then(() => {
        this.picked = this.given;
        this.changes.markForCheck();
      });
    } else if (changed["online"] && this.online) void this.load();
  }
  private async load(afterWrite = false): Promise<void> {
    const resource = this.resource as Resource<unknown> | undefined;
    if (resource) await this.data.show(resource, { afterWrite });
  }
  protected turn(chapter: number): void {
    this.chapter = chapter;
    void this.load();
  }
  protected localImage = async (name: string): Promise<Uint8Array> => {
    const wanted = decodeURIComponent(name.split("/").at(-1) ?? "");
    const file = this.files.find((f) => f.moduleId === this.item.id && f.name === wanted);
    if (!file || !this.gateway.eduFile) throw new Error("input");
    return this.gateway.eduFile(this.courseId, file.moduleId, file.index);
  };
  protected pick(id: number, on: boolean): void {
    const rest = this.choice?.multiple ? this.picked.filter((other) => other !== id) : [];
    this.picked = (on ? [...rest, id] : rest).sort((a, b) => a - b);
    this.asking = false;
    this.message = "";
  }
  protected async vote(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.message = "";
    try {
      await this.gateway.eduSend!("mod_choice_submit_choice_response", { choiceid: this.item.instance, ...Object.fromEntries(this.picked.map((id, i) => [`responses[${i}]`, id])) });
      this.failed = false;
      this.message = this.t.voted;
    } catch (error) {
      this.failed = true;
      this.message = failureText(error, this.language);
      if (callFailure(error).kind !== "uncertain") return;
    } finally {
      this.busy = this.asking = false;
      this.changes.markForCheck();
    }
    await this.load(true);
    if (this.given.length || !this.failed) this.picked = this.given;
    this.changes.markForCheck();
  }
  protected share(state: ChoiceState, count: number): string {
    return `${(100 * count) / Math.max(1, ...state.results.map((row) => row.count))}%`;
  }
  protected when(at?: number): string {
    return at ? new Intl.DateTimeFormat(this.language, { dateStyle: "short", timeStyle: "short" }).format(at) : "";
  }
  protected browser(): void {
    if (this.item.link) openLink(this.gateway, this.document, this.item.link);
  }
}
