import type { EduEvent } from "./edu-extras.ts";
import type { SchoolItem, SchoolSummary } from "./gateway";

export interface Reminder {
  id: string;
  kind: "exam" | "homework";
  title: string;
  /** yyyymmdd */
  date: number;
  /** Days from today; 0 = today. */
  days: number;
}

export interface ReminderOptions {
  exams: boolean;
  homework: boolean;
  /** Reminds this many days ahead (Flutter's `remindExamDays`). */
  examDays: number;
}

function dayNumber(stamp: number): number {
  return Date.UTC(Math.floor(stamp / 10000), Math.floor((stamp % 10000) / 100) - 1, stamp % 100) / 86_400_000;
}

function collect(items: SchoolItem[], kind: Reminder["kind"], from: number, to: number, today: number, out: Reminder[]) {
  for (const item of items) {
    const date = Number(item.date);
    if (!Number.isInteger(date) || date < 20000101 || date > 29991231) continue;
    const days = dayNumber(date) - dayNumber(today);
    if (days >= from && days <= to) out.push({ id: `${kind}:${item.id}:${date}`, kind, title: item.title, date, days });
  }
}

/** Reminders look this many days ahead, across week boundaries. */
export const LOOKAHEAD_DAYS = 14;

/** The loaded week plus a look-ahead; an item present in both is kept once. */
export function mergeSummaries(a: SchoolSummary, b?: SchoolSummary): SchoolSummary {
  const join = (x: SchoolItem[], y: SchoolItem[] = []) => {
    const seen = new Set<string>();
    return [...x, ...y].filter((item) => {
      const key = `${item.id}:${item.date}`;
      return !seen.has(key) && !!seen.add(key);
    });
  };
  return { lessons: a.lessons, exams: join(a.exams, b?.exams), homeworks: join(a.homeworks, b?.homeworks) };
}

/**
 * Exams within `examDays` days and homework due today or tomorrow, nearest first.
 * Pass the look-ahead merged in with {@link mergeSummaries} to cover week boundaries.
 */
export function dueReminders(summary: SchoolSummary, options: ReminderOptions, today: number): Reminder[] {
  const out: Reminder[] = [];
  if (options.exams) collect(summary.exams, "exam", 0, Math.max(0, options.examDays), today, out);
  if (options.homework) collect(summary.homeworks, "homework", 0, 1, today, out);
  return out.sort((a, b) => a.days - b.days);
}

/** Open Eduvidual deadlines due today or tomorrow; announced like homework. */
export function dueDeadlines(events: EduEvent[], now: Date): Reminder[] {
  const stamp = (d: Date) => d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate();
  return events.flatMap((event) => {
    const date = stamp(new Date(event.at)), days = dayNumber(date) - dayNumber(stamp(now));
    if (event.at <= now.getTime() || days > 1) return [];
    return [{ id: `edu:${event.id}:${date}`, kind: "homework" as const, title: event.course ? `${event.title} (${event.course})` : event.title, date, days }];
  });
}

/** Reminders not yet in `shown`; each id is announced once. Returns the new ones. */
export function unseen(all: Reminder[], shown: ReadonlySet<string>): Reminder[] {
  return all.filter((r) => !shown.has(r.id));
}

/** The shell and the desktop backend check for due reminders this often (ms). */
export const REMIND_INTERVAL_MS = 15 * 60_000;
