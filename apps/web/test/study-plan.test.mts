import { test } from "node:test";
import { strict as assert } from "node:assert";
import {
  classbookFor, hasPlan, isoDay, parseClassbook, parseExams, planTodos, splitExams, studyDays,
} from "../../../libs/ui/src/study-plan.ts";

test("exams are parsed, invalid dates skipped, sorted", () => {
  const exams = parseExams({
    exams: [
      { id: 2, date: 20261210, startTime: 800, endTime: 850, subject: { name: "M" }, name: "SA", rooms: [{ name: "1A" }, "2B"], text: "Kap. 3" },
      { id: 1, examDate: "20261201", subject: "DBI", examType: "Test" },
      { id: 3, date: 20261340, subject: "X" },
    ],
  });
  assert.deepEqual(exams.map((e) => e.id), [1, 2]);
  assert.equal(exams[1].title, "M · SA");
  assert.equal(exams[1].rooms, "1A, 2B");
  assert.equal(isoDay("2026-02-30"), "");
});

test("split keeps upcoming ascending and at most 20 past descending", () => {
  const list = parseExams(Array.from({ length: 25 }, (_, i) => ({ id: i + 1, date: 20260101 + i, subject: "M" })));
  const { upcoming, past } = splitExams(list, "2026-01-23");
  assert.equal(upcoming.length, 3);
  assert.equal(past.length, 20);
  assert.equal(past[0].date, "2026-01-22");
});

test("study days like PlannerLogic", () => {
  assert.deepEqual(studyDays("2026-12-01", "2026-12-01"), []);
  assert.deepEqual(studyDays("2026-12-01", "2026-12-02"), ["2026-12-01"]);
  assert.deepEqual(studyDays("2026-12-01", "2026-12-09"), ["2026-12-02", "2026-12-04", "2026-12-06", "2026-12-08"]);
  assert.deepEqual(studyDays("2026-12-01", "2026-12-03"), ["2026-12-01", "2026-12-02"]);
});

test("plan tasks use the Flutter format and link to the exam", () => {
  const [exam] = parseExams([{ id: 7, date: 20261209, subject: "M", text: "Kap. 3" }]);
  let n = 0;
  const todos = planTodos(exam, "2026-12-01", new Date("2026-12-01T10:00:00Z"), false, () => `id${++n}`);
  assert.equal(todos.length, 4);
  assert.equal(todos[0].title, "M: lernen (1/4)");
  assert.equal(todos[3].title, "M: wiederholen");
  assert.equal(todos[3].due, "2026-12-08T00:00:00.000");
  assert.equal(todos[0].examId, 7);
  assert.equal(todos[0].note, "Kap. 3");
  assert.ok(hasPlan(todos, 7));
  assert.ok(!hasPlan(todos, 8));
  assert.equal(planTodos(exam, "2026-12-01", new Date(), true)[3].title, "M: final review");
});

test("class book entries are read and matched by subject", () => {
  const entries = parseClassbook([
    { id: 1, date: 20261101, subjectname: "m", reason: "Hausübung vergessen", text: "x" },
    { id: 2, date: 20261105, subject: { name: "M" }, category: { name: "Lob" } },
    { id: 3, date: 20261106, subject: "E" },
  ]);
  assert.equal(entries[0].id, 3);
  assert.equal(entries[2].category, "Hausübung vergessen");
  const [exam] = parseExams([{ id: 1, date: 20261209, subject: "M" }]);
  assert.deepEqual(classbookFor(entries, exam).map((e) => e.id), [2, 1]);
});
