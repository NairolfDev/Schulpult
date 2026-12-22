import { CommonModule } from "@angular/common";
import { Component, EventEmitter, Input, Output, booleanAttribute } from "@angular/core";
import type { Lesson } from "./gateway";
import { clockText, lessonKind, roomName, subjectTitle, teacherName } from "./lesson-info";
import { subjectVars, type Look } from "./looks";
import { dayRows, type DayRow } from "./now-state";
import { shellWords } from "./shell-words";

/** Stunden eines Tages in den drei Bauarten; Aussehen in looks.css. */
@Component({
  selector: "day-list",
  standalone: true,
  imports: [CommonModule],
  template: `
    <div class="dl" [attr.data-look]="look">
      <div *ngFor="let row of rows; let last = last" class="dl-row" [attr.data-state]="row.state" [class.off]="off(row.lessons[0])" [class.many]="row.lessons.length > 1" [style]="vars(row.lessons[0])" [style.--length]="row.length">
        <button
          *ngFor="let lesson of row.lessons"
          type="button"
          class="dl-item"
          [class.past]="dim && row.state === 'past'"
          [class.off]="off(lesson)"
          [style]="vars(lesson)"
          (click)="opened.emit(lesson)"
        >
          <time>{{ time(lesson.startTime) }}<small *ngIf="detailed">{{ time(lesson.endTime) }}</small></time>
          <i class="dl-spine" aria-hidden="true"></i>
          <span class="dl-text">
            <strong>{{ title(lesson) }}</strong>
            <small>{{ where(lesson) }}</small>
          </span>
          <span *ngIf="word(lesson, row) as text" class="dl-word" [attr.data-kind]="kind(lesson)">{{ text }}</span>
        </button>
        <p *ngIf="look === 'linie' && row.marker !== null" class="dl-here" [style.--at]="row.marker">
          <i aria-hidden="true"></i><span>{{ u.youAreHere(clock) }}</span>
        </p>
      </div>
      <p *ngIf="look === 'linie' && end" class="dl-end"><i aria-hidden="true"></i>{{ u.schoolEnd(end) }}</p>
    </div>
  `,
})
export class DayList {
  @Input({ required: true }) look!: Look;
  @Input({ required: true }) dark!: boolean;
  @Input({ required: true }) language!: "de" | "en";
  @Input({ required: true }) now!: Date;
  @Input() lessons: Lesson[] = [];
  @Input() colors: Record<string, string> = {};
  @Input({ transform: booleanAttribute }) longNames = false;
  /** Auch das Ende jeder Stunde zeigen. */
  @Input({ transform: booleanAttribute }) detailed = false;
  @Input({ transform: booleanAttribute }) dim = true;
  @Output() readonly opened = new EventEmitter<Lesson>();

  readonly time = clockText;
  readonly title = subjectTitle;
  readonly kind = lessonKind;
  get u() {
    return shellWords[this.language];
  }
  get rows(): DayRow[] {
    return dayRows(this.lessons, this.now);
  }
  get clock(): string {
    return clockText(this.now.getHours() * 100 + this.now.getMinutes());
  }
  /** Ende der letzten Stunde, die stattfindet. */
  get end(): string {
    const ends = this.lessons.filter((l) => !this.off(l)).map((l) => l.endTime);
    return ends.length ? clockText(Math.max(...ends)) : "";
  }
  off(lesson: Lesson): boolean {
    return lesson.code === "cancelled";
  }
  vars(lesson: Lesson): Record<string, string> {
    const subject = lesson.subjects[0]?.name ?? "";
    return subjectVars(this.look, this.dark, subject, this.colors[subject.toUpperCase()]);
  }
  where(lesson: Lesson): string {
    return [roomName(lesson), teacherName(lesson, this.longNames)].filter(Boolean).join(", ");
  }
  /** Status immer als Wort; ohne Status heißt die laufende Stunde „jetzt“. */
  word(lesson: Lesson, row: DayRow): string {
    return this.u.kindWord[lessonKind(lesson)] || (row.state === "now" && this.look !== "linie" ? this.u.nowShort : "");
  }
}
