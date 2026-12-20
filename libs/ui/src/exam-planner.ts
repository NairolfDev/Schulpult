import { CommonModule } from "@angular/common";
import { Component, EventEmitter, Input, Output } from "@angular/core";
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
import type { Exam } from "./study-plan.ts";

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

      <div *ngIf="prompts.length">
        <h3>{{ text.questions }}</h3>
        <form *ngFor="let p of prompts" (ngSubmit)="answer(p)" class="row">
          <strong>{{ p.entry.subject }} · {{ p.entry.title }}</strong>
          <span>{{ p.isResult ? text.result : text.estimate }}</span>
          <input type="number" min="1" max="5" step="0.25" [attr.aria-label]="text.grade" [placeholder]="text.grade" [name]="'g' + p.entry.id" [(ngModel)]="answers[p.entry.id + ':g']" />
          <input type="number" min="0" max="100" step="1" [attr.aria-label]="text.percent" [placeholder]="text.percent" [name]="'p' + p.entry.id" [(ngModel)]="answers[p.entry.id + ':p']" />
          <button type="submit" class="primary">{{ text.save }}</button>
          <button *ngIf="p.isResult" type="button" (click)="later(p)">{{ text.notReturned }}</button>
          <button type="button" (click)="skip(p)">{{ text.skip }}</button>
        </form>
      </div>

      <p *ngIf="!loading && data && data.exams !== null && !upcoming.length">{{ text.none }}</p>
      <ul class="list">
        <li *ngFor="let exam of upcoming">
          <strong>{{ exam.title }}</strong> · {{ show(exam.date) }}
          <span *ngIf="exam.rooms"> · {{ text.rooms }} {{ exam.rooms }}</span>
          <div *ngIf="exam.text">{{ exam.text }}</div>
          <button type="button" [disabled]="planned(exam)" (click)="createPlan(exam)">
            {{ planned(exam) ? text.planned : text.plan }}
          </button>
          <div *ngIf="book(exam).length">
            <em>{{ text.classbook }}</em>
            <ul>
              <li *ngFor="let entry of book(exam)">
                {{ show(entry.date) }} · {{ entry.category }} {{ entry.text }}
              </li>
            </ul>
          </div>
        </li>
      </ul>
      <details *ngIf="past.length">
        <summary>{{ text.past }}</summary>
        <ul class="list">
          <li *ngFor="let exam of past"><strong>{{ exam.title }}</strong> · {{ show(exam.date) }}</li>
        </ul>
      </details>
    </section>
  `,
  styles: `
    :host { display: block; color: var(--ink); margin-bottom: 14px; }
    .card { background: var(--panel); border: 1px solid var(--line); border-radius: 24px; padding: 20px; }
    h2 { margin: 0 0 12px; font-size: 18px; font-weight: 700; letter-spacing: -0.01em; }
    h3 { margin: 14px 0 8px; font-size: 15px; font-weight: 700; }
    .row { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; margin-block: 10px; padding: 12px; border-radius: 16px; background: var(--soft); }
    .list { padding-left: 1.2rem; display: grid; gap: 10px; margin: 10px 0 0; }
    li button { margin-top: 6px; }
    input, button { font: inherit; color: inherit; }
    input { width: 8rem; padding: 9px 12px; border: 1px solid var(--line); border-radius: 14px; background: var(--panel); outline: none; }
    button { padding: 8px 15px; border: 1px solid var(--line); border-radius: 999px; background: var(--panel); font-size: 13px; font-weight: 650; cursor: pointer; }
    button:hover:not(:disabled) { background: var(--soft); }
    button.primary { border-color: var(--accent); background: var(--accent); color: var(--on-accent); }
    button.primary:hover:not(:disabled) { filter: brightness(0.94); background: var(--accent); }
    button:disabled { opacity: 0.55; cursor: default; }
    details { margin-top: 12px; }
    summary { cursor: pointer; font-weight: 650; color: var(--muted); }
    :is(input, button):focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
  `,
})
export class ExamPlanner {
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

  get text() {
    return labels[this.language];
  }
  private get exams(): Exam[] {
    return this.data?.exams ? parseExams(this.data.exams) : [];
  }
  get upcoming(): Exam[] {
    return splitExams(this.exams, localDay(new Date())).upcoming;
  }
  get past(): Exam[] {
    return splitExams(this.exams, localDay(new Date())).past;
  }
  get prompts(): GradePrompt[] {
    return pendingPrompts(this.workspace.grades(), this.lessons, new Date());
  }
  book(exam: Exam) {
    return classbookFor(parseClassbook(this.data?.classbook), exam);
  }
  planned(exam: Exam): boolean {
    return hasPlan(this.workspace.todos(), exam.id);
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
    this.changed.emit();
  }

  private save(entry: Grade): void {
    this.workspace.saveGrade(entry);
    this.invalid = false;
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
