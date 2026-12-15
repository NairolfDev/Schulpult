import { isProfileField } from "./profile-sync.ts";
import type { ProfileValues } from "./profile-sync.ts";

export interface ChecklistStep {
  text: string;
  done: boolean;
}

export interface Todo {
  id: string;
  title: string;
  createdAt: string;
  done: boolean;
  subject?: string;
  due?: string;
  remindAt?: string;
  doneAt?: string;
  note?: string;
  checklist?: ChecklistStep[];
  examId?: number;
}

export const gradeCategories = [
  "schoolwork",
  "test",
  "oral",
  "participation",
  "homework",
  "project",
  "other",
] as const;
export type GradeCategory = (typeof gradeCategories)[number];
export type GradeWeights = Record<GradeCategory, number>;
export const defaultGradeKey = [87.5, 75, 62.5, 50] as const;
export const defaultWeights: GradeWeights = {
  schoolwork: 50,
  test: 20,
  oral: 10,
  participation: 10,
  homework: 5,
  project: 5,
  other: 5,
};

export interface Grade {
  id: string;
  subject: string;
  subjectLongName: string;
  title: string;
  category: GradeCategory;
  date: string;
  estimateGrade?: number | null;
  estimatePercent?: number | null;
  actualGrade?: number | null;
  actualPercent?: number | null;
  status: "done" | "awaitingEstimate" | "awaitingResult" | "skipped";
  source: string;
  examId?: number | null;
  lastResultPromptDate?: number | null;
  note: string;
}

function parse(value: string | undefined): unknown {
  try {
    return value === undefined ? undefined : JSON.parse(value);
  } catch {
    return undefined;
  }
}

function record(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {};
}

function numeric(value: unknown, min: number, max: number): number | undefined {
  if (typeof value !== "number" && (typeof value !== "string" || !value.trim()))
    return undefined;
  const parsed = Number(
    typeof value === "string" ? value.replace(",", ".") : value,
  );
  return Number.isFinite(parsed) && parsed >= min && parsed <= max
    ? parsed
    : undefined;
}

/** Local, profile-isolated copies of the editable fields in the Flutter sync document. */
/**
 * Wie PlannerLogic.sortTodos: Offene zuerst (nach Fälligkeit, ohne Datum zuletzt, dann älteste zuerst),
 * Erledigte danach, zuletzt erledigte zuerst.
 */
export function compareTodos(left: Todo, right: Todo): number {
  if (left.done !== right.done) return left.done ? 1 : -1;
  if (left.done)
    return (right.doneAt ?? right.createdAt ?? "").localeCompare(left.doneAt ?? left.createdAt ?? "");
  if (left.due && right.due) {
    const byDue = left.due.localeCompare(right.due);
    if (byDue) return byDue;
  } else if (left.due) return -1;
  else if (right.due) return 1;
  return (left.createdAt ?? "").localeCompare(right.createdAt ?? "");
}

export class PersonalWorkspace {
  private readonly storageKey: string;
  private values = new Map<string, string>();
  private editTimes = new Map<string, number>();
  readonly id: string;
  private readonly storage: Pick<Storage, "getItem" | "setItem"> | undefined;
  storageError = false;

  constructor(
    id: string,
    storage: Pick<Storage, "getItem" | "setItem"> | undefined,
  ) {
    this.id = id;
    this.storage = storage;
    this.storageKey = `schulpult.profile.${id}`;
    try {
      const raw = record(parse(storage?.getItem(this.storageKey) ?? undefined));
      this.values = new Map(
        Object.entries(record(raw["values"] ?? raw)).flatMap(([key, value]) =>
          isProfileField(key) && typeof value === "string"
            ? [[key, value]]
            : [],
        ),
      );
      this.editTimes = new Map(
        Object.entries(record(raw["editedAt"])).flatMap(([key, value]) =>
          isProfileField(key) &&
          typeof value === "number" &&
          Number.isSafeInteger(value)
            ? [[key, value]]
            : [],
        ),
      );
    } catch {
      this.storageError = true;
    }
  }

  snapshot(): Map<string, string> {
    return new Map(this.values);
  }
  editTimestamps(): Map<string, number> {
    return new Map(this.editTimes);
  }

  applySynced(
    values: ProfileValues,
    sent: ProfileValues,
    sentEdits: ReadonlyMap<string, number>,
  ): void {
    const updated = new Map(values);
    // Keep edits made after the request started. They stay pending for the next sync.
    for (const [key, value] of this.values) {
      if (
        sent.get(key) !== value ||
        this.editTimes.get(key) !== sentEdits.get(key)
      )
        updated.set(key, value);
    }
    for (const key of sent.keys()) {
      if (!this.values.has(key)) updated.delete(key);
    }
    this.values = updated;
    this.persist();
  }

  private persist(): void {
    try {
      this.storage?.setItem(
        this.storageKey,
        JSON.stringify({
          values: Object.fromEntries(this.values),
          editedAt: Object.fromEntries(this.editTimes),
        }),
      );
      this.storageError = !this.storage;
    } catch {
      this.storageError = true;
    }
  }

  private set(key: string, value: unknown): boolean {
    const encoded = value === undefined ? undefined : JSON.stringify(value);
    if (this.values.get(key) === encoded) return false;
    if (value === undefined) this.values.delete(key);
    else if (encoded !== undefined) this.values.set(key, encoded);
    this.editTimes.set(key, Date.now());
    return true;
  }

  private put(key: string, value: unknown): void {
    if (this.set(key, value)) this.persist();
  }

  /** Writes many profile fields at once (backup import); unknown keys are ignored. */
  putMany(entries: Iterable<[string, unknown]>): void {
    let changed = false;
    for (const [key, value] of entries)
      if (isProfileField(key) && this.set(key, value)) changed = true;
    if (changed) this.persist();
  }

  /** Parsed values of a per-subject map (`gw:`, `gg:`, `gt:`) by subject. */
  subjectValues(prefix: "gw:" | "gg:" | "gt:"): Map<string, unknown> {
    return new Map(
      [...this.values].flatMap(([key, value]) =>
        key.startsWith(prefix) && key.length > prefix.length
          ? [[key.slice(prefix.length), parse(value)] as [string, unknown]]
          : [],
      ),
    );
  }

  homeworkDoneIds(): number[] {
    return [...this.values.keys()]
      .flatMap((key) => (/^h:\d+$/u.test(key) ? [Number(key.slice(2))] : []))
      .filter((id) => this.homeworkDone(id))
      .sort((a, b) => a - b);
  }

  /** Exam ids the user dismissed from the grade questions (`gd:<id>`). */
  dismissedExams(): number[] {
    return [...this.values.keys()]
      .flatMap((key) => (/^gd:\d+$/u.test(key) ? [Number(key.slice(3))] : []))
      .filter((id) => this.values.get(`gd:${id}`) === "true");
  }

  private items<T extends { id: string }>(
    prefix: string,
    required: "subject" | "title",
  ): T[] {
    return [...this.values].flatMap(([key, value]) => {
      if (!key.startsWith(prefix)) return [];
      const item = record(parse(value));
      return typeof item[required] === "string" &&
        typeof item.id === "string" &&
        key === prefix + item.id
        ? [item as unknown as T]
        : [];
    });
  }

  todos(): Todo[] {
    return this.items<Todo>("t:", "title").sort(compareTodos);
  }

  saveTodo(todo: Todo): void {
    this.put(`t:${todo.id}`, todo);
  }
  removeTodo(id: string): void {
    this.put(`t:${id}`, undefined);
  }

  clearDone(): Todo[] {
    const done = this.todos().filter((todo) => todo.done);
    const now = Date.now();
    for (const todo of done) {
      this.values.delete(`t:${todo.id}`);
      this.editTimes.set(`t:${todo.id}`, now);
    }
    this.persist();
    return done;
  }

  restoreTodos(todos: Todo[]): void {
    const now = Date.now();
    for (const todo of todos) {
      this.values.set(`t:${todo.id}`, JSON.stringify(todo));
      this.editTimes.set(`t:${todo.id}`, now);
    }
    this.persist();
  }

  grades(): Grade[] {
    return this.items<Grade>("g:", "subject")
      .filter(
        (grade) =>
          typeof grade.date === "string" &&
          gradeCategories.includes(grade.category),
      )
      .sort((left, right) => right.date.localeCompare(left.date));
  }

  saveGrade(grade: Grade): void {
    this.put(`g:${grade.id}`, grade);
  }
  removeGrade(id: string): void {
    this.put(`g:${id}`, undefined);
  }

  /** All notes by key without the `n:` prefix, e.g. `L:20261125:DBI:800`. */
  notes(): Map<string, string> {
    const result = new Map<string, string>();
    for (const [key, raw] of this.values) {
      const value = key.startsWith("n:") ? parse(raw) : undefined;
      if (typeof value === "string" && value) result.set(key.slice(2), value);
    }
    return result;
  }

  note(key: string): string {
    const value = parse(this.values.get(`n:${key}`));
    return typeof value === "string" ? value : "";
  }

  saveNote(key: string, value: string): void {
    this.put(`n:${key}`, value.trim() || undefined);
  }

  homeworkDone(id: number): boolean {
    return this.values.get(`h:${id}`) === "true";
  }
  setHomeworkDone(id: number, done: boolean): void {
    if (Number.isSafeInteger(id) && id > 0)
      this.put(`h:${id}`, done || undefined);
  }

  gradeKey(subject = ""): readonly number[] {
    const raw =
      parse(this.values.get(`gg:${subject}`)) ??
      parse(this.values.get("gk:gradeKey"));
    if (Array.isArray(raw) && raw.length === 4) {
      const values = raw.map((entry) => numeric(entry, 0, 100));
      if (values.every((value): value is number => value !== undefined))
        return values;
    }
    return defaultGradeKey;
  }

  saveGradeKey(values: number[], subject = ""): void {
    if (
      values.length !== 4 ||
      values.some(
        (value, index) =>
          numeric(value, 0, 100) === undefined ||
          (index > 0 && value >= values[index - 1]),
      )
    )
      throw new Error("Invalid grade thresholds");
    this.put(subject ? `gg:${subject}` : "gk:gradeKey", values);
  }

  weights(subject = ""): GradeWeights {
    const raw = record(
      parse(this.values.get(`gw:${subject}`)) ??
        parse(this.values.get("gk:defaultWeights")),
    );
    return Object.fromEntries(
      gradeCategories.map((key) => [
        key,
        numeric(raw[key], 0, Number.MAX_SAFE_INTEGER) ?? defaultWeights[key],
      ]),
    ) as GradeWeights;
  }

  saveWeights(values: GradeWeights, subject = ""): void {
    if (
      gradeCategories.some((key) => numeric(values[key], 0, 100) === undefined)
    )
      throw new Error("Invalid category weights");
    this.put(subject ? `gw:${subject}` : "gk:defaultWeights", values);
  }

  target(subject: string): number | undefined {
    return numeric(parse(this.values.get(`gt:${subject}`)), 1, 5);
  }
  setTarget(subject: string, grade: number): void {
    if (subject && Number.isInteger(grade) && grade >= 1 && grade <= 5)
      this.put(`gt:${subject}`, grade);
  }
}

export function gradeValue(
  book: PersonalWorkspace,
  entry: Grade,
  estimate = false,
): number | undefined {
  const grade = numeric(
    estimate ? entry.estimateGrade : entry.actualGrade,
    1,
    5,
  );
  if (grade !== undefined) return grade;
  const percent = numeric(
    estimate ? entry.estimatePercent : entry.actualPercent,
    0,
    100,
  );
  if (percent === undefined) return undefined;
  const threshold = book
    .gradeKey(entry.subject)
    .findIndex((value) => percent >= value);
  return threshold < 0 ? 5 : threshold + 1;
}

const mean = (values: number[]) =>
  values.reduce((total, value) => total + value, 0) / values.length;

export function subjectGrades(
  book: PersonalWorkspace,
  subject: string,
  probe?: { category: GradeCategory; grade: number },
) {
  const weights = book.weights(subject);
  const grades = new Map<GradeCategory, number[]>();
  let pending = 0;
  for (const entry of book.grades()) {
    if (entry.subject !== subject || entry.status === "skipped") continue;
    const grade = gradeValue(book, entry);
    if (grade === undefined) pending++;
    else
      grades.set(entry.category, [
        ...(grades.get(entry.category) ?? []),
        grade,
      ]);
  }
  if (probe)
    grades.set(probe.category, [
      ...(grades.get(probe.category) ?? []),
      probe.grade,
    ]);
  const categories = [...grades].map(([category, values]) => ({
    category,
    average: mean(values),
    count: values.length,
  }));
  const weight = categories.reduce(
    (total, row) => total + weights[row.category],
    0,
  );
  const average = !categories.length
    ? null
    : weight > 0
      ? categories.reduce(
          (total, row) => total + weights[row.category] * row.average,
          0,
        ) / weight
      : mean(categories.map((row) => row.average));
  return { categories, average, pending };
}

export function requiredGrade(
  book: PersonalWorkspace,
  subject: string,
  target: number,
  category: GradeCategory,
) {
  const limit = target + 0.5 - 1e-9;
  const atOne =
    subjectGrades(book, subject, { category, grade: 1 }).average ?? 1;
  const atFive =
    subjectGrades(book, subject, { category, grade: 5 }).average ?? 5;
  if (atFive < limit) return { state: "safe" as const, grade: 5, percent: 0 };
  if (atOne >= limit)
    return { state: "unreachable" as const, grade: null, percent: null };
  const grade = Math.max(
    1,
    Math.min(5, 1 + ((limit - atOne) * 4) / (atFive - atOne)),
  );
  return {
    state: "required" as const,
    grade,
    percent: book.gradeKey(subject)[Math.floor(grade) - 1] ?? 0,
  };
}

export function assessmentStatistics(book: PersonalWorkspace) {
  const deltas = book.grades().flatMap((entry) => {
    if (entry.status === "skipped") return [];
    const estimated = gradeValue(book, entry, true);
    const actual = gradeValue(book, entry);
    return estimated === undefined || actual === undefined
      ? []
      : [estimated - actual];
  });
  return deltas.length
    ? {
        count: deltas.length,
        deviation: mean(deltas.map(Math.abs)),
        hitRate:
          deltas.filter((value) => Math.abs(value) <= 0.5).length /
          deltas.length,
      }
    : null;
}

/** Wie GradeCalculator.roundedGrade: x,5 wird zur schlechteren Note. */
export const roundedGrade = (average: number | null) =>
  average === null ? null : Math.min(5, Math.max(1, Math.floor(average + 0.5)));

/** Wie GradeCalculator.categoryAverages: Mittel je Kategorie über alle Fächer, beste zuerst. */
export function categoryAverages(book: PersonalWorkspace) {
  const sums = new Map<GradeCategory, number[]>();
  for (const entry of book.grades()) {
    if (entry.status === "skipped") continue;
    const grade = gradeValue(book, entry);
    if (grade !== undefined)
      sums.set(entry.category, [...(sums.get(entry.category) ?? []), grade]);
  }
  return [...sums]
    .map(([category, values]) => ({ category, average: mean(values), count: values.length }))
    .sort((a, b) => a.average - b.average);
}

/** Wie GradeCalculator.selfAssessment samt Balken (-3..+3) der Abweichungskarte. */
export function selfAssessment(book: PersonalWorkspace) {
  const pairs = book
    .grades()
    .filter((entry) => entry.status !== "skipped")
    .flatMap((entry) => {
      const estimate = gradeValue(book, entry, true);
      const actual = gradeValue(book, entry);
      return estimate === undefined || actual === undefined
        ? []
        : [{ subject: entry.subject, date: entry.date, error: estimate - actual }];
    });
  const buckets = [0, 0, 0, 0, 0, 0, 0];
  const perSubject = new Map<string, number[]>();
  for (const { error, subject } of pairs) {
    // Dart round() rundet .5 weg von null, Math.round zum größeren Wert.
    const rounded = Math.sign(error) * Math.round(Math.abs(error));
    buckets[Math.max(-3, Math.min(3, rounded)) + 3]++;
    perSubject.set(subject, [...(perSubject.get(subject) ?? []), Math.abs(error)]);
  }
  const meanError = pairs.length ? mean(pairs.map((p) => p.error)) : 0;
  const meanAbsoluteError = pairs.length ? mean(pairs.map((p) => Math.abs(p.error))) : 0;
  return {
    count: pairs.length,
    meanError,
    meanAbsoluteError,
    hitRate: pairs.length ? pairs.filter((p) => Math.abs(p.error) <= 0.5).length / pairs.length : 0,
    accuracyScore: pairs.length
      ? Math.max(0, Math.min(100, 100 * (1 - meanAbsoluteError / 4)))
      : 0,
    /** Positiv: zu pessimistisch, negativ: zu optimistisch. */
    bias: Math.abs(meanError) < 0.15 ? ("spotOn" as const) : meanError > 0 ? ("pessimistic" as const) : ("optimistic" as const),
    buckets,
    perSubject: [...perSubject].map(([subject, values]) => ({ subject, meanAbsoluteError: mean(values) })),
  };
}
