import { test } from "node:test";
import { strict as assert } from "node:assert";
import { emptySources, grouped, normalize, score, search } from "../../../libs/ui/src/search.ts";

test("normalize folds umlauts and scoring needs every word", () => {
  assert.equal(normalize("Prüfung Straße"), "prufung strasse");
  assert.equal(score("pruf", ["Prüfung"]), 180);
  assert.equal(score("prüfung mathe", ["Prüfung"]), 0);
  assert.equal(score("ung", ["Prüfung"]), 60);
  assert.equal(score("x", ["Prüfung"]), 0);
  assert.equal(score("", ["a"]), 0);
  assert.ok(score("mathe", ["Mathe", "x"]) > score("mathe", ["x", "Mathe"]));
});

const sources = {
  ...emptySources,
  pages: [{ title: "Noten", keywords: "Zeugnis", view: "planner" }],
  lessons: [
    { id: 1, date: 20261214, startTime: 800, endTime: 850, subjects: [{ name: "DBI", longName: "Datenbanken" }], rooms: [{ name: "R1" }], teachers: [{ name: "ABC", longName: "Müller" }] },
    { id: 2, date: 20261215, startTime: 800, endTime: 850, subjects: [{ name: "DBI" }], rooms: [{ name: "R1" }], teachers: [] },
  ],
  exams: [{ id: 5, title: "Mathematik", date: 20261220, description: "Schularbeit" }, { id: 6, title: "Mathematik alt", date: 20250101 }],
  homeworks: [{ id: 7, title: "DBI", date: 20261216, description: "SQL üben" }],
  messages: [{ id: 8, title: "Elternabend", description: "<p>Am <b>Montag</b></p>" }],
  todos: [{ id: "t1", title: "Mathe lernen", done: false }],
  notes: new Map([["L:20261214:DBI:800", "Joins wiederholen\nzweite Zeile"], ["S:DBI", "Fachnotiz"]]),
  grades: [{ id: "g1", subject: "DBI", subjectLongName: "Datenbanken", title: "Test 1" }],
  courses: [{ id: 3, title: "4AHIF Programmieren" }],
  assignments: [{ courseId: 3, courseTitle: "4AHIF Programmieren", id: 9, title: "Abgabe Projekt", detail: "" }],
};

test("search covers timetable, tasks, exams, grades, notes and Eduvidual", () => {
  const kinds = (q: string) => search(q, sources, 20261214).map((h) => h.kind);
  assert.deepEqual(kinds("zeugnis"), ["page"]);
  assert.ok(kinds("datenbanken").includes("subject"));
  assert.ok(kinds("datenbanken").includes("grade"));
  assert.deepEqual(kinds("muller"), ["teacher"]);
  assert.deepEqual(kinds("r1"), ["room"]);
  assert.deepEqual(kinds("sql"), ["homework"]);
  assert.deepEqual(kinds("montag"), ["message"]);
  assert.deepEqual(kinds("joins"), ["note"]);
  assert.deepEqual(kinds("abgabe"), ["eduvidual"]);
  const math = search("mathematik", sources, 20261214).filter((h) => h.kind === "exam");
  assert.deepEqual(math.map((h) => h.id), ["5", "6"]); // upcoming first
});

test("hits carry a target and groups are capped", () => {
  const [note] = search("joins", sources, 0);
  assert.deepEqual(note.target, { view: "timetable", date: 20261214 });
  assert.equal(note.title, "Joins wiederholen");
  const [course] = search("programmieren", sources, 0);
  assert.equal(course.target.courseId, 3);
  const many = { ...emptySources, exams: Array.from({ length: 20 }, (_, i) => ({ id: i, title: "Test", date: 1 })) };
  assert.equal(search("test", many).length, 6);
  assert.deepEqual(search("  ", sources), []);
  assert.equal(grouped(search("dbi", sources, 0))[0].hits.length > 0, true);
});

import { menuCommand, shortcutFor } from "../../../libs/ui/src/shortcuts.ts";

test("search opens with slash or Ctrl/Cmd+K, even while typing for the latter", () => {
  assert.deepEqual(shortcutFor({ key: "/" }, []), { kind: "search" });
  assert.equal(shortcutFor({ key: "/", typing: true }, []), null);
  assert.deepEqual(shortcutFor({ key: "k", ctrlKey: true, typing: true }, []), { kind: "search" });
  assert.deepEqual(shortcutFor({ key: "K", metaKey: true }, []), { kind: "search" });
  assert.equal(shortcutFor({ key: "k", ctrlKey: true, altKey: true }, []), null);
  assert.deepEqual(menuCommand("search"), { kind: "search" });
});

test("cached Eduvidual files are found by name and open their course", () => {
  const hits = search("arbeitsblatt", {
    ...emptySources,
    files: [
      { courseId: 3, courseTitle: "4AHIF Programmieren", moduleId: 11, name: "Arbeitsblatt Joins.pdf" },
      { courseId: 3, courseTitle: "4AHIF Programmieren", moduleId: 12, name: "Folien.pdf" },
    ],
  });
  assert.equal(hits.length, 1);
  assert.equal(hits[0].kind, "eduvidual");
  assert.equal(hits[0].subtitle, "4AHIF Programmieren");
  assert.deepEqual(hits[0].target, { view: "eduvidual", courseId: 3 });
});
