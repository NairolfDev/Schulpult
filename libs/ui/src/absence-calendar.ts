import type { AbsenceContext, SchoolItem } from "./gateway";

type Range = { start: number; end: number };
type Slot = { start: number; end: number };
export interface AbsenceCalendar {
  year: Range;
  yearFallback: boolean;
  slots: Slot[];
  gridFallback: boolean;
  holidays: Range[];
  holidaysUnavailable: boolean;
}
const obj = (v: unknown): Record<string, unknown> =>
  v && typeof v === "object" && !Array.isArray(v)
    ? (v as Record<string, unknown>)
    : {};
const dateValue = (v: unknown): number => {
  const digits = String(v ?? "")
    .replace(/\D/g, "")
    .slice(0, 8);
  if (digits.length !== 8) return 0;
  const y = +digits.slice(0, 4),
    m = +digits.slice(4, 6),
    d = +digits.slice(6, 8);
  const result = Date.UTC(y, m - 1, d);
  const check = new Date(result);
  return check.getUTCFullYear() === y &&
    check.getUTCMonth() === m - 1 &&
    check.getUTCDate() === d
    ? result
    : 0;
};
export const absenceStamp = (date: number): number => {
  const d = new Date(date);
  return (
    d.getUTCFullYear() * 10000 + (d.getUTCMonth() + 1) * 100 + d.getUTCDate()
  );
};
const mins = (v: unknown) => {
  const n = Number(v);
  return Number.isInteger(n) && n >= 0 && n <= 2359 && n % 100 < 60
    ? Math.floor(n / 100) * 60 + (n % 100)
    : 0;
};
export function absenceCalendar(
  context: AbsenceContext,
  now = new Date(),
): AbsenceCalendar {
  const year = obj(context.schoolYear),
    range = obj(year["dateRange"]);
  let start = dateValue(year["startDate"] ?? range["start"]),
    end = dateValue(year["endDate"] ?? range["end"]);
  const yearFallback = !start || !end || end < start;
  if (yearFallback) {
    const y = now.getFullYear() - (now.getMonth() < 8 ? 1 : 0);
    start = Date.UTC(y, 8, 1);
    end = Date.UTC(y + 1, 6, 15);
  }
  const slots: Slot[] = [],
    seen = new Set<string>();
  for (const raw of Array.isArray(context.timegrid) ? context.timegrid : []) {
    const entry = obj(raw),
      units = Array.isArray(entry["timeUnits"]) ? entry["timeUnits"] : [entry];
    for (const value of units) {
      const slot = obj(value),
        a = mins(slot["startTime"]),
        b = mins(slot["endTime"]),
        key = `${String(slot["name"] ?? "")}|${a}|${b}`;
      if (b > a && !seen.has(key)) {
        seen.add(key);
        slots.push({ start: a, end: b });
      }
    }
  }
  const holidays: Range[] = [];
  for (const raw of Array.isArray(context.holidays) ? context.holidays : []) {
    const h = obj(raw),
      a = dateValue(h["startDate"]),
      b = dateValue(h["endDate"]);
    if (a && b >= a) holidays.push({ start: a, end: b });
  }
  return {
    year: { start, end },
    yearFallback,
    slots,
    gridFallback: !slots.length,
    holidays,
    holidaysUnavailable: !Array.isArray(context.holidays),
  };
}
export function absenceUnits(
  item: SchoolItem,
  calendar: AbsenceCalendar,
): number {
  const start = dateValue(item.date),
    parsedEnd = dateValue(item.endDate),
    end = parsedEnd >= start ? parsedEnd : start;
  if (!start) return 0;
  const startTime = mins(item.startTime),
    endTime = item.endTime ? mins(item.endTime) : 1440;
  let total = 0;
  for (
    let day = start, count = 0;
    day <= end && count < 400;
    day += 86400000, count++
  ) {
    const weekday = new Date(day).getUTCDay();
    if (
      !weekday ||
      weekday === 6 ||
      calendar.holidays.some((h) => h.start <= day && day <= h.end)
    )
      continue;
    const from = day === start ? startTime : 0,
      to = day === end ? endTime : 1440;
    if (to <= from) continue;
    if (calendar.gridFallback) {
      const overlap = Math.min(to, 1020) - Math.max(from, 480);
      if (overlap > 0) total += Math.max(1, Math.round(overlap / 50));
    } else
      for (const slot of calendar.slots) {
        const overlap = Math.min(to, slot.end) - Math.max(from, slot.start);
        if (overlap > 0 && overlap * 2 >= slot.end - slot.start) total++;
      }
  }
  return total;
}

export type AbsenceLevel = "none" | "low" | "elevated" | "high" | "critical";
/** Wie AbsenceSeverity.of in Flutter: Stufen ab 0, 0 %, 40 %, 75 % und 100 % der Grenze. */
export function absenceLevel(hours: number, threshold: number): AbsenceLevel {
  const ratio = threshold <= 0 ? 0 : hours / threshold;
  return hours <= 0
    ? "none"
    : ratio >= 1
      ? "critical"
      : ratio >= 0.75
        ? "high"
        : ratio >= 0.4
          ? "elevated"
          : "low";
}

/** Wie AbsenceStats.minutes in Flutter: mehrtägig 50 Min. je Einheit ohne Zeitraster, sonst Ende minus Beginn. */
export function absenceMinutes(item: SchoolItem): number {
  const start = dateValue(item.date),
    end = dateValue(item.endDate);
  if (end > start)
    return absenceUnits(item, {
      year: { start, end },
      yearFallback: false,
      slots: [],
      gridFallback: true,
      holidays: [],
      holidaysUnavailable: false,
    }) * 50;
  return Math.max(0, mins(item.endTime) - mins(item.startTime));
}

/** Ring wie AbsenceGauge: 270 Grad, Strichlängen für Spur und Füllung (Umfang 100). */
export function gaugeDash(hours: number, threshold: number) {
  const ratio = threshold <= 0 ? 0 : Math.min(1, Math.max(0, hours / threshold));
  return { track: 75, value: 75 * ratio };
}

/** Statusfarben wie AbsenceSeverity in Flutter (Grau, Grün, Gelb, Orange, Rot). */
export const GAUGE_COLORS: Record<AbsenceLevel, string> = {
  none: "var(--muted)",
  low: "var(--success)",
  elevated: "var(--k-roomChange)",
  high: "var(--k-substitution)",
  critical: "var(--k-cancelled)",
};
