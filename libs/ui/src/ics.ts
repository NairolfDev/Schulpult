import type { EduEvent } from "./edu-extras";
import type { SchoolItem } from "./gateway";

export interface IcsInput {
  exams: SchoolItem[];
  homeworks: SchoolItem[];
  eduEvents?: EduEvent[];
  language?: "de" | "en";
  stamp?: Date;
  timeZone?: string;
}

const two = (n: number) => String(n).padStart(2, "0");
const day = (n: number) => String(n).padStart(8, "0");
const valid = (n: number) => Number.isInteger(n) && n >= 20000101 && n <= 29991231;
const utc = (d: Date) =>
  `${d.getUTCFullYear()}${two(d.getUTCMonth() + 1)}${two(d.getUTCDate())}T${two(d.getUTCHours())}${two(d.getUTCMinutes())}${two(d.getUTCSeconds())}Z`;

export const icsEscape = (v: string) =>
  v.replace(/\\/g, "\\\\").replace(/;/g, "\;").replace(/,/g, "\\,").replace(/\r?\n/g, "\\n");

/** RFC 5545 folding at 75 octets, never inside a UTF-8 character. */
export function icsFold(line: string): string {
  const enc = new TextEncoder();
  const out: string[] = [];
  let cur = "";
  let size = 0;
  for (const ch of line) {
    const n = enc.encode(ch).length;
    const max = out.length ? 74 : 75; // continuation lines start with a space
    if (size + n > max) {
      out.push(cur);
      cur = "";
      size = 0;
    }
    cur += ch;
    size += n;
  }
  out.push(cur);
  return out.join("\r\n ");
}

function nextDay(n: number): number {
  const d = new Date(Date.UTC(Math.floor(n / 10000), Math.floor((n % 10000) / 100) - 1, n % 100 + 1));
  return d.getUTCFullYear() * 10000 + (d.getUTCMonth() + 1) * 100 + d.getUTCDate();
}
const time = (n: number) => `${two(Math.floor(n / 100))}${two(n % 100)}00`;
const validTime = (n: unknown): n is number =>
  typeof n === "number" && Number.isInteger(n) && n >= 0 && n % 100 < 60 && n < 2400;

/** Exams, homework due dates and Eduvidual events as an iCalendar file (CRLF lines). */
export function buildIcs(input: IcsInput): string {
  const de = (input.language ?? "de") === "de";
  const zone = input.timeZone ?? "Europe/Vienna";
  const stamp = utc(input.stamp ?? new Date());
  const lines = [
    "BEGIN:VCALENDAR",
    "VERSION:2.0",
    "PRODID:-//Schulpult//Planer//DE",
    "CALSCALE:GREGORIAN",
    "METHOD:PUBLISH",
    "X-WR-CALNAME:Schulpult",
    `X-WR-TIMEZONE:${zone}`,
  ];
  const seen = new Set<string>();
  const event = (uid: string, rows: string[], alarm?: string) => {
    if (seen.has(uid)) return;
    seen.add(uid);
    lines.push("BEGIN:VEVENT", `UID:${uid}@schulpult`, `DTSTAMP:${stamp}`, ...rows);
    if (alarm) lines.push("BEGIN:VALARM", "ACTION:DISPLAY", `DESCRIPTION:${icsEscape(alarm)}`, "TRIGGER:-PT1440M", "END:VALARM");
    lines.push("END:VEVENT");
  };
  const text = (k: string, v: string) => (v ? [`${k}:${icsEscape(v)}`] : []);

  for (const e of input.exams) {
    const date = Number(e.date);
    if (!valid(date)) continue;
    const timed = validTime(e.startTime) && validTime(e.endTime) && e.endTime > e.startTime;
    const title = `★ ${e.title}`;
    event(
      `exam-${e.id}-${date}`,
      [
        ...(timed
          ? [`DTSTART;TZID=${zone}:${day(date)}T${time(e.startTime!)}`, `DTEND;TZID=${zone}:${day(date)}T${time(e.endTime!)}`]
          : [`DTSTART;VALUE=DATE:${day(date)}`, `DTEND;VALUE=DATE:${day(nextDay(date))}`]),
        ...text("SUMMARY", title),
        ...text("DESCRIPTION", e.description ?? ""),
      ],
      timed ? title : undefined,
    );
  }
  for (const h of input.homeworks) {
    const date = Number(h.date);
    if (!valid(date)) continue;
    event(`homework-${h.id}-${date}`, [
      `DTSTART;VALUE=DATE:${day(date)}`,
      `DTEND;VALUE=DATE:${day(nextDay(date))}`,
      ...text("SUMMARY", `${de ? "Hausübung" : "Homework"}: ${h.title}`),
      ...text("DESCRIPTION", h.description ?? ""),
    ]);
  }
  for (const e of input.eduEvents ?? []) {
    if (!Number.isFinite(e.at) || e.at <= 0) continue;
    const start = new Date(e.at);
    if (Number.isNaN(start.getTime())) continue;
    event(`edu-${e.id}-${e.at}`, [
      `DTSTART:${utc(start)}`,
      `DTEND:${utc(new Date(e.at + 3_600_000))}`,
      ...text("SUMMARY", `Eduvidual: ${e.title}`),
      ...text("DESCRIPTION", [e.course, e.module].filter(Boolean).join("\n")),
    ]);
  }
  lines.push("END:VCALENDAR");
  return lines.map(icsFold).join("\r\n") + "\r\n";
}
