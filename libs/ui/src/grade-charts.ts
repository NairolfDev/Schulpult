import { gradeValue, type PersonalWorkspace } from "./personal-workspace.ts";

/** Zeichenfläche der SVG-Diagramme (viewBox), Rand links/unten für Beschriftung. */
export const CHART = { w: 320, h: 190, left: 28, right: 10, top: 8, bottom: 26 };
const innerW = CHART.w - CHART.left - CHART.right;
const innerH = CHART.h - CHART.top - CHART.bottom;
const day = (date: string) => new Date(date).getTime() / 86400000;

export interface ChartDot {
  x: number;
  y: number;
  r?: number;
  label: string;
}

/** Wie _TrendCard: Ergebnisnoten nach Datum, y = 6 - Note (gute Noten oben), Achse 0,6 bis 5,4. */
export function gradeTrend(book: PersonalWorkspace) {
  const results = book
    .grades()
    .flatMap((entry) => {
      const grade = entry.status === "skipped" ? undefined : gradeValue(book, entry);
      return grade === undefined || Number.isNaN(day(entry.date)) ? [] : [{ entry, grade }];
    })
    .sort((a, b) => a.entry.date.localeCompare(b.entry.date));
  if (results.length < 2) return null;
  const first = day(results[0]!.entry.date);
  const span = Math.max(1, day(results.at(-1)!.entry.date) - first);
  const px = (d: number) => CHART.left + ((d - first) / span) * innerW;
  const py = (g: number) => CHART.top + ((5.4 - (6 - g)) / 4.8) * innerH;
  const dots: ChartDot[] = results.map(({ entry, grade }) => ({
    x: px(day(entry.date)),
    y: py(grade),
    label: `${entry.subject} · ${grade}`,
  }));
  return {
    dots,
    line: dots.map((d) => `${d.x.toFixed(1)},${d.y.toFixed(1)}`).join(" "),
    ticks: [1, 2, 3, 4, 5].map((g) => ({ label: g, y: py(g) })),
    from: results[0]!.entry.date,
    to: results.at(-1)!.entry.date,
  };
}

/** Wie selfAssessment.pairs: (Einschätzung, Ergebnis, Eintrag) aufsteigend nach Datum. */
export function assessmentPairs(book: PersonalWorkspace) {
  return book
    .grades()
    .filter((entry) => entry.status !== "skipped")
    .flatMap((entry) => {
      const estimate = gradeValue(book, entry, true);
      const actual = gradeValue(book, entry);
      return estimate === undefined || actual === undefined ? [] : [{ estimate, actual, entry }];
    })
    .sort((a, b) => a.entry.date.localeCompare(b.entry.date));
}

/** Wie _RecentCard: die acht neuesten Vergleiche, neueste zuerst. */
export const recentComparisons = (book: PersonalWorkspace) =>
  assessmentPairs(book).reverse().slice(0, 8);

/** Wie _ScatterCard: Einschätzung (x) gegen Ergebnis (y), Viertelnoten gerundet, gleiche Punkte werden größer. */
export function gradeScatter(book: PersonalWorkspace) {
  const pairs = assessmentPairs(book);
  if (pairs.length < 2) return null;
  const counts = new Map<string, { estimate: number; actual: number; count: number }>();
  for (const { estimate, actual } of pairs) {
    const e = Math.round(estimate * 4) / 4,
      a = Math.round(actual * 4) / 4,
      key = `${e}|${a}`;
    counts.set(key, { estimate: e, actual: a, count: (counts.get(key)?.count ?? 0) + 1 });
  }
  const px = (g: number) => CHART.left + ((g - 0.6) / 4.8) * innerW;
  const py = (g: number) => CHART.top + ((5.4 - g) / 4.8) * innerH;
  return {
    dots: [...counts.values()].map(
      ({ estimate, actual, count }): ChartDot => ({
        x: px(estimate),
        y: py(actual),
        r: 4 + 2 * Math.min(count - 1, 4),
        label: `${estimate} → ${actual}${count > 1 ? ` ×${count}` : ""}`,
      }),
    ),
    diagonal: { x1: px(1), y1: py(1), x2: px(5), y2: py(5) },
    xTicks: [1, 2, 3, 4, 5].map((g) => ({ label: g, x: px(g) })),
    yTicks: [1, 2, 3, 4, 5].map((g) => ({ label: g, y: py(g) })),
  };
}

