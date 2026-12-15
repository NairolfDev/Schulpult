import type { Grade, GradeCategory } from "./personal-workspace.ts";
import { isoDay, name, rows, dayNumber } from "./study-plan.ts";

/**
 * WebUntis grade import and exam questions like GradeCalculator.syncExams/applyUntisGrades/pendingPrompts
 * and UntisGrade.collect in Flutter. Entries stay in the Flutter GradeEntry format.
 */
export interface Mark {
  subject: string;
  date: number; // yyyymmdd
  grade: number;
  text: string;
  examType: string;
}

export interface GradePrompt {
  entry: Grade;
  isResult: boolean;
}

type Row = Record<string, unknown>;
const obj = (v: unknown): Row | undefined => (v && typeof v === "object" && !Array.isArray(v) ? (v as Row) : undefined);
const str = (v: unknown) => (v === null || v === undefined ? "" : String(v));

/** "2", "2,5", "2+" or "3-" (1..5); + counts 0.25 better, - 0.25 worse. */
export function parseMark(raw: string): number | null {
  const text = raw.trim();
  const number = Number(text.replace(",", ".").replace(/[^\d.]/gu, ""));
  if (!text || !Number.isFinite(number) || number < 1 || number > 5) return null;
  const clamp = (v: number) => Math.min(5, Math.max(1, v));
  if (text.endsWith("+")) return clamp(number - 0.25);
  if (text.endsWith("-") || text.endsWith("–")) return clamp(number + 0.25);
  return number;
}

/** Like GradeCategory.infer. */
export function inferCategory(text: string): GradeCategory {
  const t = text.toLowerCase();
  if (t.includes("schularbeit") || /\bsa\b/u.test(t) || t.includes("klausur")) return "schoolwork";
  if (/mündlich|muendlich|wiederholung|oral/u.test(t)) return "oral";
  if (t.includes("projekt") || t.includes("project")) return "project";
  if (/hausübung|hü|homework/u.test(t)) return "homework";
  if (t.includes("mitarbeit") || t.includes("participation")) return "participation";
  return "test";
}

function examMark(grade: unknown): string {
  const g = obj(grade);
  if (g) return str(obj(g["mark"])?.["name"] ?? (g["name"] || g["markDisplayValue"])).trim();
  return str(grade).trim();
}

/** Grade of an exam (exams?withGrades=true); null without a usable grade. */
export function markFromExam(exam: Row): Mark | null {
  const grade = parseMark(examMark(exam["grade"]));
  const subject = name(exam["subject"]).trim();
  const day = isoDay(exam["date"] || exam["examDate"]);
  if (grade === null || !subject || !day) return null;
  return { subject: subject.toUpperCase(), date: dayNumber(day), grade, text: str(exam["name"]), examType: str(exam["examType"]) };
}

function subjectOf(raw: unknown): string {
  if (typeof raw === "string") return raw.split(",")[0].trim();
  if (Array.isArray(raw)) return raw.length ? subjectOf(raw[0]) : "";
  const o = obj(raw);
  return o ? str(o["name"] ?? o["shortName"] ?? o["subjects"] ?? "").split(",")[0].trim() : "";
}

function markValue(mark: unknown): number | null {
  if (typeof mark === "number") return mark;
  if (typeof mark === "string") {
    const n = Number(mark.replace(",", ".").replace(/[^\d.]/gu, ""));
    return mark.trim() && Number.isFinite(n) ? n : null;
  }
  const m = obj(mark);
  if (!m) return null;
  const display = m["markDisplayValue"];
  if (typeof display === "number" && display > 0) return display;
  const byName = Number(str(m["name"]).replace(",", "."));
  if (str(m["name"]).trim() && Number.isFinite(byName)) return byName;
  const raw = m["markValue"];
  return typeof raw === "number" && raw > 0 ? (raw > 10 ? raw / 100 : raw) : null;
}

/** Searches any JSON for objects with mark + date; the subject is inherited from surrounding lesson objects. */
export function collectMarks(json: unknown): Mark[] {
  const result: Mark[] = [];
  const walk = (node: unknown, inherited: string, depth: number): void => {
    if (depth > 30) return;
    if (Array.isArray(node)) {
      for (const item of node) walk(item, inherited, depth + 1);
      return;
    }
    const n = obj(node);
    if (!n) return;
    let subject = inherited;
    const lesson = obj(n["lesson"]);
    if (lesson) subject = subjectOf(lesson["subjects"] ?? lesson["subject"]) || subject;
    subject = subjectOf(n["subject"]) || subject;
    if ("mark" in n && n["date"] !== null && n["date"] !== undefined) {
      const value = markValue(n["mark"]);
      const date = Number(str(n["date"]).replaceAll("-", "").padEnd(8, "0").slice(0, 8)) || 0;
      if (value !== null && value >= 1 && value <= 5 && subject) {
        const type = n["examType"];
        const t = obj(type);
        result.push({
          subject: subject.toUpperCase(),
          date,
          grade: value,
          text: str(n["text"]),
          examType: t ? str(t["longname"] || t["name"]) : str(type),
        });
      }
    }
    for (const value of Object.values(n)) if (value && typeof value === "object") walk(value, subject, depth + 1);
  };
  walk(json, "", 0);
  return result;
}

const stamp = (d: Date) => {
  const p = (v: number, l = 2) => String(v).padStart(l, "0");
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}.${p(d.getMilliseconds(), 3)}`;
};
const localDay = (iso: string) => new Date(`${iso}T00:00:00`);
const dateDay = (entry: Grade) => isoDay(entry.date);
const hasResult = (e: Grade) => e.actualGrade != null || e.actualPercent != null;

function textHash(text: string): number {
  let h = 0;
  for (const c of text) h = (Math.imul(h, 31) + c.charCodeAt(0)) | 0;
  return h;
}

function base(id: string, subject: string, longNames: Record<string, string>, category: GradeCategory, title: string, date: string, status: Grade["status"], source: string): Grade {
  return { id, subject, subjectLongName: longNames[subject] ?? "", category, title, date, status, source, note: "" };
}

/** Finished exams that are not in the grade book yet: entry "awaiting estimate". */
export function newExamEntries(entries: Grade[], dismissed: Set<number>, exams: unknown, now: Date, longNames: Record<string, string> = {}): Grade[] {
  const tracked = new Set(entries.flatMap((e) => (e.examId ? [e.examId] : [])));
  const created: Grade[] = [];
  for (const exam of rows(exams, "exams", "items", "rows")) {
    const id = Number(exam["id"]) || 0;
    const day = isoDay(exam["date"] || exam["examDate"]);
    const subject = name(exam["subject"]).trim().toUpperCase();
    if (!id || tracked.has(id) || dismissed.has(id) || !day || !subject) continue;
    const endTime = Number(exam["endTime"]) || 0;
    const end = localDay(day);
    end.setHours(Math.min(23, Math.floor(endTime / 100)), Math.min(59, endTime % 100));
    if (end.getTime() > now.getTime()) continue;
    const entry = base(`exam-${id}`, subject, longNames, inferCategory(`${str(exam["examType"])} ${str(exam["name"])}`),
      str(exam["name"]) || str(exam["examType"]), stamp(end), "awaitingEstimate", "exam");
    entry.examId = id;
    created.push(entry);
    tracked.add(id);
  }
  return created;
}

/** Writes released grades: same subject on the same day fills an entry without result, else a new entry. Returns changed entries only. */
export function applyMarks(entries: Grade[], marks: Mark[], longNames: Record<string, string> = {}): Grade[] {
  const working = entries.map((e) => ({ ...e }));
  const changed = new Map<string, Grade>();
  for (const mark of marks) {
    const subject = mark.subject.trim().toUpperCase();
    if (!subject || !mark.date || mark.grade <= 0) continue;
    const id = `wu-${subject}-${mark.date}-${textHash(mark.text)}`;
    const match = working.find((e) => e.id === id || (e.subject === subject && dayNumber(dateDay(e) || "0") === mark.date && e.status !== "skipped"));
    if (match) {
      if (hasResult(match)) continue;
      match.actualGrade = mark.grade;
      match.status = "done";
      changed.set(match.id, match);
      continue;
    }
    const iso = isoDay(mark.date);
    if (!iso) continue;
    const created = base(id, subject, longNames, inferCategory(`${mark.examType} ${mark.text}`), mark.text || mark.examType, `${iso}T00:00:00.000`, "done", "webuntis");
    created.actualGrade = mark.grade;
    working.push(created);
    changed.set(id, created);
  }
  return [...changed.values()];
}

/** New exam entries, then grades from exams and gradeList. Returns the entries to save. */
export function importChanges(entries: Grade[], dismissed: Set<number>, exams: unknown, grades: unknown, now: Date, longNames: Record<string, string> = {}): Grade[] {
  const created = newExamEntries(entries, dismissed, exams, now, longNames);
  const marks = [...rows(exams, "exams", "items", "rows").flatMap((e) => markFromExam(e) ?? []), ...collectMarks(grades)];
  const merged = applyMarks([...entries, ...created], marks, longNames);
  const byId = new Map<string, Grade>();
  for (const e of created) byId.set(e.id, e);
  for (const e of merged) byId.set(e.id, e);
  return [...byId.values()];
}

export interface PromptLesson {
  date: number;
  startTime: number;
  subject: string;
  cancelled: boolean;
}

/** Estimate after the exam; result only after a later lesson of the subject (and after the last "not returned yet"). */
export function pendingPrompts(entries: Grade[], lessons: PromptLesson[], now: Date): GradePrompt[] {
  const today = dayNumber(isoDay(stamp(now)));
  const clock = now.getHours() * 100 + now.getMinutes();
  const prompts: GradePrompt[] = [];
  for (const entry of entries) {
    const day = dateDay(entry);
    if (!day) continue;
    const date = new Date(entry.date.length > 10 ? entry.date : `${entry.date}T00:00:00`);
    if (entry.status === "awaitingEstimate" && date.getTime() <= now.getTime()) prompts.push({ entry, isResult: false });
    else if (entry.status === "awaitingResult") {
      const asked = entry.lastResultPromptDate ?? null;
      const after = lessons.some((l) => {
        if (l.cancelled || l.subject.toUpperCase() !== entry.subject) return false;
        const lessonDay = isoDay(l.date);
        if (!lessonDay) return false;
        const start = localDay(lessonDay);
        start.setHours(Math.floor(l.startTime / 100), l.startTime % 100);
        return start.getTime() > date.getTime() && !(l.date > today || (l.date === today && l.startTime > clock)) && (asked === null || l.date > asked);
      });
      if (after) prompts.push({ entry, isResult: true });
    }
  }
  return prompts.sort((a, b) => a.entry.date.localeCompare(b.entry.date));
}

/** Answer to a question; estimate → awaiting result (or done), result → done. */
export function answerPrompt(entry: Grade, isResult: boolean, grade: number | null, percent: number | null): Grade {
  const copy = { ...entry };
  if (isResult) {
    if (grade !== null) copy.actualGrade = grade;
    if (percent !== null) copy.actualPercent = percent;
  } else {
    if (grade !== null) copy.estimateGrade = grade;
    if (percent !== null) copy.estimatePercent = percent;
  }
  copy.status = isResult || hasResult(copy) ? "done" : "awaitingResult";
  return copy;
}

export const notReturned = (entry: Grade, now: Date): Grade => ({ ...entry, lastResultPromptDate: dayNumber(isoDay(stamp(now))) });
export const skipEntry = (entry: Grade): Grade => ({ ...entry, status: "skipped" });
