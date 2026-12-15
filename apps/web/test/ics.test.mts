import { test } from "node:test";
import assert from "node:assert/strict";
import { buildIcs, icsEscape, icsFold } from "../../../libs/ui/src/ics.ts";

const stamp = new Date(Date.UTC(2026, 11, 15, 8, 0, 0));

test("exams, homework and Eduvidual events become events with CRLF lines", () => {
  const ics = buildIcs({
    stamp,
    exams: [
      { id: 1, title: "Mathe; Schularbeit", date: 20261217, startTime: 800, endTime: 855, description: "Zeile\nzwei, drei" },
      { id: 2, title: "Physik", date: 20261231 },
      { id: 3, title: "Kaputt", date: "x" },
    ],
    homeworks: [{ id: 5, title: "Englisch", date: 20261216 }],
    eduEvents: [{ id: 9, title: "Abgabe", module: "Aufgabe", at: Date.UTC(2026, 11, 20, 10, 0), course: "Deutsch" }],
  });
  assert.ok(ics.startsWith("BEGIN:VCALENDAR\r\n") && ics.endsWith("END:VCALENDAR\r\n"));
  assert.equal(ics.match(/BEGIN:VEVENT/g)?.length, 4);
  assert.ok(ics.includes("DTSTART;TZID=Europe/Vienna:20261217T080000"));
  assert.ok(ics.includes("DTEND;TZID=Europe/Vienna:20261217T085500"));
  assert.ok(ics.includes("SUMMARY:★ Mathe\; Schularbeit"));
  assert.ok(ics.includes("DESCRIPTION:Zeile\\nzwei\\, drei"));
  // All-day exam ends on the next day, across the year end.
  assert.ok(ics.includes("DTSTART;VALUE=DATE:20261231\r\nDTEND;VALUE=DATE:20270101"));
  assert.ok(ics.includes("SUMMARY:Hausübung: Englisch"));
  assert.ok(ics.includes("DTSTART:20261220T100000Z"));
  assert.ok(ics.includes("DTSTAMP:20261215T080000Z"));
  assert.ok(ics.includes("TRIGGER:-PT1440M"));
  assert.ok(!ics.includes("Kaputt"));
});

test("English label and duplicate ids are written once", () => {
  const ics = buildIcs({
    stamp,
    language: "en",
    exams: [],
    homeworks: [{ id: 1, title: "A", date: 20261216 }, { id: 1, title: "A", date: 20261216 }],
  });
  assert.equal(ics.match(/BEGIN:VEVENT/g)?.length, 1);
  assert.ok(ics.includes("SUMMARY:Homework: A"));
});

test("long lines fold at 75 octets without splitting characters", () => {
  const folded = icsFold("SUMMARY:" + "ä".repeat(100));
  for (const part of folded.split("\r\n")) assert.ok(new TextEncoder().encode(part).length <= 75);
  assert.equal(folded.replace(/\r\n /g, ""), "SUMMARY:" + "ä".repeat(100));
  assert.equal(icsEscape("a\\b;c,d\ne"), "a\\\\b\;c\\,d\\ne");
});
