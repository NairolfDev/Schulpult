import { CommonModule } from "@angular/common";
import {
  Component,
  EventEmitter,
  Input,
  Output,
  OnChanges,
  SimpleChanges,
} from "@angular/core";
import { FormsModule } from "@angular/forms";
import {
  assessmentStatistics,
  categoryAverages,
  gradeCategories,
  gradeValue,
  requiredGrade,
  roundedGrade,
  selfAssessment,
  subjectGrades,
  PersonalWorkspace,
} from "./personal-workspace.ts";
import {
  applyBackup,
  decodeBackup,
  encodeBackup,
  maxBackupBytes,
} from "./backup.ts";
import type { BackupContents } from "./backup.ts";
import { CHART, gradeScatter, gradeTrend, recentComparisons } from "./grade-charts.ts";
import type {
  Grade,
  GradeCategory,
  GradeWeights,
  Todo,
} from "./personal-workspace.ts";

const labels = {
  de: {
    tasks: "Meine Aufgaben",
    grades: "Noten",
    notes: "Notizen",
    open: "Offen",
    all: "Alle",
    done: "Erledigt",
    title: "Titel",
    subject: "Fach",
    date: "Datum",
    due: "Fällig am",
    reminder: "Erinnerungszeit",
    note: "Notiz",
    checklist: "Checkliste · ein Schritt pro Zeile",
    addTask: "Neue Aufgabe",
    addGrade: "Neue Note",
    edit: "Bearbeiten",
    remove: "Löschen",
    save: "Speichern",
    cancel: "Abbrechen",
    undo: "Rückgängig",
    clearDone: "Erledigte entfernen",
    noTasks: "Keine Aufgaben in dieser Ansicht.",
    noGrades: "Noch keine Noten erfasst.",
    invalid: "Bitte prüfe die Eingaben.",
    localError: "Die Daten konnten auf diesem Gerät nicht gespeichert werden.",
    category: "Kategorie",
    result: "Note",
    percent: "Prozent",
    estimate: "Geschätzte Note",
    estimatePercent: "Geschätzte Prozent",
    statistics: "Statistik",
    average: "Durchschnitt",
    overall: "Gesamtschnitt",
    categories: "Kategorien",
    trend: "Notenverlauf",
    deviation: "Mittlere Abweichung",
    hitRate: "Trefferquote",
    accuracy: "Treffsicherheit",
    rounded: "gerundet",
    spotOn: "Deine Einschätzungen sind im Schnitt genau richtig.",
    pessimistic: "Du schätzt dich im Schnitt um {0} Noten zu schlecht ein.",
    optimistic: "Du schätzt dich im Schnitt um {0} Noten zu gut ein.",
    buckets: "Einschätzung minus Ergebnis, in Noten",
    tooOptimistic: "← zu optimistisch",
    tooPessimistic: "zu pessimistisch →",
    scatter: "Einschätzung vs. Ergebnis",
    scatterHint: "Punkte auf der Linie = perfekt eingeschätzt",
    estimateAxis: "Deine Einschätzung",
    resultAxis: "Ergebnis",
    recent: "Letzte Vergleiche",
    byCategory: "Schnitt je Kategorie",
    perSubject: "Genauigkeit pro Fach",
    target: "Zielnote",
    next: "Nächste Leistungsfeststellung",
    required: "Benötigt",
    safe: "Die Zielnote ist auch mit einer 5 erreichbar.",
    unreachable:
      "Die Zielnote ist mit der nächsten Note allein nicht erreichbar.",
    configure: "Notenschlüssel und Gewichte",
    default: "Standard für alle Fächer",
    minimum: "Mindestprozent für Note",
    csv: "Noten als CSV exportieren",
    backup: "Sicherung",
    backupHint:
      "Noten, Aufgaben, Notizen und Hausübungshäkchen als Datei im Format der Schulpult-App. Zugangsdaten sind nicht enthalten.",
    backupExport: "Sicherung exportieren",
    backupFile: "Sicherung aus Datei",
    backupPaste: "Oder Sicherungstext einfügen",
    backupRead: "Prüfen",
    backupFailed: "Das ist keine gültige Schulpult-Sicherung.",
    backupSummary: (grades: number, todos: number, notes: number) =>
      `Die Sicherung enthält ${grades} Noten, ${todos} Aufgaben und ${notes} Notizen. Gleiche Einträge werden überschrieben, alles andere bleibt erhalten.`,
    backupConfirm: "Jetzt importieren",
    backupDone: (count: number) => `${count} Einträge importiert.`,
    noteSubject: "Fachkürzel",
    chooseNote: "Wähle ein Fach für deine Notiz.",
    progress: "Schritte erledigt",
    schoolwork: "Schularbeit",
    test: "Test",
    oral: "Mündlich",
    participation: "Mitarbeit",
    homework: "Hausübung",
    project: "Projekt",
    other: "Sonstiges",
  },
  en: {
    tasks: "My tasks",
    grades: "Grades",
    notes: "Notes",
    open: "Open",
    all: "All",
    done: "Completed",
    title: "Title",
    subject: "Subject",
    date: "Date",
    due: "Due date",
    reminder: "Reminder time",
    note: "Note",
    checklist: "Checklist · one step per line",
    addTask: "New task",
    addGrade: "New grade",
    edit: "Edit",
    remove: "Delete",
    save: "Save",
    cancel: "Cancel",
    undo: "Undo",
    clearDone: "Remove completed",
    noTasks: "No tasks in this view.",
    noGrades: "No grades yet.",
    invalid: "Please check the entries.",
    localError: "The data could not be saved on this device.",
    category: "Category",
    result: "Grade",
    percent: "Percent",
    estimate: "Estimated grade",
    estimatePercent: "Estimated percent",
    statistics: "Statistics",
    average: "Average",
    overall: "Overall average",
    categories: "Categories",
    trend: "Grade history",
    deviation: "Mean deviation",
    hitRate: "Hit rate",
    accuracy: "Accuracy",
    rounded: "rounded",
    spotOn: "Your estimates are right on average.",
    pessimistic: "You rate yourself {0} grades too low on average.",
    optimistic: "You rate yourself {0} grades too high on average.",
    buckets: "Estimate minus result, in grades",
    tooOptimistic: "← too optimistic",
    tooPessimistic: "too pessimistic →",
    scatter: "Estimate vs. result",
    scatterHint: "Dots on the line = perfect estimate",
    estimateAxis: "Your estimate",
    resultAxis: "Result",
    recent: "Recent comparisons",
    byCategory: "Average by category",
    perSubject: "Accuracy per subject",
    target: "Target grade",
    next: "Next assessment",
    required: "Required",
    safe: "You can reach the target even with a 5.",
    unreachable: "The next grade alone cannot reach this target.",
    configure: "Grade thresholds and weights",
    default: "Default for all subjects",
    minimum: "Minimum percent for grade",
    csv: "Export grades as CSV",
    backup: "Backup",
    backupHint:
      "Grades, tasks, notes and homework ticks as a file in the Schulpult app format. Credentials are not included.",
    backupExport: "Export backup",
    backupFile: "Backup from file",
    backupPaste: "Or paste backup text",
    backupRead: "Check",
    backupFailed: "This is not a valid Schulpult backup.",
    backupSummary: (grades: number, todos: number, notes: number) =>
      `The backup contains ${grades} grades, ${todos} tasks and ${notes} notes. Matching entries are overwritten, everything else is kept.`,
    backupConfirm: "Import now",
    backupDone: (count: number) => `${count} entries imported.`,
    noteSubject: "Subject code",
    chooseNote: "Choose a subject for your note.",
    progress: "steps completed",
    schoolwork: "Written assessment",
    test: "Test",
    oral: "Oral",
    participation: "Participation",
    homework: "Homework",
    project: "Project",
    other: "Other",
  },
};

function day(value = new Date()): string {
  return `${value.getFullYear()}-${String(value.getMonth() + 1).padStart(2, "0")}-${String(value.getDate()).padStart(2, "0")}`;
}

@Component({
  selector: "personal-panel",
  imports: [CommonModule, FormsModule],
  templateUrl: "./personal-panel.html",
  styleUrl: "./personal-panel.css",
})
export class PersonalPanel implements OnChanges {
  @Input({ required: true }) workspace!: PersonalWorkspace;
  @Input({ required: true }) language!: "de" | "en";
  @Output() readonly changed = new EventEmitter<void>();

  view: "tasks" | "grades" | "notes" | "backup" = "tasks";
  filter: "open" | "all" | "done" = "open";
  readonly views = ["tasks", "grades", "notes", "backup"] as const;
  readonly filters = ["open", "all", "done"] as const;
  readonly gradeCategories = gradeCategories;
  taskEdit?: {
    original?: Todo;
    title: string;
    subject: string;
    due: string;
    remindAt: string;
    note: string;
    checklist: string;
  };
  gradeEdit?: {
    original?: Grade;
    title: string;
    subject: string;
    date: string;
    category: GradeCategory;
    actualGrade: number | null;
    actualPercent: number | null;
    estimateGrade: number | null;
    estimatePercent: number | null;
    note: string;
  };
  targetSubject = "";
  targetCategory: GradeCategory = "test";
  targetValue = 2;
  noteSubject = "";
  noteDraft = "";
  configSubject = "";
  configKey: number[] = [];
  configWeights?: GradeWeights;
  invalid = false;
  backupPaste = "";
  backupPending?: BackupContents;
  backupMessage = "";
  undo?: () => void;

  ngOnChanges(changes: SimpleChanges): void {
    if (!changes["workspace"]) return;
    this.taskEdit = this.gradeEdit = undefined;
    this.undo = undefined;
    this.noteSubject =
      this.noteDraft =
      this.targetSubject =
      this.configSubject =
        "";
    this.configWeights = undefined;
    this.invalid = false;
    this.backupPaste = this.backupMessage = "";
    this.backupPending = undefined;
  }

  get text() {
    return labels[this.language];
  }
  formatDate(date: string): string {
    const parsed = new Date(date);
    return Number.isNaN(parsed.getTime())
      ? "–"
      : new Intl.DateTimeFormat(this.language, { dateStyle: "medium" }).format(
          parsed,
        );
  }
  formatNumber(value: number | null): string {
    return value === null
      ? "–"
      : new Intl.NumberFormat(this.language, {
          minimumFractionDigits: 2,
          maximumFractionDigits: 2,
        }).format(value);
  }
  formatPercent(value: number): string {
    return new Intl.NumberFormat(this.language, {
      style: "percent",
      maximumFractionDigits: 0,
    }).format(value);
  }
  get tasks() {
    return this.workspace
      .todos()
      .filter(
        (todo) =>
          this.filter === "all" || todo.done === (this.filter === "done"),
      );
  }
  trackTask(_index: number, task: Todo): string {
    return task.id;
  }
  trackIndex(index: number): number {
    return index;
  }
  get hasDone() {
    return this.workspace.todos().some((todo) => todo.done);
  }
  get grades() {
    return this.workspace.grades();
  }
  get subjects() {
    return [...new Set(this.grades.map((grade) => grade.subject))].sort(
      (a, b) => a.localeCompare(b, this.language),
    );
  }
  get subjectAverages() {
    return this.subjects.map((subject) => ({
      subject,
      ...subjectGrades(this.workspace, subject),
    }));
  }
  get overall() {
    const avgs = this.subjectAverages.flatMap((row) =>
      row.average === null ? [] : [row.average],
    );
    return avgs.length
      ? avgs.reduce((total, grade) => total + grade, 0) / avgs.length
      : null;
  }
  get assessment() {
    const stats = selfAssessment(this.workspace);
    return stats.count ? stats : null;
  }
  readonly chart = CHART;
  get trendChart() {
    return gradeTrend(this.workspace);
  }
  get scatterChart() {
    return gradeScatter(this.workspace);
  }
  get recentPairs() {
    return recentComparisons(this.workspace);
  }
  get categoryRows() {
    return categoryAverages(this.workspace);
  }
  rounded(value: number | null) {
    return roundedGrade(value);
  }
  bucketLabel(index: number): string {
    const v = index - 3;
    return v === 0 ? "0" : `${v > 0 ? "+" : "−"}${Math.abs(v)}${Math.abs(v) === 3 ? "+" : ""}`;
  }
  biasText(stats: { bias: "spotOn" | "pessimistic" | "optimistic"; meanError: number }): string {
    const value = new Intl.NumberFormat(this.language, { maximumFractionDigits: 1 }).format(Math.abs(stats.meanError));
    return this.text[stats.bias].replace("{0}", value);
  }
  get statistics() {
    return assessmentStatistics(this.workspace);
  }
  get target() {
    return this.targetSubject
      ? requiredGrade(
          this.workspace,
          this.targetSubject,
          this.targetValue,
          this.targetCategory,
        )
      : null;
  }
  result(grade: Grade) {
    return gradeValue(this.workspace, grade);
  }
  countDone(task: Todo) {
    return task.checklist?.filter((step) => step.done).length ?? 0;
  }

  editTask(original?: Todo): void {
    this.invalid = false;
    this.taskEdit = {
      original,
      title: original?.title ?? "",
      subject: original?.subject ?? "",
      due: original?.due?.slice(0, 10) ?? "",
      remindAt: original?.remindAt?.slice(0, 16) ?? "",
      note: original?.note ?? "",
      checklist: original?.checklist?.map((step) => step.text).join("\n") ?? "",
    };
  }

  saveTask(): void {
    const form = this.taskEdit;
    if (!form?.title.trim()) {
      this.invalid = true;
      return;
    }
    const existing = form.original;
    const checklist = form.checklist
      .split(/\r?\n/u)
      .map((text) => text.trim())
      .filter(Boolean)
      .map((text, index) => ({
        text,
        done:
          existing?.checklist?.[index]?.text === text &&
          existing.checklist[index].done,
      }));
    this.workspace.saveTodo({
      ...existing,
      id: existing?.id ?? crypto.randomUUID(),
      createdAt: existing?.createdAt ?? new Date().toISOString(),
      done: existing?.done ?? false,
      title: form.title.trim(),
      subject: form.subject.trim().toUpperCase() || undefined,
      due: form.due ? `${form.due}T00:00:00.000` : undefined,
      remindAt: form.remindAt || undefined,
      note: form.note.trim() || undefined,
      checklist: checklist.length ? checklist : undefined,
    });
    this.taskEdit = undefined;
    this.committed();
  }

  toggleTask(task: Todo, done: boolean): void {
    this.workspace.saveTodo({
      ...task,
      done,
      doneAt: done ? new Date().toISOString() : undefined,
    });
    this.committed();
  }

  toggleStep(task: Todo, index: number, done: boolean): void {
    if (!task.checklist?.[index]) return;
    const checklist = task.checklist.map((step, position) =>
      position === index ? { ...step, done } : step,
    );
    const completed = checklist.every((step) => step.done);
    this.workspace.saveTodo({
      ...task,
      checklist,
      done: completed,
      doneAt: completed ? (task.doneAt ?? new Date().toISOString()) : undefined,
    });
    this.committed();
  }

  removeTask(task: Todo): void {
    this.workspace.removeTodo(task.id);
    this.undo = () => this.workspace.saveTodo(task);
    this.committed();
  }

  clearDone(): void {
    const tasks = this.workspace.clearDone();
    this.undo = () => this.workspace.restoreTodos(tasks);
    this.committed();
  }

  editGrade(original?: Grade): void {
    this.invalid = false;
    this.gradeEdit = {
      original,
      title: original?.title ?? "",
      subject: original?.subject ?? "",
      date: original?.date.slice(0, 10) ?? day(),
      category: original?.category ?? "test",
      actualGrade: original?.actualGrade ?? null,
      actualPercent: original?.actualPercent ?? null,
      estimateGrade: original?.estimateGrade ?? null,
      estimatePercent: original?.estimatePercent ?? null,
      note: original?.note ?? "",
    };
  }

  saveGrade(): void {
    const form = this.gradeEdit;
    const inRange = (value: number | null, min: number, max: number) =>
      value === null ||
      (Number.isFinite(value) && value >= min && value <= max);
    if (
      !form?.subject.trim() ||
      !form.date ||
      !inRange(form.actualGrade, 1, 5) ||
      !inRange(form.estimateGrade, 1, 5) ||
      !inRange(form.actualPercent, 0, 100) ||
      !inRange(form.estimatePercent, 0, 100) ||
      [
        form.actualGrade,
        form.actualPercent,
        form.estimateGrade,
        form.estimatePercent,
      ].every((value) => value === null)
    ) {
      this.invalid = true;
      return;
    }
    const existing = form.original;
    const date = existing?.date.startsWith(form.date)
      ? existing.date
      : `${form.date}T00:00:00.000`;
    this.workspace.saveGrade({
      ...existing,
      id: existing?.id ?? crypto.randomUUID(),
      subject: form.subject.trim().toUpperCase(),
      subjectLongName: existing?.subjectLongName ?? "",
      title: form.title.trim(),
      category: form.category,
      date,
      status:
        form.actualGrade !== null || form.actualPercent !== null
          ? "done"
          : "awaitingResult",
      source: existing?.source ?? "manual",
      examId: existing?.examId ?? null,
      lastResultPromptDate: existing?.lastResultPromptDate ?? null,
      note: form.note.trim(),
      actualGrade: form.actualGrade,
      actualPercent: form.actualPercent,
      estimateGrade: form.estimateGrade,
      estimatePercent: form.estimatePercent,
    });
    this.gradeEdit = undefined;
    this.committed();
  }

  removeGrade(grade: Grade): void {
    this.workspace.removeGrade(grade.id);
    this.undo = () => this.workspace.saveGrade(grade);
    this.committed();
  }

  restore(): void {
    this.undo?.();
    this.undo = undefined;
    this.committed();
  }

  loadNote(subject: string): void {
    this.noteSubject = subject;
    this.noteDraft = this.workspace.note(`S:${subject.trim().toUpperCase()}`);
  }

  saveNote(): void {
    const subject = this.noteSubject.trim().toUpperCase();
    if (!subject) return;
    this.workspace.saveNote(`S:${subject}`, this.noteDraft);
    this.committed();
  }

  loadTarget(subject: string): void {
    this.targetSubject = subject;
    this.targetValue = this.workspace.target(subject) ?? 2;
  }
  saveTarget(target: number): void {
    this.targetValue = target;
    this.workspace.setTarget(this.targetSubject, target);
    this.committed();
  }

  loadConfiguration(subject: string): void {
    this.configSubject = subject;
    this.configKey = [...this.workspace.gradeKey(subject)];
    this.configWeights = this.workspace.weights(subject);
    this.invalid = false;
  }

  saveConfiguration(): void {
    const values = this.configWeights;
    if (
      !values ||
      Object.values(values).some(
        (value) => !Number.isFinite(value) || value < 0 || value > 100,
      )
    ) {
      this.invalid = true;
      return;
    }
    try {
      this.workspace.saveGradeKey(this.configKey, this.configSubject);
    } catch {
      this.invalid = true;
      return;
    }
    this.workspace.saveWeights(values, this.configSubject);
    this.committed();
  }

  csv(): void {
    // Spreadsheet apps treat formulas in quoted CSV cells as executable formulas.
    const cell = (value: unknown) =>
      `"${String(value ?? "")
        .replace(/^\s*[=+\-@\t\r]/u, (match) => `'${match}`)
        .replaceAll('"', '""')}"`;
    const rows = [
      [
        this.text.date,
        this.text.subject,
        this.text.category,
        this.text.title,
        this.text.result,
        this.text.percent,
        this.text.note,
      ],
      ...this.grades.map((grade) => [
        grade.date,
        grade.subject,
        this.text[grade.category],
        grade.title,
        grade.actualGrade,
        grade.actualPercent,
        grade.note,
      ]),
    ];
    const url = URL.createObjectURL(
      new Blob(
        ["\ufeff", rows.map((row) => row.map(cell).join(";")).join("\r\n")],
        { type: "text/csv;charset=utf-8" },
      ),
    );
    const link = document.createElement("a");
    link.href = url;
    link.download = "schulpult-noten.csv";
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  exportBackup(): void {
    const url = URL.createObjectURL(
      new Blob([encodeBackup(this.workspace, new Date())], {
        type: "application/json",
      }),
    );
    const link = document.createElement("a");
    link.href = url;
    link.download = "units-backup.json";
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  async readBackupFile(event: Event): Promise<void> {
    const input = event.target as HTMLInputElement;
    const file = input.files?.[0];
    input.value = "";
    if (!file) return;
    if (file.size > maxBackupBytes) return this.backupFailed();
    this.checkBackup(await file.text());
  }

  checkBackup(raw: string): void {
    this.backupMessage = "";
    try {
      this.backupPending = decodeBackup(raw);
    } catch {
      this.backupFailed();
    }
  }

  private backupFailed(): void {
    this.backupPending = undefined;
    this.backupMessage = this.text.backupFailed;
  }

  get backupSummary(): string {
    const pending = this.backupPending;
    return pending
      ? this.text.backupSummary(
          pending.grades.length,
          pending.todos.length,
          pending.notes.size,
        )
      : "";
  }

  /** Only called from the confirm button; the summary was shown first. */
  confirmBackup(): void {
    const pending = this.backupPending;
    if (!pending) return;
    applyBackup(this.workspace, pending);
    this.backupPending = undefined;
    this.backupPaste = "";
    this.backupMessage = this.text.backupDone(pending.itemCount);
    this.committed();
  }

  private committed(): void {
    this.invalid = false;
    this.changed.emit();
  }
}
