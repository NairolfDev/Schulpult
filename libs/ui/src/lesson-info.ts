import type { Lesson, LessonEntity, LessonInfo } from "./gateway";

export type LessonKind =
  | "cancelled"
  | "exam"
  | "substitution"
  | "roomChange"
  | "additional"
  | "special"
  | "regular";

/** The planned entry was replaced (substitute teacher, other room). */
export const replaced = (entity: LessonEntity): boolean =>
  !!entity.orgName && entity.orgName !== entity.name;

/** Same order as Flutter's `lessonKindOf`. */
export function lessonKind(lesson: Lesson): LessonKind {
  if (lesson.code === "cancelled") return "cancelled";
  if (lesson.lstype === "ex" || lesson.lstype === "exam") return "exam";
  if (
    lesson.teachers.some(replaced) ||
    (lesson.code === "irregular" && !!lesson.substText)
  )
    return "substitution";
  if (lesson.rooms.some(replaced)) return "roomChange";
  if (lesson.code === "irregular") return "additional";
  if (["oh", "sb", "bs"].includes(lesson.lstype ?? "")) return "special";
  return "regular";
}

export const subjectCode = (lesson: Lesson): string => lesson.subjects[0]?.name || "—";
export const subjectTitle = (lesson: Lesson): string => lesson.subjects[0]?.longName || subjectCode(lesson);
export const roomName = (lesson: Lesson): string => lesson.rooms[0]?.name ?? "";
export const teacherName = (lesson: Lesson, long: boolean): string => (long && lesson.teachers[0]?.longName) || lesson.teachers[0]?.name || "";
/** `805` wird `08:05`. */
export const clockText = (hhmm: number): string => `${String(Math.floor(hhmm / 100)).padStart(2, "0")}:${String(hhmm % 100).padStart(2, "0")}`;

export const dateStamp = (date: Date): number =>
  date.getFullYear() * 10000 + (date.getMonth() + 1) * 100 + date.getDate();

const minutes = (hhmm: number) => Math.floor(hhmm / 100) * 60 + (hhmm % 100);

/** Lessons that are not over yet, within `days` days, and not regular. */
export function upcomingChanges(lessons: Lesson[], now: Date, days = 7): Lesson[] {
  const today = dateStamp(now);
  const horizon = dateStamp(new Date(now.getFullYear(), now.getMonth(), now.getDate() + days));
  const nowMinutes = now.getHours() * 60 + now.getMinutes();
  return lessons
    .filter((lesson) => {
      const kind = lessonKind(lesson);
      if (kind === "regular" || kind === "special") return false;
      if (lesson.date > horizon || lesson.date < today) return false;
      return lesson.date > today || minutes(lesson.endTime) > nowMinutes;
    })
    .sort((a, b) => a.date - b.date || a.startTime - b.startTime);
}

export interface HolidayRange {
  /** UTC midnight, as in `AbsenceCalendar`. */
  start: number;
  end: number;
}

const utcStamp = (ms: number): number => {
  const d = new Date(ms);
  return d.getUTCFullYear() * 10000 + (d.getUTCMonth() + 1) * 100 + d.getUTCDate();
};

export interface HolidayInfo {
  range: HolidayRange;
  running: boolean;
  /** Weekdays from today up to the first free day, without holidays. */
  schoolDays: number;
}

/** Running or next holiday; hidden when it starts in more than 60 days (like Flutter). */
export function nextHoliday(holidays: HolidayRange[], now: Date): HolidayInfo | null {
  const today = dateStamp(now);
  let best: HolidayRange | undefined;
  for (const range of holidays) {
    if (utcStamp(range.end) < today) continue;
    if (!best || range.start < best.start) best = range;
  }
  if (!best) return null;
  const running = utcStamp(best.start) <= today;
  const first = new Date(best.start);
  const target = new Date(first.getUTCFullYear(), first.getUTCMonth(), first.getUTCDate());
  const from = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  if (!running && (target.getTime() - from.getTime()) / 86_400_000 > 60) return null;
  let schoolDays = 0;
  for (let day = from, guard = 0; day < target && guard < 800; guard++) {
    const stamp = dateStamp(day);
    const free = holidays.some((h) => utcStamp(h.start) <= stamp && stamp <= utcStamp(h.end));
    if (day.getDay() >= 1 && day.getDay() <= 5 && !free) schoolDays++;
    day = new Date(day.getFullYear(), day.getMonth(), day.getDate() + 1);
  }
  return { range: best, running, schoolDays };
}

/** `ABC (Long name)`; the long name first when `preferLong`. */
export function entityLabel(entity: LessonEntity, preferLong = false): string {
  const long = entity.longName && entity.longName !== entity.name ? entity.longName : "";
  if (!long) return entity.name;
  return preferLong ? `${long} (${entity.name})` : `${entity.name} (${long})`;
}

export function unreadCount(items: { isRead?: boolean }[]): number {
  return items.filter((item) => item.isRead === false).length;
}

const names = (list: LessonEntity[]) => list.map((e) => e.name).join("|");

/** Joins directly following identical lessons (double lessons), at most 10 minutes apart. */
export function mergeDoubles(lessons: Lesson[]): Lesson[] {
  const sorted = [...lessons].sort((a, b) => a.date - b.date || a.startTime - b.startTime);
  const result: Lesson[] = [];
  for (const lesson of sorted) {
    const last = result[result.length - 1];
    if (
      last &&
      last.date === lesson.date &&
      minutes(lesson.startTime) - minutes(last.endTime) <= 10 &&
      minutes(lesson.startTime) >= minutes(last.endTime) &&
      names(last.subjects) !== "" &&
      names(last.subjects) === names(lesson.subjects) &&
      names(last.teachers) === names(lesson.teachers) &&
      names(last.rooms) === names(lesson.rooms) &&
      (last.code ?? "") === (lesson.code ?? "") &&
      (last.lstype ?? "") === (lesson.lstype ?? "")
    )
      result[result.length - 1] = { ...last, endTime: lesson.endTime };
    else result.push(lesson);
  }
  return result;
}

const pad = (n: number) => String(n).padStart(2, "0");

/** Local `yyyy-mm-ddThh:mm:00` start and end of a lesson, as the calendar API wants them. */
export function lessonRange(lesson: Lesson): { start: string; end: string } {
  const d = String(lesson.date);
  const at = (hhmm: number) =>
    `${d.slice(0, 4)}-${d.slice(4, 6)}-${d.slice(6, 8)}T${pad(Math.floor(hhmm / 100))}:${pad(hhmm % 100)}:00`;
  return { start: at(lesson.startTime), end: at(lesson.endTime) };
}

const text = (v: unknown): string =>
  typeof v === "string" ? v.trim() : typeof v === "number" ? String(v) : "";
const objects = (v: unknown): Record<string, unknown>[] =>
  Array.isArray(v) ? v.filter((x): x is Record<string, unknown> => !!x && typeof x === "object" && !Array.isArray(x)) : [];

function files(v: unknown): LessonInfo["attachments"] {
  return objects(v)
    .map((a) => ({
      name: text(a["name"] ?? a["fileName"] ?? a["displayName"]),
      url: text(a["src"] ?? a["url"] ?? a["downloadUrl"] ?? a["link"]),
    }))
    .filter((a) => a.name || a.url);
}

/** First calendar entry of the answer, like Flutter's `getLessonExtraInfo`; null when there is none. */
export function lessonInfoFrom(value: unknown): LessonInfo | null {
  const root = value && typeof value === "object" ? (value as Record<string, unknown>) : {};
  const nested = root["data"] ?? value;
  const list = Array.isArray(nested)
    ? nested
    : ["calendarEntries", "entries", "items"]
        .map((k) => (nested && typeof nested === "object" ? (nested as Record<string, unknown>)[k] : undefined))
        .find(Array.isArray);
  const entry = objects(list)[0];
  if (!entry) return null;
  const homework: string[] = [];
  const attachments = files(entry["attachments"]);
  for (const hw of objects(entry["homeworks"])) {
    const line = [text(hw["text"]), text(hw["remark"])].filter(Boolean).join(" – ");
    if (line) homework.push(line);
    attachments.push(...files(hw["attachments"]));
  }
  return {
    topic: text(entry["teachingContent"] ?? entry["lessonTopic"] ?? entry["topic"]),
    homework,
    notes: text(entry["notesAll"] ?? entry["lessonInfo"]),
    attachments,
  };
}
