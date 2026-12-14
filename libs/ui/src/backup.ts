import { defaultWeights, gradeCategories } from "./personal-workspace.ts";
import type {
  Grade,
  GradeCategory,
  GradeWeights,
  PersonalWorkspace,
  Todo,
} from "./personal-workspace.ts";

/** Same file format as the Flutter app (`BackupCodec`): grades, planner, notes. */
export const backupFormat = "units-backup";
export const backupVersion = 2;
export const maxBackupBytes = 20 * 1024 * 1024;

export interface BackupContents {
  grades: Grade[];
  gradeKey?: number[];
  defaultWeights?: GradeWeights;
  subjectWeights: Map<string, GradeWeights>;
  subjectGradeKeys: Map<string, number[]>;
  targetGrades: Map<string, number>;
  dismissedExams: number[];
  todos: Todo[];
  notes: Map<string, string>;
  homeworkDone: number[];
  itemCount: number;
}

const statuses = ["done", "awaitingEstimate", "awaitingResult", "skipped"];

function obj(value: unknown): Record<string, unknown> | undefined {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : undefined;
}
const num = (value: unknown): number | null =>
  typeof value === "number" && Number.isFinite(value) ? value : null;
const str = (value: unknown): string => (typeof value === "string" ? value : "");
const optStr = (value: unknown): string | undefined =>
  typeof value === "string" && value ? value : undefined;
const id = (value: unknown): number | undefined =>
  typeof value === "number" && Number.isSafeInteger(value) && value > 0
    ? value
    : undefined;

function key(value: unknown): number[] | undefined {
  if (!Array.isArray(value) || value.length !== 4) return undefined;
  const parsed = value.map(num);
  return parsed.every((v): v is number => v !== null && v >= 0 && v <= 100)
    ? parsed
    : undefined;
}

function weights(value: unknown): GradeWeights | undefined {
  const raw = obj(value);
  if (!raw) return undefined;
  return Object.fromEntries(
    gradeCategories.map((category) => {
      const v = num(raw[category]);
      return [category, v !== null && v >= 0 ? v : defaultWeights[category]];
    }),
  ) as GradeWeights;
}

function grade(value: unknown): Grade | undefined {
  const raw = obj(value);
  if (!raw || typeof raw["id"] !== "string" || !raw["id"]) return undefined;
  const category = gradeCategories.includes(raw["category"] as GradeCategory)
    ? (raw["category"] as GradeCategory)
    : "other";
  const date = str(raw["date"]);
  if (Number.isNaN(Date.parse(date))) return undefined;
  return {
    id: raw["id"],
    subject: str(raw["subject"]),
    subjectLongName: str(raw["subjectLongName"]),
    title: str(raw["title"]),
    category,
    date,
    examId: id(raw["examId"]) ?? null,
    estimateGrade: num(raw["estimateGrade"]),
    estimatePercent: num(raw["estimatePercent"]),
    actualGrade: num(raw["actualGrade"]),
    actualPercent: num(raw["actualPercent"]),
    status: (statuses.includes(str(raw["status"]))
      ? raw["status"]
      : "done") as Grade["status"],
    source: str(raw["source"]) || "manual",
    lastResultPromptDate: num(raw["lastResultPromptDate"]),
    note: str(raw["note"]),
  };
}

function todo(value: unknown): Todo | undefined {
  const raw = obj(value);
  if (!raw || typeof raw["id"] !== "string" || !raw["id"]) return undefined;
  const checklist = Array.isArray(raw["checklist"])
    ? raw["checklist"].flatMap((step) => {
        const item = obj(step);
        return item
          ? [{ text: str(item["text"]), done: item["done"] === true }]
          : [];
      })
    : [];
  return {
    id: raw["id"],
    title: str(raw["title"]),
    createdAt: str(raw["createdAt"]) || new Date(0).toISOString(),
    done: raw["done"] === true,
    subject: optStr(raw["subject"]),
    due: optStr(raw["due"]),
    remindAt: optStr(raw["remindAt"]),
    doneAt: optStr(raw["doneAt"]),
    note: optStr(raw["note"]),
    checklist: checklist.length ? checklist : undefined,
    examId: id(raw["examId"]),
  };
}

export function encodeBackup(
  workspace: PersonalWorkspace,
  now?: Date,
): string {
  const map = <T>(values: Map<string, T>) => Object.fromEntries(values);
  const subjectKeys = new Map(
    [...workspace.subjectValues("gg:")].flatMap(([subject, v]) => {
      const parsed = key(v);
      return parsed ? [[subject, parsed] as [string, number[]]] : [];
    }),
  );
  const subjectWeights = new Map(
    [...workspace.subjectValues("gw:")].flatMap(([subject, v]) => {
      const parsed = weights(v);
      return parsed ? [[subject, parsed] as [string, GradeWeights]] : [];
    }),
  );
  const targets = new Map(
    [...workspace.subjectValues("gt:")].flatMap(([subject, v]) => {
      const parsed = num(v);
      return parsed === null ? [] : [[subject, parsed] as [string, number]];
    }),
  );
  return JSON.stringify(
    {
      format: backupFormat,
      version: backupVersion,
      ...(now ? { exportedAt: now.toISOString() } : {}),
      gradeBook: {
        entries: workspace.grades(),
        gradeKey: [...workspace.gradeKey()],
        defaultWeights: workspace.weights(),
        subjectWeights: map(subjectWeights),
        subjectGradeKeys: map(subjectKeys),
        dismissedExamIds: workspace.dismissedExams(),
        targetGrades: map(targets),
      },
      planner: {
        todos: workspace.todos(),
        notes: Object.fromEntries(workspace.notes()),
        homeworkDone: workspace.homeworkDoneIds(),
      },
    },
    null,
    2,
  );
}

/** Throws for anything that is not a Schulpult backup; also reads grade-only exports. */
export function decodeBackup(raw: string): BackupContents {
  if (raw.length > maxBackupBytes) throw new Error("backup too large");
  let decoded: unknown;
  try {
    decoded = JSON.parse(raw.trim().replace(/^\uFEFF/u, ""));
  } catch {
    throw new Error("not JSON");
  }
  const root = obj(decoded);
  if (!root) throw new Error("not an object");
  const book = obj(root["gradeBook"]) ?? (Array.isArray(root["entries"]) ? root : undefined);
  const planner = obj(root["planner"]);
  if (!book && !planner) throw new Error("empty");
  if (book && !Array.isArray(book["entries"])) throw new Error("no entries");

  const contents: BackupContents = {
    grades: [],
    subjectWeights: new Map(),
    subjectGradeKeys: new Map(),
    targetGrades: new Map(),
    dismissedExams: [],
    todos: [],
    notes: new Map(),
    homeworkDone: [],
    itemCount: 0,
  };
  if (book) {
    const entries = book["entries"] as unknown[];
    contents.grades = entries.flatMap((entry) => grade(entry) ?? []);
    contents.gradeKey = key(book["gradeKey"]);
    contents.defaultWeights = weights(book["defaultWeights"]);
    for (const [subject, v] of Object.entries(obj(book["subjectWeights"]) ?? {})) {
      const parsed = weights(v);
      if (subject && parsed) contents.subjectWeights.set(subject, parsed);
    }
    for (const [subject, v] of Object.entries(obj(book["subjectGradeKeys"]) ?? {})) {
      const parsed = key(v);
      if (subject && parsed) contents.subjectGradeKeys.set(subject, parsed);
    }
    for (const [subject, v] of Object.entries(obj(book["targetGrades"]) ?? {})) {
      const parsed = num(v);
      if (subject && parsed !== null && Number.isInteger(parsed) && parsed >= 1 && parsed <= 5)
        contents.targetGrades.set(subject, parsed);
    }
    const dismissed = book["dismissedExamIds"];
    if (Array.isArray(dismissed))
      contents.dismissedExams = dismissed.flatMap((v) => id(v) ?? []);
  }
  if (planner) {
    if (Array.isArray(planner["todos"]))
      contents.todos = planner["todos"].flatMap((t) => todo(t) ?? []);
    for (const [k, v] of Object.entries(obj(planner["notes"]) ?? {}))
      if (k && typeof v === "string" && v.trim()) contents.notes.set(k, v);
    if (Array.isArray(planner["homeworkDone"]))
      contents.homeworkDone = planner["homeworkDone"].flatMap((v) => id(v) ?? []);
  }
  contents.itemCount =
    contents.grades.length + contents.todos.length + contents.notes.size;
  return contents;
}

/** Imported entries win; settings the backup lacks stay as they are (like the Flutter app). */
export function applyBackup(
  workspace: PersonalWorkspace,
  contents: BackupContents,
): void {
  const writes: [string, unknown][] = [];
  for (const g of contents.grades) writes.push([`g:${g.id}`, g]);
  if (contents.gradeKey) writes.push(["gk:gradeKey", contents.gradeKey]);
  if (contents.defaultWeights)
    writes.push(["gk:defaultWeights", contents.defaultWeights]);
  for (const [s, v] of contents.subjectWeights) writes.push([`gw:${s}`, v]);
  for (const [s, v] of contents.subjectGradeKeys) writes.push([`gg:${s}`, v]);
  for (const [s, v] of contents.targetGrades) writes.push([`gt:${s}`, v]);
  for (const e of contents.dismissedExams) writes.push([`gd:${e}`, true]);
  for (const t of contents.todos) writes.push([`t:${t.id}`, t]);
  for (const [k, v] of contents.notes) writes.push([`n:${k}`, v]);
  for (const h of contents.homeworkDone) writes.push([`h:${h}`, true]);
  workspace.putMany(writes);
}

