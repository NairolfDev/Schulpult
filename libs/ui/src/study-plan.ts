import type { Todo } from "./personal-workspace.ts";

/** Exams, study plan and class book like PlannerLogic and tasks_screen.dart in Flutter. */
export interface Exam {
  id: number;
  date: string; // YYYY-MM-DD
  start: number;
  end: number;
  subject: string;
  title: string;
  text: string;
  rooms: string;
}

export interface ClassbookEntry {
  id: number;
  date: string; // YYYY-MM-DD or ""
  subject: string;
  category: string;
  text: string;
}

type Row = Record<string, unknown>;

export function rows(value: unknown, ...keys: string[]): Row[] {
  const wrapper = value && typeof value === "object" && !Array.isArray(value) ? (value as Row) : {};
  const list = Array.isArray(value)
    ? value
    : (keys.map((key) => wrapper[key]).find(Array.isArray) as unknown[] | undefined) ?? [];
  return list.filter((item): item is Row => !!item && typeof item === "object" && !Array.isArray(item));
}

/** `20261125`, 20261125 or `2026-11-25T08:00` → `2026-11-25`; anything else → "". */
export function isoDay(raw: unknown): string {
  const text = String(raw ?? "").trim();
  const compact = /^(\d{4})(\d{2})(\d{2})$/u.exec(text);
  const dashed = /^(\d{4})-(\d{2})-(\d{2})/u.exec(text);
  const m = compact ?? dashed;
  if (!m) return "";
  const iso = `${m[1]}-${m[2]}-${m[3]}`;
  const d = new Date(`${iso}T00:00:00Z`);
  return Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== iso ? "" : iso;
}

export function name(value: unknown): string {
  if (typeof value === "string") return value;
  if (value && typeof value === "object") {
    const r = value as Row;
    return String(r["name"] || r["longName"] || "");
  }
  return "";
}

export function dayNumber(iso: string): number {
  return Number(iso.replaceAll("-", ""));
}

/** Like UntisExam.fromJson; rows without a valid date are skipped. Sorted by date, then start. */
export function parseExams(value: unknown): Exam[] {
  return rows(value, "exams", "items", "rows")
    .flatMap((r) => {
      const date = isoDay(r["date"] || r["examDate"]);
      if (!date) return [];
      const subject = name(r["subject"]);
      const label = String(r["name"] || r["examType"] || "");
      const rooms = (Array.isArray(r["rooms"]) ? r["rooms"] : []).map(name).filter(Boolean).join(", ");
      return [
        {
          id: Number(r["id"]) || 0,
          date,
          start: Number(r["startTime"]) || 0,
          end: Number(r["endTime"]) || 0,
          subject,
          title: [subject, label].filter(Boolean).join(" · "),
          text: String(r["text"] ?? ""),
          rooms,
        },
      ];
    })
    .sort((a, b) => a.date.localeCompare(b.date) || a.start - b.start);
}

/** Upcoming ascending, past (at most 20) descending. */
export function splitExams(exams: Exam[], today: string): { upcoming: Exam[]; past: Exam[] } {
  return {
    upcoming: exams.filter((e) => e.date >= today),
    past: exams.filter((e) => e.date < today).sort((a, b) => b.date.localeCompare(a.date)).slice(0, 20),
  };
}

const MS_DAY = 86_400_000;
const dayIndex = (iso: string) => Math.round(Date.parse(`${iso}T00:00:00Z`) / MS_DAY);
const addDays = (iso: string, n: number) => new Date((dayIndex(iso) + n) * MS_DAY).toISOString().slice(0, 10);

/** Like PlannerLogic.studyDays: evenly spread, last session the day before; empty if the exam is today or past. */
export function studyDays(today: string, exam: string, sessions = 4): string[] {
  const days = dayIndex(exam) - dayIndex(today);
  if (!(days > 0)) return [];
  const n = Math.min(Math.max(sessions, 1), days);
  const result: string[] = [];
  for (let i = 0; i < n; i++) {
    const d = addDays(today, Math.floor(((i + 1) * days) / n) - 1);
    if (result.at(-1) !== d) result.push(d);
  }
  return result;
}

export function hasPlan(todos: Todo[], examId: number): boolean {
  return todos.some((todo) => todo.examId === examId);
}

/** Tasks in the Flutter TodoItem format; the last step is "wiederholen". */
export function planTodos(
  exam: Exam,
  today: string,
  now: Date,
  english: boolean,
  newId: () => string = () => crypto.randomUUID(),
): Todo[] {
  const days = studyDays(today, exam.date);
  const subject = exam.subject;
  return days.map((day, i) => {
    const last = i === days.length - 1 && days.length > 1;
    const title = last
      ? english ? `${subject}: final review` : `${subject}: wiederholen`
      : english ? `${subject}: study (${i + 1}/${days.length})` : `${subject}: lernen (${i + 1}/${days.length})`;
    return {
      id: newId(),
      title,
      subject,
      due: `${day}T00:00:00.000`,
      ...(exam.text.trim() ? { note: exam.text } : {}),
      done: false,
      examId: exam.id,
      createdAt: now.toISOString(),
    };
  });
}

/** getClassregEvents: `subjectname`/`reason` from JSON-RPC, newest first. */
export function parseClassbook(value: unknown): ClassbookEntry[] {
  return rows(value, "events", "items", "rows")
    .map((r) => {
      const cat = r["category"];
      const category =
        (cat && typeof cat === "object" ? name(cat) || String((cat as Row)["label"] ?? "") : typeof cat === "string" ? cat : "") ||
        String(r["reason"] ?? "");
      return {
        id: Number(r["id"]) || 0,
        date: isoDay(r["date"]),
        subject: name(r["subject"]) || String(r["subjectname"] ?? ""),
        category,
        text: String(r["text"] ?? ""),
      };
    })
    .sort((a, b) => b.date.localeCompare(a.date));
}

/** Class book entries for an exam's subject (case-insensitive), newest first. */
export function classbookFor(entries: ClassbookEntry[], exam: Exam): ClassbookEntry[] {
  const subject = exam.subject.trim().toLowerCase();
  return subject ? entries.filter((e) => e.subject.trim().toLowerCase() === subject) : [];
}
