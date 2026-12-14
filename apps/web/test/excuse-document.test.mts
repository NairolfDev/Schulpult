import { test } from "node:test";
import { strict as assert } from "node:assert";
import {
  buildExcuseHtml,
  excuseDays,
  excuseFileName,
  type ExcuseInput,
} from "../../../libs/ui/src/excuse-document.ts";

const profile = {
  name: "Max <Muster>",
  className: "3AHIT",
  classTeacher: "Frau Lehrer",
  school: "HTBLA Grieskirchen",
  address: "Parkstraße 1",
  selfAuthorized: false,
};
const items = [
  { id: 2, title: "", description: "Notiz", date: 20261204, startTime: 1000, endTime: 1100 },
  { id: 1, title: "Krankheit", date: 20261204, startTime: 800, endTime: 900 },
  { id: 3, title: "Krankheit", date: 20261203, startTime: 800, endTime: 850 },
];
const base: ExcuseInput = {
  profile,
  items,
  reason: "",
  yearStart: 20260901,
  yearEnd: 20270709,
  issued: new Date(2026, 11, 4, 9, 5),
  lang: "de",
};

test("groups by day with minutes/50 fallback and joined reasons", () => {
  const days = excuseDays(items);
  assert.deepEqual(days.map((d) => d.date), [20261203, 20261204]);
  assert.equal(days[1].units, 2);
  assert.equal(days[1].minutes, 120);
  assert.equal(days[1].reason, "Krankheit, Notiz");
});

test("german document escapes and shows totals and signature", () => {
  const html = buildExcuseHtml(base);
  assert.match(html, /Entschuldigung über das Fernbleiben vom Unterricht/);
  assert.match(html, /Max &lt;Muster&gt;/);
  assert.match(html, /03\.12\.2026 - 04\.12\.2026/);
  assert.match(html, /Schuljahr : 2026\/2027/);
  assert.match(html, /Unterschrift Erziehungsberechtigte\/r/);
  assert.match(html, /<td class="r">3<\/td><td class="r">2:50<\/td>/);
});

test("english, own reason, self authorized and blank form", () => {
  const html = buildExcuseHtml({
    ...base,
    lang: "en",
    reason: "Doctor",
    profile: { ...profile, selfAuthorized: true },
  });
  assert.match(html, /Excuse for absence/);
  assert.match(html, /Signature \(of legal age\)/);
  assert.equal((html.match(/>Doctor</g) ?? []).length, 2);
  const blank = buildExcuseHtml({ ...base, items: [] });
  assert.match(blank, /01\.09\.2026 - 09\.07\.2027/);
  assert.match(blank, /class="dash"/);
});

test("file name", () => {
  assert.equal(
    excuseFileName("HTBLA Grieskirchen", new Date(2026, 11, 4)),
    "Entschuldigung_HTBLA_Grieskirchen_2026-12-04",
  );
});
