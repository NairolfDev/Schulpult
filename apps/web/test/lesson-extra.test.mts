import assert from "node:assert/strict";
import { test } from "node:test";
import { lessonInfoFrom, lessonRange } from "../../../libs/ui/src/lesson-info.ts";

test("lesson range is local ISO time", () => {
  const lesson = { id: 1, date: 20270111, startTime: 805, endTime: 1355, subjects: [], rooms: [], teachers: [] };
  assert.deepEqual(lessonRange(lesson), { start: "2027-01-11T08:05:00", end: "2027-01-11T13:55:00" });
});

test("lesson info reads topic, homework, notes and attachments", () => {
  const info = lessonInfoFrom({
    calendarEntries: [
      {
        teachingContent: " Integrale ",
        notesAll: "Bitte Taschenrechner",
        attachments: [{ id: 1, fileName: "Skript.pdf", src: "https://x.example/a" }, {}],
        homeworks: [{ text: "S. 12", remark: "Nr. 3", attachments: [{ name: "Blatt", url: "https://x.example/b" }] }, { text: "" }],
      },
      { teachingContent: "zweiter Eintrag" },
    ],
  });
  assert.deepEqual(info, {
    topic: "Integrale",
    homework: ["S. 12 – Nr. 3"],
    notes: "Bitte Taschenrechner",
    attachments: [
      { name: "Skript.pdf", url: "https://x.example/a" },
      { name: "Blatt", url: "https://x.example/b" },
    ],
  });
  assert.equal(lessonInfoFrom({ calendarEntries: [] }), null);
  assert.equal(lessonInfoFrom(null), null);
  assert.equal(lessonInfoFrom({ data: { entries: [{ topic: "A" }] } })?.topic, "A");
});
