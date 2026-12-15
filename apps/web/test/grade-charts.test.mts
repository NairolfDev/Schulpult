import assert from "node:assert/strict";
import { test } from "node:test";
import { gradeScatter, gradeTrend, recentComparisons } from "../../../libs/ui/src/grade-charts.ts";
import { PersonalWorkspace } from "../../../libs/ui/src/personal-workspace.ts";

const store = () => {
  const data = new Map<string, string>();
  return { getItem: (k: string) => data.get(k) ?? null, setItem: (k: string, v: string) => void data.set(k, v) };
};
const base = { subjectLongName: "", note: "", source: "manual", status: "done", category: "test" } as const;
const book = () => {
  const b = new PersonalWorkspace("p_0123456789abcdef0123", store());
  const add = (id: string, date: string, est: number | null, act: number | null) =>
    b.saveGrade({ ...base, id, subject: "M", title: id, date, estimateGrade: est, actualGrade: act });
  add("a", "2026-01-01T10:00:00", 2, 1);
  add("b", "2026-01-11T10:00:00", 2, 1);
  add("c", "2026-01-21T10:00:00", 5, 5);
  return b;
};

test("Verlauf: nach Datum, gute Noten oben, Rand 1..5 innerhalb der Fläche", () => {
  const t = gradeTrend(book())!;
  assert.equal(t.dots.length, 3);
  assert.ok(t.dots[0]!.x < t.dots[2]!.x);
  assert.ok(t.dots[0]!.y < t.dots[2]!.y); // Note 1 liegt höher (kleineres y) als Note 5
  assert.equal(gradeTrend(new PersonalWorkspace("p_0123456789abcdef0123", store())), null);
});

test("Streudiagramm fasst gleiche Paare zusammen und wächst", () => {
  const s = gradeScatter(book())!;
  assert.equal(s.dots.length, 2);
  const merged = s.dots.find((d) => d.label.includes("×2"))!;
  assert.equal(merged.r, 6);
});

test("Letzte Vergleiche: neueste zuerst, höchstens acht", () => {
  const r = recentComparisons(book());
  assert.deepEqual(r.map((p) => p.entry.id), ["c", "b", "a"]);
});
