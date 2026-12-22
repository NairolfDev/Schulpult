import type { Lesson } from "./gateway";

/** Cool hues only (same palette as the Flutter app), so subjects never look like a status. */
const HUES: [string, string, string, string][] = [
  // light stripe, light text, dark stripe, dark text
  ["#2563EB", "#1E3A8A", "#60A5FA", "#BFDBFE"],
  ["#0284C7", "#0C4A6E", "#38BDF8", "#BAE6FD"],
  ["#0891B2", "#164E63", "#22D3EE", "#A5F3FC"],
  ["#0D9488", "#134E4A", "#2DD4BF", "#99F6E4"],
  ["#059669", "#064E3B", "#34D399", "#A7F3D0"],
  ["#16A34A", "#14532D", "#4ADE80", "#BBF7D0"],
  ["#65A30D", "#365314", "#A3E635", "#D9F99D"],
  ["#475569", "#1E293B", "#94A3B8", "#E2E8F0"],
  ["#78716C", "#292524", "#A8A29E", "#E7E5E4"],
];

/** FNV-1a over UTF-16 code units, identical to the Flutter `_fnv1a`. */
export function fnv1a(input: string): number {
  let hash = 0x811c9dc5;
  for (let i = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash;
}

/** Stable colour index of a subject; empty subjects get slate. */
export function subjectHue(subject: string): number {
  const key = subject.trim().toUpperCase();
  return key ? fnv1a(key) % HUES.length : 7;
}

/** Stripe and text colour of a subject for the light or dark theme. */
export function subjectColors(subject: string, dark: boolean): { stripe: string; text: string } {
  const hue = HUES[subjectHue(subject)];
  return dark ? { stripe: hue[2], text: hue[3] } : { stripe: hue[0], text: hue[1] };
}

const minutes = (hhmm: number) => Math.floor(hhmm / 100) * 60 + (hhmm % 100);

export interface GridLesson {
  lesson: Lesson;
  /** 1-based grid row of the first period. */
  row: number;
  span: number;
  /** Nur bei gleichzeitigen Stunden: 0-basierte Spur und Anzahl der Spuren nebeneinander. */
  lane?: number;
  lanes?: number;
}

export interface GridLayout {
  /** Start time (hhmm) of every period row. */
  slots: number[];
  /** Same length as `days`. */
  columns: GridLesson[][];
}

/** Rows are the distinct start times of the whole week; longer lessons span several rows. */
export function layoutWeek(days: Lesson[][]): GridLayout {
  const slots = [...new Set(days.flat().map((l) => l.startTime))].sort((a, b) => a - b);
  const columns = days.map((day) =>
    sideBySide(day.map((lesson) => {
      const first = slots.indexOf(lesson.startTime);
      let span = 0;
      for (let i = first; i < slots.length && slots[i] < lesson.endTime; i++) span++;
      return { lesson, row: first + 1, span: Math.max(1, span) };
    })),
  );
  return { slots, columns };
}

/** Verteilt Stunden, die sich überschneiden, auf Spuren nebeneinander. */
function sideBySide(day: GridLesson[]): GridLesson[] {
  let group: GridLesson[] = [];
  let ends: number[] = [];
  const close = () => {
    if (ends.length > 1) for (const item of group) item.lanes = ends.length;
    else for (const item of group) delete item.lane;
    group = [];
    ends = [];
  };
  for (const item of [...day].sort((a, b) => a.row - b.row || b.span - a.span)) {
    if (ends.every((end) => end <= item.row)) close();
    const free = ends.findIndex((end) => end <= item.row);
    item.lane = free < 0 ? ends.length : free;
    ends[item.lane] = item.row + item.span;
    group.push(item);
  }
  close();
  return day;
}

/** 0..1 share of the lesson that is over at `now`; null when it is not running. */
export function lessonProgress(lesson: Lesson, today: number, now: Date): number | null {
  if (lesson.date !== today) return null;
  const at = now.getHours() * 60 + now.getMinutes() + now.getSeconds() / 60;
  const start = minutes(lesson.startTime);
  const end = minutes(lesson.endTime);
  return at >= start && at < end ? (at - start) / (end - start) : null;
}

/** Minutes until the lesson ends, at least 1. */
export function minutesLeft(lesson: Lesson, now: Date): number {
  return Math.max(1, minutes(lesson.endTime) - (now.getHours() * 60 + now.getMinutes()));
}

/** Two-letter initials for the avatar circle. */
export function initials(name: string): string {
  const parts = name.trim().split(/[\s._@-]+/).filter(Boolean);
  return ((parts[0]?.[0] ?? "") + (parts.length > 1 ? parts[parts.length - 1][0] : "")).toUpperCase() || "?";
}

/** ISO calendar week. */
export function isoWeek(date: Date): number {
  const d = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()));
  d.setUTCDate(d.getUTCDate() + 4 - (d.getUTCDay() || 7));
  return Math.ceil(((d.getTime() - Date.UTC(d.getUTCFullYear(), 0, 1)) / 86400000 + 1) / 7);
}

export function greetingKey(date: Date): "morning" | "day" | "evening" {
  const h = date.getHours();
  return h < 11 ? "morning" : h < 18 ? "day" : "evening";
}

/** Public WebUntis school search answer (`result.schools` or the bare list) to the entries the picker needs. */
export function parseSchools(value: unknown): { server: string; loginName: string; displayName: string; address: string }[] {
  const root = value as { result?: { schools?: unknown } } | null;
  const list = Array.isArray(value) ? value : root?.result?.schools;
  if (!Array.isArray(list)) return [];
  const text = (v: unknown) => (typeof v === "string" ? v : "");
  return list
    .map((s: Record<string, unknown>) => ({
      server: text(s?.server),
      loginName: text(s?.loginName),
      displayName: text(s?.displayName) || text(s?.loginName),
      address: text(s?.address),
    }))
    .filter((s) => s.server && s.loginName);
}
