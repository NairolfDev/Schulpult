import { CommonModule } from "@angular/common";
import { Component, Input, booleanAttribute } from "@angular/core";
import type { Lesson } from "./gateway";
import { clockText, dateStamp, roomName, subjectCode, subjectTitle, teacherName } from "./lesson-info";
import { pastFill, subjectPair, subjectVars, type Look } from "./looks";
import { nowState, type NowState } from "./now-state";
import { shellWords } from "./shell-words";

const minutes = (hhmm: number) => Math.floor(hhmm / 100) * 60 + (hhmm % 100);

/** „Jetzt“ in den drei Bauarten; Aussehen in looks.css. Inhalt (z. B. der Kopf von Start) steht in derselben Fläche. */
@Component({
  selector: "now-block",
  standalone: true,
  imports: [CommonModule],
  template: `
    <section class="now" [attr.data-look]="look" [attr.data-kind]="state.kind" [class.joined]="joined" [style]="vars" [attr.aria-label]="u.now">
      <i *ngIf="look === 'block' && running" class="now-elapsed" [style.width.%]="share" aria-hidden="true"></i>
      <ng-content></ng-content>
      <ng-container *ngIf="loaded" [ngSwitch]="look">
        <div *ngSwitchCase="'linie'" class="now-line-body">
          <h2 class="now-big">{{ state.kind === 'free' ? u.free : u.minutesBig(state.minutes) }}</h2>
          <p class="now-sub">{{ line }}</p>
          <p *ngIf="alone && running as lesson" class="now-sub">{{ u.now }}: {{ title(lesson) }}{{ room(lesson) ? ', ' + room(lesson) : '' }}</p>
        </div>
        <div *ngSwitchCase="'heft'" class="book">
          <div class="book-label">
            <h2>{{ running ? title(running) : u.free }}</h2>
            <dl *ngIf="labelRows.length">
              <ng-container *ngFor="let row of labelRows"><dt>{{ row[0] }}</dt><dd>{{ row[1] }}</dd></ng-container>
            </dl>
          </div>
          <p *ngIf="state.kind !== 'free'" class="book-left">{{ u.minutesStill(state.minutes) }}</p>
          <div *ngIf="running" class="ruler" role="img" [attr.aria-label]="u.rulerLabel(length - left, length)">
            <i class="ruler-past" [style.width.%]="share"></i>
            <svg class="ruler-ticks" [attr.viewBox]="'0 0 ' + length + ' 18'" preserveAspectRatio="none" aria-hidden="true"><path [attr.d]="ticks" vector-effect="non-scaling-stroke" /></svg>
            <span *ngFor="let at of rulerNumbers" class="ruler-number" [style.left.%]="(at / length) * 100" [class.first]="at === 0" [class.last]="at === length">{{ at }}</span>
            <i class="ruler-now" [style.left.%]="share"></i>
          </div>
        </div>
        <div *ngSwitchCase="'block'" class="now-block-body">
          <p class="now-code" [style.--chars]="code.length" [attr.aria-hidden]="running ? true : null">{{ code }}</p>
          <h2>{{ running ? title(running) : state.next ? nextText : u.free }}</h2>
          <p *ngIf="running && u.roomWith(room(running), teacher(running)) as where" class="now-where">{{ where }}</p>
          <div *ngIf="state.kind !== 'free'" class="now-foot">
            <b>{{ u.minutesLeft(state.minutes) }}</b><span>{{ u.untilTime(endTime) }}</span>
          </div>
        </div>
      </ng-container>
    </section>
  `,
})
export class NowBlock {
  @Input({ required: true }) look!: Look;
  @Input({ required: true }) dark!: boolean;
  @Input({ required: true }) language!: "de" | "en";
  @Input({ required: true }) now!: Date;
  /** Heute und die folgenden Tage. */
  @Input() lessons: Lesson[] = [];
  /** Noch nie geladen: weder „Frei“ noch eine Zahl behaupten. */
  @Input({ transform: booleanAttribute }) loaded = true;
  /** Eigene Fachfarben nach Kürzel. */
  @Input() colors: Record<string, string> = {};
  @Input({ transform: booleanAttribute }) longNames = false;
  /** Bildet mit dem Kopf eine Fläche über die volle Breite. */
  @Input({ transform: booleanAttribute }) joined = false;
  /** Ohne Tagesliste daneben nennt auch der Linienplan die laufende Stunde. */
  @Input({ transform: booleanAttribute }) alone = false;

  readonly title = subjectTitle;
  readonly room = roomName;
  get u() {
    return shellWords[this.language];
  }
  get state(): NowState {
    return nowState(this.lessons, this.now);
  }
  get running(): Lesson | undefined {
    return this.state.kind === "lesson" ? this.state.lesson : undefined;
  }
  teacher(lesson: Lesson): string {
    return teacherName(lesson, this.longNames);
  }
  get vars(): Record<string, string> {
    const lesson = this.running;
    if (!lesson) return { "--fill": "var(--now)", "--on-fill": "var(--on-now)" };
    const subject = lesson.subjects[0]?.name ?? "";
    if (!subject) return { "--fill": "var(--now)", "--on-fill": "var(--on-now)", "--past-fill": "var(--now)" };
    const custom = this.colors[subject.toUpperCase()];
    return { ...subjectVars(this.look, this.dark, subject, custom), "--past-fill": pastFill(subjectPair(this.look, this.dark, subject, custom)) };
  }
  get code(): string {
    return this.running ? subjectCode(this.running) : this.u.free;
  }
  /** „Morgen, 08:00: Mathematik in Raum 112“; am selben Tag nur die Uhrzeit. */
  private when(lesson: Lesson): string {
    const time = clockText(lesson.startTime);
    if (lesson.date === dateStamp(this.now)) return time;
    const day = new Date(Math.floor(lesson.date / 10000), (Math.floor(lesson.date / 100) % 100) - 1, lesson.date % 100);
    const near = lesson.date <= dateStamp(new Date(this.now.getFullYear(), this.now.getMonth(), this.now.getDate() + 6));
    const text = new Intl.DateTimeFormat(this.language === "de" ? "de-AT" : "en-GB", near ? { weekday: "long" } : { weekday: "short", day: "numeric", month: "long" }).format(day);
    return `${text}, ${time}`;
  }
  get nextText(): string {
    const next = this.state.next;
    return next ? this.u.nextOn(this.when(next), subjectTitle(next), roomName(next)) : "";
  }
  get line(): string {
    const { state, u } = this;
    const next = state.next;
    if (state.kind === "free") return this.nextText;
    if (!next) return u.untilEnd;
    const words = state.kind === "wait" ? u.freeUntil : next.startTime === state.lesson.endTime ? u.until : u.untilBreak;
    return words(subjectTitle(next), roomName(next));
  }
  get endTime(): string {
    const state = this.state;
    return state.kind === "lesson" ? clockText(state.lesson.endTime) : state.next ? clockText(state.next.startTime) : "";
  }
  get labelRows(): [string, string][] {
    const { state, u } = this;
    const shown = this.running ?? state.next;
    if (!shown) return [];
    const rows: [string, string][] = this.running ? [] : [[u.subject, subjectTitle(shown)], [u.begin, this.when(shown)]];
    if (roomName(shown)) rows.push([u.room, roomName(shown)]);
    if (this.running && this.teacher(shown)) rows.push([u.with, this.teacher(shown)]);
    return rows;
  }

  // --- Lineal: 0 bis Stundenlänge
  get share(): number {
    return this.state.kind === "lesson" ? this.state.progress * 100 : 0;
  }
  get left(): number {
    return this.state.kind === "lesson" ? this.state.minutes : 0;
  }
  get length(): number {
    return this.running ? minutes(this.running.endTime) - minutes(this.running.startTime) : 0;
  }
  private get rulerStep(): number {
    return this.length <= 60 ? 10 : this.length <= 120 ? 20 : 60;
  }
  get rulerNumbers(): number[] {
    return Array.from({ length: Math.floor(this.length / this.rulerStep) + 1 }, (_, i) => i * this.rulerStep);
  }
  get ticks(): string {
    const every = this.rulerStep / 10;
    return Array.from({ length: Math.floor(this.length / every) + 1 }, (_, i) => `M${i * every} 0V${i % 10 === 0 ? 18 : i % 5 === 0 ? 13 : 8}`).join("");
  }
}
