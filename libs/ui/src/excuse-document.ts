import type { SchoolItem } from "./gateway";

export type ExcuseLang = "de" | "en";

export interface ExcuseProfile {
  name: string;
  className: string;
  classTeacher: string;
  school: string;
  address: string;
  selfAuthorized: boolean;
}

export interface ExcuseInput {
  profile: ExcuseProfile;
  items: SchoolItem[];
  /** Units from the real timegrid; without it minutes / 50 is used, like Flutter. */
  unitsOf?: (item: SchoolItem) => number;
  /** Free reason text; replaces the reasons of the entries when not empty. */
  reason: string;
  /** School year start and end as yyyymmdd, used when no entries are printed. */
  yearStart: number;
  yearEnd: number;
  issued: Date;
  lang: ExcuseLang;
}

export interface ExcuseDay {
  date: number;
  units: number;
  minutes: number;
  reason: string;
}

const text = {
  de: {
    title: "Entschuldigung über das Fernbleiben vom Unterricht",
    year: "Schuljahr",
    name: "Name",
    cls: "Klasse",
    teacher: "Klassenlehrkraft",
    date: "Datum",
    units: "Schulstd.",
    missed: "Fehlstd.",
    reason: "Abwesenheitsgrund",
    sum: "Summe",
    signSelf: "Unterschrift (eigenberechtigt)",
    signGuardian: "Unterschrift Erziehungsberechtigte/r",
    page: "Seite",
    file: "Entschuldigung",
  },
  en: {
    title: "Excuse for absence from classes",
    year: "School year",
    name: "Name",
    cls: "Class",
    teacher: "Class teacher",
    date: "Date",
    units: "Periods",
    missed: "Missed",
    reason: "Reason for absence",
    sum: "Total",
    signSelf: "Signature (of legal age)",
    signGuardian: "Signature of parent or guardian",
    page: "Page",
    file: "Excuse",
  },
} as const;

const stamp = (v: unknown): { y: number; m: number; d: number } | null => {
  const s = String(v ?? "");
  if (!/^\d{8}$/.test(s)) return null;
  return { y: +s.slice(0, 4), m: +s.slice(4, 6), d: +s.slice(6, 8) };
};
const pad = (n: number) => String(n).padStart(2, "0");
export const excuseDate = (v: unknown): string => {
  const p = stamp(v);
  return p ? `${pad(p.d)}.${pad(p.m)}.${p.y}` : "";
};
const mins = (v: unknown) => {
  const n = Number(v);
  return Number.isFinite(n) ? Math.floor(n / 100) * 60 + (n % 100) : 0;
};
const hm = (total: number) => `${Math.floor(total / 60)}:${pad(total % 60)}`;

/** Groups by start day (like Flutter), sorted by date. */
export function excuseDays(
  items: SchoolItem[],
  unitsOf?: (item: SchoolItem) => number,
): ExcuseDay[] {
  const byDay = new Map<number, SchoolItem[]>();
  for (const item of items) {
    const date = Number(item.date);
    if (!stamp(date)) continue;
    byDay.set(date, [...(byDay.get(date) ?? []), item]);
  }
  return [...byDay.keys()]
    .sort((a, b) => a - b)
    .map((date) => {
      let units = 0,
        minutes = 0;
      const reasons: string[] = [];
      const sorted = [...byDay.get(date)!].sort(
        (a, b) =>
          mins(a.startTime) - mins(b.startTime) ||
          mins(a.endTime) - mins(b.endTime) ||
          String(a.id).localeCompare(String(b.id)),
      );
      for (const item of sorted) {
        const m = Math.max(0, mins(item.endTime) - mins(item.startTime));
        minutes += m;
        units +=
          unitsOf
            ? unitsOf(item)
            : m > 0
              ? Math.min(14, Math.max(1, Math.round(m / 50)))
              : 1;
        const reason = (item.title ?? "").trim() || (item.description ?? "").trim();
        if (reason && !reasons.includes(reason)) reasons.push(reason);
      }
      return { date, units, minutes, reason: reasons.join(", ") };
    });
}

export const escapeHtml = (s: string): string =>
  s.replace(
    /[&<>"']/g,
    (c) =>
      ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[
        c
      ]!,
  );

/** `Entschuldigung_HTBLA_Grieskirchen_2026-12-04` (without extension). */
export function excuseFileName(
  school: string,
  date: Date,
  lang: ExcuseLang = "de",
): string {
  const s = school
    .replace(/[^A-Za-z0-9ÄÖÜäöüß]+/g, "_")
    .replace(/^_+|_+$/g, "");
  const day = `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
  return `${text[lang].file}${s ? `_${s}` : ""}_${day}`;
}

/** Complete HTML document of the excuse note, ready to print on A4. */
export function buildExcuseHtml(input: ExcuseInput): string {
  const t = text[input.lang];
  const p = input.profile;
  const e = escapeHtml;
  const days = excuseDays(input.items, input.unitsOf);
  const reason = input.reason.trim();
  const yearStart = stamp(input.yearStart);
  const yearEnd = stamp(input.yearEnd);
  const range = days.length
    ? `${excuseDate(days[0].date)} - ${excuseDate(days[days.length - 1].date)}`
    : `${excuseDate(input.yearStart)} - ${excuseDate(input.yearEnd)}`;
  const units = days.reduce((s, d) => s + d.units, 0);
  const minutes = days.reduce((s, d) => s + d.minutes, 0);
  const cell = (s: string, cls = "") => `<td class="${cls}">${e(s)}</td>`;
  const dashed = '<span class="dash"></span>';
  const rows = days.length
    ? days
        .map(
          (d) =>
            `<tr>${cell(excuseDate(d.date))}${cell(String(d.units), "r")}${cell(hm(d.minutes), "r")}${
              reason || d.reason
                ? cell(reason || d.reason, "why")
                : `<td class="why">${dashed}</td>`
            }</tr>`,
        )
        .join("")
    : `<tr>${cell("")}${cell("0", "r")}${cell("0:00", "r")}${
        reason ? cell(reason, "why") : `<td class="why">${dashed}</td>`
      }</tr>`;
  const issued = `${pad(input.issued.getDate())}.${pad(input.issued.getMonth() + 1)}.${input.issued.getFullYear()}   ${pad(input.issued.getHours())}:${pad(input.issued.getMinutes())}`;
  return `<!DOCTYPE html><html lang="${input.lang}"><head><meta charset="utf-8"><title>${e(t.title)}</title><style>
@page{size:A4;margin:12mm 14mm}
body{font:12pt "Times New Roman",Times,serif;color:#000;margin:0}
.head{text-align:right;font-size:9.5pt}h1{text-align:center;font-size:14.5pt;margin:14pt 0 12pt}
.bar{background:#ccc;padding:3pt 6pt;margin-bottom:4pt;font-size:10pt;display:flex}.bar span{flex:1}
table{width:100%;border-collapse:collapse;margin-top:14pt;font-size:10pt}td,th{padding:3.5pt 4pt;text-align:left}
th{font-weight:bold}.r{text-align:right}.why{padding-left:14pt}tfoot td{font-weight:bold}
.dash{display:block;border-bottom:.7pt dashed #000;height:12pt}
.sign{display:flex;justify-content:space-between;margin-top:50pt}.sign div{text-align:center;font-size:9.5pt;font-weight:bold}
.sign i{display:block;border-bottom:.7pt dashed #000;height:18pt;margin-bottom:4pt}
.foot{margin-top:24pt;border-top:.6pt solid #000;padding-top:5pt;font-size:8.5pt;display:flex;justify-content:space-between}
</style></head><body>
<div class="head">${p.school ? `<div>${e(p.school.toUpperCase())}</div>` : ""}${p.address ? `<div>${e(p.address)}</div>` : ""}<div>${e(t.year)} : ${yearStart ? yearStart.y : ""}/${yearEnd ? yearEnd.y : ""}</div></div>
<h1>${e(t.title)}</h1>
<div class="bar"><span>${e(t.name)}: ${e(p.name)}</span><span>${e(t.cls)}: ${e(p.className || "-")}</span></div>
<div class="bar">${e(t.teacher)}: ${e(p.classTeacher)}</div>
<div class="bar">${e(range)}</div>
<table><thead><tr><th>${e(t.date)}</th><th class="r">${e(t.units)}</th><th class="r">${e(t.missed)}</th><th class="why">${e(t.reason)}</th></tr></thead><tbody>${rows}</tbody>
<tfoot><tr>${cell(t.sum)}${cell(String(units), "r")}${cell(hm(minutes), "r")}<td class="why"></td></tr></tfoot></table>
<div class="sign"><div style="width:130pt"><i></i>${e(t.date)}</div><div style="width:230pt"><i></i>${e(p.selfAuthorized ? t.signSelf : t.signGuardian)}</div></div>
<div class="foot"><span>${e(p.name)}<br>Schulpult</span><span>${e(issued)}<br>${e(p.school)}</span></div>
</body></html>`;
}
