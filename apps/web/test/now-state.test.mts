import assert from "node:assert/strict";
import { test } from "node:test";
import type { Lesson } from "../../../libs/ui/src/gateway.ts";
import { dayRows, nowState, weekColumns } from "../../../libs/ui/src/now-state.ts";
import { layoutWeek } from "../../../libs/ui/src/shell-model.ts";

const lesson = (subject: string, startTime: number, endTime: number, extra: Partial<Lesson> = {}): Lesson => ({
  id: startTime, date: 20261215, startTime, endTime, subjects: [{ name: subject }], rooms: [{ name: "112" }], teachers: [], ...extra,
});
const at = (h: number, m: number, day = 15) => new Date(2026, 11, day, h, m);
const day = [lesson("DBI", 800, 940), lesson("GGP", 955, 1045), lesson("AM", 1045, 1135), lesson("SYP", 1345, 1525)];
const tomorrow = lesson("D", 800, 850, { date: 20261216 });
const show = (lessons: Lesson[], now: Date) => {
  const s = nowState(lessons, now);
  return [s.kind, "lesson" in s ? s.lesson.subjects[0]!.name : null, s.next?.subjects[0]!.name ?? null, "minutes" in s ? s.minutes : null];
};

test("laufende Stunde mit Restzeit, Fortschritt und der nächsten", () => {
  assert.deepEqual(show(day, at(10, 20)), ["lesson", "GGP", "AM", 25]);
  const state = nowState(day, at(10, 20));
  assert.equal(state.kind === "lesson" && state.progress, 0.5);
  assert.deepEqual(show(day, at(10, 45)), ["lesson", "AM", "SYP", 50]);
  assert.deepEqual(show(day, at(15, 24)), ["lesson", "SYP", null, 1]);
});

test("vor der ersten Stunde und in der Pause wird bis zur nächsten gezählt", () => {
  assert.deepEqual(show(day, at(7, 22)), ["wait", null, "DBI", 38]);
  assert.deepEqual(show(day, at(9, 45)), ["wait", null, "GGP", 10]);
  assert.deepEqual(show(day, at(0, 0)), ["wait", null, "DBI", 480]);
});

test("nach der letzten Stunde, am freien Tag und in den Ferien: frei, nie leer oder negativ", () => {
  assert.deepEqual(show([...day, tomorrow], at(15, 25)), ["free", null, "D", null]);
  assert.deepEqual(show([tomorrow, ...day], at(23, 59)), ["free", null, "D", null]);
  assert.deepEqual(show([tomorrow], at(9, 0)), ["free", null, "D", null]);
  assert.deepEqual(show([], at(9, 0)), ["free", null, null, null]);
  // Ausgefallenes ist nie die nächste Stunde; auch nicht am nächsten Tag.
  assert.deepEqual(show([...day, { ...tomorrow, code: "cancelled" }, lesson("E", 850, 940, { date: 20261216 })], at(16, 0)), ["free", null, "E", null]);
  assert.deepEqual(show([lesson("AM", 800, 850, { code: "cancelled" })], at(8, 20)), ["free", null, null, null]);
});

test("mehrere gleichzeitige Stunden: die stattfindende zählt", () => {
  const cancelled = lesson("AM", 955, 1045, { code: "cancelled" });
  assert.deepEqual(show([cancelled, lesson("D", 955, 1045)], at(10, 0)), ["lesson", "D", null, 45]);
  assert.deepEqual(show([cancelled, lesson("D", 1045, 1135)], at(10, 0)), ["wait", null, "D", 45]);
});

test("Tagesliste: gleichzeitige Stunden in einer Zeile, eine Marke für jetzt", () => {
  const both = [lesson("DBI", 800, 850), lesson("AM", 955, 1045, { code: "cancelled" }), lesson("D", 955, 1045), lesson("E", 1045, 1135)];
  const rows = dayRows(both, at(10, 20));
  assert.deepEqual(rows.map((row) => row.lessons.map((l) => l.subjects[0]!.name)), [["DBI"], ["D", "AM"], ["E"]]);
  assert.deepEqual(rows.map((row) => row.state), ["past", "now", "future"]);
  assert.deepEqual(rows.map((row) => row.marker), [null, 0.5, null]);
  // In der Pause steht die Marke am Ende der letzten Stunde, davor und danach nirgends.
  assert.deepEqual(dayRows(both, at(9, 0)).map((row) => row.marker), [1, null, null]);
  assert.deepEqual(dayRows(both, at(7, 0)).map((row) => row.marker), [null, null, null]);
  assert.deepEqual(dayRows(both, at(12, 0)).map((row) => row.marker), [null, null, null]);
  assert.deepEqual(dayRows(both, at(10, 20, 14)).map((row) => row.state), ["future", "future", "future"]);
  assert.deepEqual(dayRows(both, at(10, 20, 16)).map((row) => row.state), ["past", "past", "past"]);
  assert.deepEqual(dayRows([], at(8, 0)), []);
});

test("Wochenraster: Tage mit Gruppen werden breiter, zu wenig Platz ergibt die Tagesansicht", () => {
  const group = layoutWeek([[lesson("D", 800, 850)], [lesson("E", 800, 850), lesson("F", 800, 850)], []]);
  assert.deepEqual(weekColumns(group.columns), [1, 2, 1]);
});
