import { test } from "node:test";
import { strict as assert } from "node:assert";
import { dueReminders, unseen } from "../../../libs/ui/src/reminders.ts";

const summary = {
  lessons: [],
  exams: [
    { id: 1, title: "Mathe", date: 20261217 },
    { id: 2, title: "Physik", date: 20261230 },
    { id: 3, title: "Alt", date: 20261214 },
    { id: 4, title: "Kaputt", date: "x" },
  ],
  homeworks: [
    { id: 5, title: "Englisch", date: 20261216 },
    { id: 6, title: "Später", date: 20261218 },
  ],
};

test("exams inside the window and homework due today or tomorrow are due", () => {
  const due = dueReminders(summary, { exams: true, homework: true, examDays: 3 }, 20261215);
  assert.deepEqual(due.map((r) => [r.id, r.days]), [["homework:5:20261216", 1], ["exam:1:20261217", 2]]);
});

test("switches turn kinds off and month ends are counted right", () => {
  assert.deepEqual(dueReminders(summary, { exams: false, homework: false, examDays: 9 }, 20261215), []);
  const due = dueReminders(summary, { exams: true, homework: false, examDays: 1 }, 20261229);
  assert.deepEqual(due.map((r) => r.id), ["exam:2:20261230"]);
  const y = dueReminders({ ...summary, exams: [{ id: 9, title: "Neujahr", date: 20270101 }] }, { exams: true, homework: false, examDays: 2 }, 20261231);
  assert.equal(y[0].days, 1);
});

test("announced reminders are not repeated", () => {
  const due = dueReminders(summary, { exams: true, homework: true, examDays: 3 }, 20261215);
  assert.deepEqual(unseen(due, new Set(["exam:1:20261217"])).map((r) => r.id), ["homework:5:20261216"]);
});

test("the look-ahead reaches into the next week and does not repeat items", async () => {
  const { mergeSummaries, LOOKAHEAD_DAYS } = await import("../../../libs/ui/src/reminders.ts");
  const next = {
    lessons: [],
    exams: [{ id: 1, title: "Mathe", date: 20261217 }, { id: 7, title: "Bio", date: 20261222 }],
    homeworks: [],
  };
  const merged = mergeSummaries(summary, next);
  assert.equal(LOOKAHEAD_DAYS, 14);
  assert.deepEqual(merged.exams.map((e) => e.id), [1, 2, 3, 4, 7]);
  const due = dueReminders(merged, { exams: true, homework: false, examDays: 14 }, 20261215);
  assert.deepEqual(due.map((r) => r.id), ["exam:1:20261217", "exam:7:20261222"]);
  assert.equal(mergeSummaries(summary).exams.length, 4);
});

test("the check interval is 15 minutes", async () => {
  const { REMIND_INTERVAL_MS } = await import("../../../libs/ui/src/reminders.ts");
  assert.equal(REMIND_INTERVAL_MS, 900_000);
});
