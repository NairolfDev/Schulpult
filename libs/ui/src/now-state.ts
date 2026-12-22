import type { Lesson } from "./gateway";

const minutes = (hhmm: number) => Math.floor(hhmm / 100) * 60 + (hhmm % 100);
const stamp = (date: Date) => date.getFullYear() * 10000 + (date.getMonth() + 1) * 100 + date.getDate();
const byStart = (a: Lesson, b: Lesson) => a.date - b.date || a.startTime - b.startTime;

/** Was der Jetzt-Baustein zeigt; in jedem Look dasselbe. */
export type NowState =
  /** Eine Stunde läuft: Minuten bis zu ihrem Ende, `next` nur vom selben Tag. */
  | { kind: "lesson"; lesson: Lesson; next?: Lesson; minutes: number; progress: number }
  /** Vor der ersten Stunde oder Pause: Minuten bis zum Beginn von `next`. */
  | { kind: "wait"; next: Lesson; minutes: number }
  /** Heute kommt nichts mehr; `next` ist die erste Stunde des nächsten Schultags. */
  | { kind: "free"; next?: Lesson };

/** `lessons`: heute und die folgenden Tage. Ausgefallene Stunden zählen nie. */
export function nowState(lessons: Lesson[], now: Date): NowState {
  const today = stamp(now);
  const at = now.getHours() * 60 + now.getMinutes();
  const held = lessons.filter((l) => l.code !== "cancelled" && l.date >= today).sort(byStart);
  const day = held.filter((l) => l.date === today);
  const lesson = day.find((l) => minutes(l.startTime) <= at && at < minutes(l.endTime));
  if (lesson) {
    const start = minutes(lesson.startTime);
    const end = minutes(lesson.endTime);
    const progress = (at + now.getSeconds() / 60 - start) / (end - start);
    return { kind: "lesson", lesson, next: day.find((l) => l.startTime >= lesson.endTime), minutes: end - at, progress };
  }
  const next = day.find((l) => minutes(l.startTime) > at);
  if (next) return { kind: "wait", next, minutes: minutes(next.startTime) - at };
  return { kind: "free", next: held.find((l) => l.date > today) };
}

export interface DayRow {
  /** Gleichzeitige Stunden, die stattfindenden zuerst. */
  lessons: Lesson[];
  state: "past" | "now" | "future";
  /** „Du bist hier“: Anteil dieser Zeile, 1 in der Pause danach. */
  marker: number | null;
  /** Dauer in Minuten. */
  length: number;
}

/** Zeilen der Tagesliste eines Tages. */
export function dayRows(lessons: Lesson[], now: Date): DayRow[] {
  const groups: { lessons: Lesson[]; start: number; end: number }[] = [];
  for (const lesson of [...lessons].sort(byStart)) {
    const last = groups[groups.length - 1];
    const start = minutes(lesson.startTime);
    const end = minutes(lesson.endTime);
    if (last && start < last.end) {
      last.lessons.push(lesson);
      last.end = Math.max(last.end, end);
    } else groups.push({ lessons: [lesson], start, end });
  }
  const today = stamp(now);
  const date = lessons[0]?.date ?? today;
  const at = date < today ? Infinity : date > today ? -Infinity : now.getHours() * 60 + now.getMinutes();
  return groups.map((group, i) => {
    const state = at >= group.end ? "past" : at >= group.start ? "now" : "future";
    const next = groups[i + 1];
    const off = (l: Lesson) => Number(l.code === "cancelled");
    return {
      lessons: [...group.lessons].sort((a, b) => off(a) - off(b)),
      state,
      marker: state === "now" ? (at - group.start) / (group.end - group.start) : state === "past" && next && at < next.start ? 1 : null,
      length: group.end - group.start,
    };
  });
}

/** Breite der Tage im Wochenraster: so viele Teile, wie Stunden nebeneinander stehen. */
export const weekColumns = (columns: { lanes?: number }[][]): number[] => columns.map((day) => Math.max(1, ...day.map((item) => item.lanes ?? 1)));
