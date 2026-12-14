import assert from "node:assert/strict";
import { test } from "node:test";
import {
  applyBackup,
  decodeBackup,
  encodeBackup,
} from "../../../libs/ui/src/backup.ts";
import { PersonalWorkspace } from "../../../libs/ui/src/personal-workspace.ts";

function memory() {
  const data = new Map<string, string>();
  return {
    getItem: (key: string) => data.get(key) ?? null,
    setItem: (key: string, value: string) => void data.set(key, value),
  };
}

const grade = {
  id: "g1",
  subject: "M",
  subjectLongName: "Mathematik",
  title: "Test 1",
  category: "test",
  date: "2026-11-25T00:00:00.000",
  examId: 7,
  estimateGrade: 2,
  estimatePercent: null,
  actualGrade: 3,
  actualPercent: null,
  status: "done",
  source: "manual",
  lastResultPromptDate: null,
  note: "",
};

function filled() {
  const ws = new PersonalWorkspace("p_0123456789abcdef0123", memory());
  ws.saveGrade(grade as never);
  ws.saveTodo({ id: "t1", title: "Lernen", createdAt: "2026-11-01T00:00:00.000", done: false, examId: 7 });
  ws.saveNote("S:M", "Bruchrechnen");
  ws.setHomeworkDone(42, true);
  ws.saveGradeKey([90, 80, 70, 60], "M");
  ws.setTarget("M", 2);
  ws.putMany([["gd:9", true]]);
  return ws;
}

test("export has the Flutter backup shape and re-imports losslessly", () => {
  const json = encodeBackup(filled(), new Date("2026-12-01T10:00:00Z"));
  const file = JSON.parse(json);
  assert.equal(file.format, "units-backup");
  assert.equal(file.version, 2);
  assert.deepEqual(file.planner.homeworkDone, [42]);
  assert.deepEqual(file.planner.notes, { "S:M": "Bruchrechnen" });
  assert.deepEqual(file.gradeBook.subjectGradeKeys, { M: [90, 80, 70, 60] });
  assert.deepEqual(file.gradeBook.targetGrades, { M: 2 });
  assert.deepEqual(file.gradeBook.dismissedExamIds, [9]);
  assert.equal(file.gradeBook.defaultWeights.test, 20);

  const target = new PersonalWorkspace("p_11111111111111111111", memory());
  const contents = decodeBackup(json);
  assert.equal(contents.itemCount, 3);
  applyBackup(target, contents);
  assert.equal(encodeBackup(target), encodeBackup(filled()));
});

test("import overwrites matching ids and keeps other local data", () => {
  const ws = filled();
  ws.saveNote("S:E", "bleibt");
  const edited = { ...grade, title: "Neu" };
  const raw = JSON.stringify({ gradeBook: { entries: [edited] } });
  applyBackup(ws, decodeBackup(raw));
  assert.equal(ws.grades()[0].title, "Neu");
  assert.equal(ws.note("S:E"), "bleibt");
  assert.deepEqual(ws.gradeKey("M"), [90, 80, 70, 60]);
});

test("reads grades-only exports and a leading BOM", () => {
  const contents = decodeBackup(`﻿${JSON.stringify({ entries: [grade] })}`);
  assert.equal(contents.grades.length, 1);
});

test("rejects invalid backups and drops bad items", () => {
  for (const raw of ["", "nope", "[]", "{}", '{"gradeBook":{}}', '{"planner":null}'])
    assert.throws(() => decodeBackup(raw), raw);
  const contents = decodeBackup(
    JSON.stringify({
      gradeBook: { entries: [{ id: "", subject: "M" }, { ...grade, category: "x", status: "?" }, { ...grade, id: "g2", date: "kaputt" }] },
      planner: { todos: [{ title: "ohne id" }], notes: { "": "x", a: 5, b: "ok" }, homeworkDone: [0, -1, 1.5, 3] },
    }),
  );
  assert.equal(contents.grades.length, 1);
  assert.equal(contents.grades[0].category, "other");
  assert.equal(contents.grades[0].status, "done");
  assert.equal(contents.todos.length, 0);
  assert.deepEqual([...contents.notes], [["b", "ok"]]);
  assert.deepEqual(contents.homeworkDone, [3]);
});

test("ignores prototype keys in imported maps", () => {
  const raw =
    '{"gradeBook":{"entries":[],"targetGrades":{"__proto__":2}},"planner":{"notes":{"__proto__":"x"}}}';
  const ws = new PersonalWorkspace("p_0123456789abcdef0123", memory());
  applyBackup(ws, decodeBackup(raw));
  assert.equal(({} as Record<string, unknown>)["x"], undefined);
});
