import { CommonModule } from "@angular/common";
import { Component, EventEmitter, Input, Output, booleanAttribute } from "@angular/core";
import type { Lesson } from "./gateway";
import { clockText, dateStamp, lessonKind, roomName, subjectCode, subjectTitle, teacherName } from "./lesson-info";
import { subjectVars, type Look } from "./looks";
import { weekColumns } from "./now-state";
import { lessonProgress, type GridLayout, type GridLesson } from "./shell-model";
import { shellWords } from "./shell-words";

const minutes = (hhmm: number) => Math.floor(hhmm / 100) * 60 + (hhmm % 100);

/**
 * Reicht die Breite für alle Stunden nebeneinander? Mindestens 44 je Spur bei normaler Schrift.
 * ponytail: aus der Fensterbreite gerechnet, ein ResizeObserver wäre genauer.
 */
export function weekFits(grid: GridLayout, legend = false): boolean {
  const root = document.documentElement;
  const rem = parseFloat(getComputedStyle(root).fontSize) || 16;
  const wide = root.clientWidth >= 840;
  const beside = wide ? 244 + 64 + (legend && root.clientWidth >= 1100 ? 336 : 0) : root.dataset["look"] === "heft" ? 58 : 32;
  const lanes = weekColumns(grid.columns).reduce((sum, parts) => sum + parts, 0);
  return root.clientWidth - beside - rem * (wide ? 3.5 : 2.75) >= lanes * 2.75 * rem;
}

/** Wochenraster mit den drei Arten von Stundenkacheln; Aussehen in looks.css. */
@Component({
  selector: "week-grid",
  standalone: true,
  imports: [CommonModule],
  template: `
    <div class="wk" [attr.data-look]="look" [style.--cols]="template" [style.--rows]="grid.slots.length">
      <div class="wk-head">
        <span></span>
        <div *ngFor="let day of days" class="wk-day" [class.today]="isToday(day)" [attr.aria-current]="isToday(day) ? 'date' : null">
          <b>{{ dayName(day) }}</b> <span>{{ day.getDate() }}.<ng-container *ngIf="withMonth">{{ day.getMonth() + 1 }}.</ng-container></span>
        </div>
      </div>
      <div class="wk-body">
        <ng-container *ngFor="let slot of grid.slots; let r = index">
          <i class="wk-rule" [style.grid-row]="r + 1" aria-hidden="true"></i>
          <span class="wk-time" [style.grid-row]="r + 1">{{ time(slot) }}</span>
        </ng-container>
        <ng-container *ngFor="let column of grid.columns; let d = index">
          <button
            *ngFor="let item of column"
            type="button"
            class="tile"
            [attr.data-kind]="kind(item.lesson)"
            [class.off]="item.lesson.code === 'cancelled'"
            [class.past]="dim && isPast(item.lesson)"
            [class.current]="progress(item.lesson) !== null && item.lesson.code !== 'cancelled'"
            [class.ends]="ends(item, column)"
            [style]="vars(item.lesson)"
            [style.grid-row]="item.row + ' / span ' + item.span"
            [style.grid-column]="d + 2"
            [style.width.%]="item.lanes ? 100 / item.lanes : null"
            [style.margin-left.%]="item.lanes ? (item.lane! * 100) / item.lanes : null"
            [attr.aria-label]="label(item.lesson)"
            (click)="opened.emit(item.lesson)"
          >
            <i class="t-line" aria-hidden="true"></i><i class="t-stop" aria-hidden="true"></i>
            <span class="t-text">
              <b class="t-sub">{{ code(item.lesson) }}</b>
              <span *ngIf="place(item.lesson) as text" class="t-room">{{ text }}</span>
              <span *ngIf="teacher(item.lesson) as text" class="t-teacher">{{ text }}</span>
            </span>
            <span *ngIf="note(item.lesson) as text" class="t-note">{{ text }}</span>
            <i *ngIf="progress(item.lesson) as p" class="t-now" [style.top.%]="p * 100" aria-hidden="true"></i>
          </button>
        </ng-container>
        <ng-container *ngFor="let day of days; let d = index">
          <div *ngIf="between(day) as at" class="wk-between" [style.grid-row]="at.row" [style.grid-column]="d + 2" aria-hidden="true"><i class="t-now" [style.top.%]="at.pct"></i></div>
        </ng-container>
      </div>
    </div>
  `,
})
export class WeekGrid {
  @Input({ required: true }) look!: Look;
  @Input({ required: true }) dark!: boolean;
  @Input({ required: true }) language!: "de" | "en";
  @Input({ required: true }) now!: Date;
  @Input({ required: true }) days: Date[] = [];
  @Input({ required: true }) grid!: GridLayout;
  @Input() colors: Record<string, string> = {};
  @Input({ transform: booleanAttribute }) longNames = false;
  @Input({ transform: booleanAttribute }) dim = true;
  /** Im Plan eines Raums sagt die Klasse mehr als der Raum. */
  @Input({ transform: booleanAttribute }) showClass = false;
  @Output() readonly opened = new EventEmitter<Lesson>();

  readonly time = clockText;
  readonly code = subjectCode;
  readonly kind = lessonKind;
  get u() {
    return shellWords[this.language];
  }
  get template(): string {
    return weekColumns(this.grid.columns).map((parts) => `minmax(0, ${parts}fr)`).join(" ");
  }
  /** Zwei Monate in einer Woche: dann gehört der Monat dazu. */
  get withMonth(): boolean {
    return this.days.length > 0 && this.days[0].getMonth() !== this.days[this.days.length - 1].getMonth();
  }
  dayName(day: Date): string {
    return new Intl.DateTimeFormat(this.language === "de" ? "de-AT" : "en-GB", { weekday: "short" }).format(day);
  }
  isToday(day: Date): boolean {
    return dateStamp(day) === dateStamp(this.now);
  }
  isPast(lesson: Lesson): boolean {
    const today = dateStamp(this.now);
    return lesson.date < today || (lesson.date === today && lesson.endTime <= this.now.getHours() * 100 + this.now.getMinutes());
  }
  progress(lesson: Lesson): number | null {
    return lessonProgress(lesson, dateStamp(this.now), this.now);
  }
  /** Linienplan: folgt keine Stunde direkt, endet die Linie vor dem nächsten Halt. */
  ends(item: GridLesson, column: GridLesson[]): boolean {
    return !column.some((other) => other.row === item.row + item.span);
  }
  vars(lesson: Lesson): Record<string, string> {
    const subject = lesson.subjects[0]?.name ?? "";
    return subjectVars(this.look, this.dark, subject, this.colors[subject.toUpperCase()]);
  }
  place(lesson: Lesson): string {
    return this.showClass ? (lesson.classes?.[0]?.name ?? "") : roomName(lesson);
  }
  teacher(lesson: Lesson): string {
    return teacherName(lesson, this.longNames);
  }
  note(lesson: Lesson): string {
    return this.u.kindShort[lessonKind(lesson)] || (this.look === "linie" && this.progress(lesson) !== null ? this.u.nowShort : "");
  }
  label(lesson: Lesson): string {
    const running = this.progress(lesson) !== null ? this.u.nowShort : "";
    return [subjectTitle(lesson), `${clockText(lesson.startTime)}–${clockText(lesson.endTime)}`, this.place(lesson), this.teacher(lesson), this.u.kindWord[lessonKind(lesson)], running].filter(Boolean).join(", ");
  }
  /** Aktuelle Uhrzeit auch zwischen den Stunden von heute. */
  between(day: Date): { row: number; pct: number } | null {
    const { slots } = this.grid;
    if (!this.isToday(day) || !slots.length) return null;
    if (this.grid.columns.flat().some((item) => this.progress(item.lesson) !== null)) return null;
    const at = this.now.getHours() * 60 + this.now.getMinutes();
    for (let i = 0; i < slots.length; i++) {
      const start = minutes(slots[i]);
      const next = i + 1 < slots.length ? minutes(slots[i + 1]) : start + 50;
      if (at >= start && at < next) return { row: i + 1, pct: ((at - start) / Math.max(1, next - start)) * 100 };
    }
    return null;
  }
}
