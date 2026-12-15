import { test } from "node:test";
import { strict as assert } from "node:assert";
import {
  answerPrompt, applyMarks, collectMarks, importChanges, inferCategory, markFromExam, newExamEntries,
  notReturned, parseMark, pendingPrompts,
} from "../../../libs/ui/src/grade-import.ts";

const now = new Date("2026-12-10T12:00:00");

test("marks with plus and minus", () => {
  assert.equal(parseMark("2"), 2);
  assert.equal(parseMark("2,5"), 2.5);
  assert.equal(parseMark("2+"), 1.75);
  assert.equal(parseMark("3-"), 3.25);
  assert.equal(parseMark("1+"), 1);
  assert.equal(parseMark("6"), null);
  assert.equal(parseMark(""), null);
  assert.equal(inferCategory("Schularbeit M"), "schoolwork");
  assert.equal(inferCategory("Test"), "test");
  assert.equal(inferCategory("Mündliche Wiederholung"), "oral");
});

test("grades of exams and of gradeList are collected", () => {
  assert.deepEqual(
    markFromExam({ date: 20261201, subject: { name: "m" }, name: "SA", examType: "SA", grade: { mark: { name: "2+" } } }),
    { subject: "M", date: 20261201, grade: 1.75, text: "SA", examType: "SA" },
  );
  assert.equal(markFromExam({ date: 20261201, subject: "M" }), null);
  const marks = collectMarks({ data: { lessons: [{ lesson: { subjects: "DBI, X" }, grades: [{ date: 20261203, text: "Test", mark: { markDisplayValue: 3 }, examType: { name: "T" } }] }] } });
  assert.deepEqual(marks, [{ subject: "DBI", date: 20261203, grade: 3, text: "Test", examType: "T" }]);
});

test("finished exams become questions, not duplicates, not dismissed", () => {
  const exams = [
    { id: 1, date: 20261201, endTime: 850, subject: { name: "m" }, name: "Schularbeit", examType: "SA" },
    { id: 2, date: 20261210, endTime: 1300, subject: "E" },
    { id: 3, date: 20261201, endTime: 850, subject: "D" },
    { id: 4, date: 20261201, endTime: 850, subject: "F" },
  ];
  const created = newExamEntries([{ id: "x", examId: 4 } as never], new Set([3]), exams, now);
  assert.equal(created.length, 1);
  assert.equal(created[0].id, "exam-1");
  assert.equal(created[0].subject, "M");
  assert.equal(created[0].category, "schoolwork");
  assert.equal(created[0].status, "awaitingEstimate");
  assert.equal(created[0].date, "2026-12-01T08:50:00.000");
});

test("a released grade fills the entry of the same day or creates a new one", () => {
  const exams = [{ id: 1, date: 20261201, endTime: 850, subject: "M", name: "SA", grade: { mark: { name: "2" } } }];
  const changed = importChanges([], new Set(), exams, [{ date: 20261205, subject: "E", mark: { markDisplayValue: 1 }, text: "Mitarbeit" }], now);
  const sa = changed.find((e) => e.id === "exam-1");
  assert.equal(sa?.actualGrade, 2);
  assert.equal(sa?.status, "done");
  const wu = changed.find((e) => e.source === "webuntis");
  assert.equal(wu?.subject, "E");
  assert.equal(wu?.category, "participation");
  assert.equal(wu?.date, "2026-12-05T00:00:00.000");
  // existing result is not overwritten
  const again = applyMarks([{ ...sa!, actualGrade: 4 }], [{ subject: "M", date: 20261201, grade: 1, text: "", examType: "" }]);
  assert.deepEqual(again, []);
});

test("questions: estimate first, result only after a later lesson", () => {
  const [entry] = newExamEntries([], new Set(), [{ id: 1, date: 20261201, endTime: 850, subject: "M" }], now);
  assert.deepEqual(pendingPrompts([entry], [], now).map((p) => p.isResult), [false]);
  const estimated = answerPrompt(entry, false, 2, null);
  assert.equal(estimated.status, "awaitingResult");
  assert.equal(estimated.estimateGrade, 2);
  const lesson = { date: 20261203, startTime: 800, subject: "m", cancelled: false };
  assert.deepEqual(pendingPrompts([estimated], [], now), []);
  assert.deepEqual(pendingPrompts([estimated], [{ ...lesson, cancelled: true }], now), []);
  assert.deepEqual(pendingPrompts([estimated], [{ ...lesson, date: 20261211 }], now), []);
  assert.deepEqual(pendingPrompts([estimated], [lesson], now).map((p) => p.isResult), [true]);
  const later = notReturned(estimated, new Date("2026-12-05T10:00:00"));
  assert.equal(later.lastResultPromptDate, 20261205);
  assert.deepEqual(pendingPrompts([later], [lesson], now), []);
  const done = answerPrompt(estimated, true, null, 80);
  assert.equal(done.status, "done");
  assert.equal(done.actualPercent, 80);
});
