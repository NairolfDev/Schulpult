import { CommonModule } from "@angular/common";
import { Component, EventEmitter, Input, OnChanges, Output } from "@angular/core";
import { FormsModule } from "@angular/forms";
import type { PlannerData } from "./gateway.ts";
import {
  answerPrompt,
  notReturned,
  pendingPrompts,
  skipEntry,
} from "./grade-import.ts";
import type { GradePrompt, PromptLesson } from "./grade-import.ts";
import type { Grade } from "./personal-workspace.ts";
import { PersonalWorkspace } from "./personal-workspace.ts";
import {
  classbookFor,
  hasPlan,
  parseClassbook,
  parseExams,
  planTodos,
  splitExams,
} from "./study-plan.ts";
import type { ClassbookEntry, Exam } from "./study-plan.ts";

const labels = {
  de: {
    exams: "Prüfungen und Lernplan",
    loading: "Daten werden geladen …",
    unavailable: "Prüfungen sind für diese Schule nicht freigegeben.",
    none: "Keine kommenden Prüfungen.",
    plan: "Lernplan erstellen",
    planned: "Lernplan vorhanden",
    classbook: "Klassenbuch",
    past: "Vergangene Prüfungen",
    questions: "Fragen zu Prüfungen",
    estimate: "Wie schätzt du die Note ein?",
    result: "Wie ist die Note ausgefallen?",
    grade: "Note (1–5)",
    percent: "Prozent",
    save: "Speichern",
    notReturned: "Noch nicht zurück",
    skip: "Überspringen",
    invalid: "Bitte gib eine Note von 1 bis 5 oder Prozent von 0 bis 100 an.",
    imported: (n: number) => `${n} Noten oder Prüfungen aus WebUntis übernommen.`,
    rooms: "Raum",
  },
  en: {
    exams: "Exams and study plan",
    loading: "Loading data …",
    unavailable: "Exams are not available for this school.",
    none: "No upcoming exams.",
    plan: "Create study plan",
    planned: "Study plan exists",
    classbook: "Class book",
    past: "Past exams",
    questions: "Exam questions",
    estimate: "What grade do you expect?",
    result: "What grade did you get?",
    grade: "Grade (1–5)",
    percent: "Percent",
    save: "Save",
    notReturned: "Not returned yet",
    skip: "Skip",
    invalid: "Enter a grade from 1 to 5 or a percentage from 0 to 100.",
    imported: (n: number) => `${n} grades or exams imported from WebUntis.`,
    rooms: "Room",
  },
};

const pad = (n: number) => String(n).padStart(2, "0");
const localDay = (d: Date) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;

@Component({
  selector: "exam-planner",
  imports: [CommonModule, FormsModule],
  template: `
    <section class="card" [attr.aria-label]="text.exams">
      <h2>{{ text.exams }}</h2>
      <p *ngIf="loading">{{ text.loading }}</p>
      <p *ngIf="!loading && data && data.exams === null">{{ text.unavailable }}</p>
      <p *ngIf="importedCount" role="status">{{ text.imported(importedCount) }}</p>
      <p *ngIf="invalid" role="alert">{{ text.invalid }}</p>

      <div *ngIf="prompts.length" class="prompts-wrap">
        <h3>{{ text.questions }}</h3>
        <form *ngFor="let p of prompts; trackBy: trackPrompt" (ngSubmit)="answer(p)" class="row">
          <div class="row-head">
            <strong>{{ p.entry.subject }} · {{ p.entry.title }}</strong>
            <span class="muted">{{ p.isResult ? text.result : text.estimate }}</span>
          </div>
          <div class="row-controls">
            <input type="number" min="1" max="5" step="0.25" [attr.aria-label]="text.grade" [placeholder]="text.grade" [name]="'g' + p.entry.id" [(ngModel)]="answers[p.entry.id + ':g']" />
            <input type="number" min="0" max="100" step="1" [attr.aria-label]="text.percent" [placeholder]="text.percent" [name]="'p' + p.entry.id" [(ngModel)]="answers[p.entry.id + ':p']" />
            <button type="submit" class="primary">{{ text.save }}</button>
            <button *ngIf="p.isResult" type="button" (click)="later(p)">{{ text.notReturned }}</button>
            <button type="button" (click)="skip(p)">{{ text.skip }}</button>
          </div>
        </form>
      </div>

      <p *ngIf="!loading && data && data.exams !== null && !upcoming.length" class="empty-inline">{{ text.none }}</p>
      <ul class="list" *ngIf="upcoming.length">
        <li *ngFor="let exam of upcoming; trackBy: trackExam" class="exam-row">
          <div class="exam-main">
            <div class="exam-info">
              <strong>{{ exam.title }}</strong>
              <div class="exam-meta">
                <span class="date-pill">{{ show(exam.date) }}</span>
                <span *ngIf="exam.rooms" class="muted">{{ text.rooms }} {{ exam.rooms }}</span>
              </div>
              <div *ngIf="exam.text" class="exam-text">{{ exam.text }}</div>
            </div>
            <button type="button" [class.primary]="!planned(exam)" [disabled]="planned(exam)" (click)="createPlan(exam)">
              {{ planned(exam) ? text.planned : text.plan }}
            </button>
          </div>
          <div *ngIf="bookByExam.get(examKey(exam))?.length" class="classbook-box">
            <em>{{ text.classbook }}</em>
            <ul>
              <li *ngFor="let entry of bookByExam.get(examKey(exam))">
                {{ show(entry.date) }} · {{ entry.category }} {{ entry.text }}
              </li>
            </ul>
          </div>
        </li>
      </ul>
      <details *ngIf="past.length">
        <summary>{{ text.past }} ({{ past.length }})</summary>
        <ul class="list past-list">
          <li *ngFor="let exam of past; trackBy: trackExam" class="exam-row">
            <strong>{{ exam.title }}</strong>
            <span class="date-pill">{{ show(exam.date) }}</span>
          </li>
        </ul>
      </details>
    </section>
  `,
  styles: `
    :host { display: block; color: var(--ink); margin-bottom: 14px; }
    * { box-sizing: border-box; }
    .card { background: var(--panel); border: 1px solid var(--line); border-radius: var(--r-card); padding: 20px; }
    h2 { margin: 0 0 12px; font-size: 1.125rem; font-weight: var(--w-strong); }
    h3 { margin: 14px 0 8px; font-size: 0.875rem; font-weight: var(--w-strong); color: var(--muted); text-transform: uppercase; letter-spacing: 0.05em; }
    .muted { color: var(--muted); font-size: 0.8125rem; }
    .empty-inline { color: var(--muted); font-size: 0.875rem; margin: 6px 0 2px; }
    .row { display: flex; flex-direction: column; gap: 10px; margin-block: 10px; padding: 14px 16px; border-radius: var(--r-control); background: var(--soft); border: 1px solid var(--line); }
    .row-head { display: flex; flex-wrap: wrap; align-items: baseline; justify-content: space-between; gap: 6px 12px; }
    .row-controls { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; }
    .list { list-style: none; padding: 0; margin: 8px 0 0; display: flex; flex-direction: column; }
    .exam-row { padding: 12px 0; border-top: 1px solid var(--line); display: flex; flex-direction: column; gap: 8px; }
    .exam-row:last-child { padding-bottom: 2px; }
    .exam-main { display: flex; align-items: flex-start; justify-content: space-between; gap: 12px; flex-wrap: wrap; }
    .exam-info { display: flex; flex-direction: column; gap: 4px; min-width: 0; flex: 1; }
    .exam-meta { display: flex; align-items: center; flex-wrap: wrap; gap: 8px; }
    .exam-text { font-size: 0.8125rem; color: var(--muted); }
    .date-pill { display: inline-flex; padding: 2px 10px; border-radius: var(--r-control); background: var(--soft); color: var(--muted); font-size: 0.8125rem; font-weight: 600; font-variant-numeric: tabular-nums; }
    .past-list .exam-row { flex-direction: row; align-items: center; justify-content: space-between; }
    .classbook-box { background: var(--soft); border-radius: var(--r-control); padding: 10px 14px; font-size: 0.8125rem; }
    .classbook-box ul { margin: 6px 0 0; padding-left: 1.1rem; display: grid; gap: 4px; color: var(--muted); }
    input, button { font: inherit; color: inherit; }
    input { width: 8rem; padding: 9px 12px; border: 1px solid var(--line); border-radius: var(--r-control); background: var(--panel); outline: none; }
    input:focus { border-color: var(--accent); box-shadow: 0 0 0 3px color-mix(in srgb, var(--accent) 22%, transparent); }
    button { padding: 8px 15px; border: 1px solid var(--line); border-radius: var(--r-control); background: var(--panel); font-size: 0.8125rem; font-weight: 600; cursor: pointer; white-space: nowrap; }
    button:hover:not(:disabled) { background: var(--soft); }
    button.primary { border-color: var(--accent); background: var(--accent); color: var(--on-accent); }
    button.primary:hover:not(:disabled) { filter: brightness(0.94); background: var(--accent); }
    button:disabled { opacity: 0.55; cursor: default; }
    details { margin-top: 12px; border-top: 1px solid var(--line); padding-top: 10px; }
    summary { cursor: pointer; font-weight: 600; font-size: 0.875rem; color: var(--muted); padding: 4px 0; }
    :is(input, button, summary):focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
  `,
})
export class ExamPlanner implements OnChanges {
  @Input({ required: true }) workspace!: PersonalWorkspace;
  @Input({ required: true }) language!: "de" | "en";
  @Input() data: PlannerData | null = null;
  @Input() lessons: PromptLesson[] = [];
  @Input() loading = false;
  /** Number of entries the import wrote; shown once. */
  @Input() importedCount = 0;
  @Input() revision = 0;
  @Output() readonly changed = new EventEmitter<void>();

  answers: Record<string, number | null | undefined> = {};
  invalid = false;
  upcoming: Exam[] = [];
  past: Exam[] = [];
  prompts: GradePrompt[] = [];
  bookByExam = new Map<string, ClassbookEntry[]>();
  private plannedIds = new Set<number>();

  ngOnChanges(): void {
    this.recompute();
  }

  private recompute(): void {
    const now = new Date();
    const exams = this.data?.exams ? parseExams(this.data.exams) : [];
    const split = splitExams(exams, localDay(now));
    this.upcoming = split.upcoming;
    this.past = split.past;
    this.prompts = this.workspace ? pendingPrompts(this.workspace.grades(), this.lessons, now) : [];
    const classbook = parseClassbook(this.data?.classbook);
    this.bookByExam = new Map(this.upcoming.map((e) => [this.examKey(e), classbookFor(classbook, e)]));
    const todos = this.workspace ? this.workspace.todos() : [];
    this.plannedIds = new Set(this.upcoming.filter((e) => hasPlan(todos, e.id)).map((e) => e.id));
  }

  examKey(exam: Exam): string {
    return `${exam.id}:${exam.date}:${exam.start}`;
  }
  trackPrompt(_index: number, item: GradePrompt): string {
    return `${item.entry.id}:${item.isResult ? "r" : "e"}`;
  }
  trackExam(_index: number, exam: Exam): string {
    return `${exam.id}:${exam.date}:${exam.start}`;
  }

  get text() {
    return labels[this.language];
  }
  planned(exam: Exam): boolean {
    return this.plannedIds.has(exam.id);
  }
  show(iso: string): string {
    const d = new Date(`${iso}T00:00:00`);
    return Number.isNaN(d.getTime())
      ? "–"
      : new Intl.DateTimeFormat(this.language, { dateStyle: "medium" }).format(d);
  }

  createPlan(exam: Exam): void {
    if (this.planned(exam)) return;
    const now = new Date();
    for (const todo of planTodos(exam, localDay(now), now, this.language === "en"))
      this.workspace.saveTodo(todo);
    this.recompute();
    this.changed.emit();
  }

  private save(entry: Grade): void {
    this.workspace.saveGrade(entry);
    this.invalid = false;
    this.recompute();
    this.changed.emit();
  }
  answer(p: GradePrompt): void {
    const grade = this.answers[`${p.entry.id}:g`] ?? null;
    const percent = this.answers[`${p.entry.id}:p`] ?? null;
    const ok =
      (grade === null || (Number.isFinite(grade) && grade >= 1 && grade <= 5)) &&
      (percent === null || (Number.isFinite(percent) && percent >= 0 && percent <= 100));
    if (!ok || (grade === null && percent === null)) {
      this.invalid = true;
      return;
    }
    delete this.answers[`${p.entry.id}:g`];
    delete this.answers[`${p.entry.id}:p`];
    this.save(answerPrompt(p.entry, p.isResult, grade, percent));
  }
  later(p: GradePrompt): void {
    this.save(notReturned(p.entry, new Date()));
  }
  skip(p: GradePrompt): void {
    this.save(skipEntry(p.entry));
  }
}
