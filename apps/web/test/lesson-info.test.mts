import { test } from "node:test";
import { strict as assert } from "node:assert";
import {
  entityLabel,
  lessonKind,
  nextHoliday,
  unreadCount,
  upcomingChanges,
} from "../../../libs/ui/src/lesson-info.ts";
import { timetable } from "../src/school-gateway.ts";

const base = { id: 1, date: 20261214, startTime: 800, endTime: 850, subjects: [{ name: "DBI" }], rooms: [{ name: "R1" }], teachers: [{ name: "ABC" }] };

test("lesson kinds follow the Flutter order", () => {
  assert.equal(lessonKind(base), "regular");
  assert.equal(lessonKind({ ...base, code: "cancelled", lstype: "ex" }), "cancelled");
  assert.equal(lessonKind({ ...base, lstype: "ex", rooms: [{ name: "R2", orgName: "R1" }] }), "exam");
  assert.equal(lessonKind({ ...base, teachers: [{ name: "XYZ", orgName: "ABC" }] }), "substitution");
  assert.equal(lessonKind({ ...base, code: "irregular", substText: "Vertretung" }), "substitution");
  assert.equal(lessonKind({ ...base, rooms: [{ name: "R2", orgName: "R1" }] }), "roomChange");
  assert.equal(lessonKind({ ...base, code: "irregular" }), "additional");
  assert.equal(lessonKind({ ...base, lstype: "oh" }), "special");
  assert.equal(lessonKind({ ...base, rooms: [{ name: "R1", orgName: "R1" }] }), "regular");
});

test("upcoming changes skip past, regular and distant lessons", () => {
  const now = new Date(2026, 11, 14, 9, 0);
  const cancelled = (date: number, endTime: number) => ({ ...base, id: date + endTime, date, endTime, code: "cancelled" });
  const lessons = [
    cancelled(20261214, 850), // over
    cancelled(20261214, 1050),
    cancelled(20261221, 850), // on the horizon
    cancelled(20261222, 850), // beyond
    cancelled(20261213, 1050), // yesterday
    base,
  ];
  assert.deepEqual(upcomingChanges(lessons, now).map((l) => l.id), [20261214 + 1050, 20261221 + 850]);
});

test("holiday countdown counts school days and hides far holidays", () => {
  const utc = (y: number, m: number, d: number) => Date.UTC(y, m - 1, d);
  const now = new Date(2026, 11, 14, 9, 0); // Monday
  const info = nextHoliday([{ start: utc(2026, 12, 24), end: utc(2027, 1, 6) }], now);
  assert.equal(info?.running, false);
  assert.equal(info?.schoolDays, 8); // 14-18 and 21-23
  assert.equal(nextHoliday([{ start: utc(2027, 3, 1), end: utc(2027, 3, 7) }], now), null);
  assert.equal(nextHoliday([{ start: utc(2026, 12, 1), end: utc(2026, 12, 13) }], now), null);
  const running = nextHoliday([{ start: utc(2026, 12, 10), end: utc(2026, 12, 20) }], now);
  assert.equal(running?.running, true);
});

test("labels and unread counts", () => {
  assert.equal(entityLabel({ name: "ABC", longName: "Beispiel" }), "ABC (Beispiel)");
  assert.equal(entityLabel({ name: "ABC", longName: "Beispiel" }, true), "Beispiel (ABC)");
  assert.equal(entityLabel({ name: "R1", longName: "R1" }), "R1");
  assert.equal(unreadCount([{ isRead: false }, { isRead: true }, {}]), 1);
});

test("the gateway keeps substitution and topic fields only when present", () => {
  const [plain, full] = timetable([
    { id: 1, date: 20261214, startTime: 800, endTime: 850, su: [{ name: "DBI" }] },
    {
      id: 2, date: 20261214, startTime: 900, endTime: 950,
      su: [{ name: "DBI", longname: "Datenbanken" }],
      te: [{ name: "XYZ", orgname: "ABC" }],
      kl: [{ name: "4AHIF" }],
      lstext: "SQL Joins", substText: "Vertretung", info: "Laptop", lstype: "ex", sg: "G1",
    },
  ]);
  assert.deepEqual(plain.subjects, [{ name: "DBI" }]);
  assert.equal("lessonText" in plain, false);
  assert.equal(full.lessonText, "SQL Joins");
  assert.equal(full.substText, "Vertretung");
  assert.equal(full.info, "Laptop");
  assert.equal(full.studentGroup, "G1");
  assert.deepEqual(full.teachers, [{ name: "XYZ", orgName: "ABC" }]);
  assert.deepEqual(full.classes, [{ name: "4AHIF" }]);
  assert.equal(full.subjects[0].longName, "Datenbanken");
});

import { mergeDoubles } from "../../../libs/ui/src/lesson-info.ts";
import { flagValue, minutesToTime, numberValue, parseNumberSetting } from "../../../libs/ui/src/settings-ui.ts";

test("double lessons merge only when identical and adjacent", () => {
  const a = { ...base, id: 1 };
  const b = { ...base, id: 2, startTime: 855, endTime: 945 };
  const c = { ...base, id: 3, startTime: 1000, endTime: 1050 }; // 15 minute break
  const d = { ...base, id: 4, startTime: 855, endTime: 945, teachers: [{ name: "XYZ" }] };
  assert.deepEqual(mergeDoubles([b, a]).map((l) => [l.startTime, l.endTime]), [[800, 945]]);
  assert.equal(mergeDoubles([a, b, c]).length, 2);
  assert.equal(mergeDoubles([a, d]).length, 2);
  assert.equal(mergeDoubles([{ ...a, subjects: [] }, { ...b, subjects: [] }]).length, 2);
  assert.equal(mergeDoubles([a, { ...b, date: 20261215 }]).length, 2);
});

test("setting rows use Flutter defaults and integer ranges", () => {
  assert.equal(flagValue({}, "mergeDoubleLessons"), true);
  assert.equal(flagValue({ mergeDoubleLessons: false }, "mergeDoubleLessons"), false);
  assert.equal(flagValue({ haptics: "yes" }, "haptics"), true);
  assert.equal(numberValue({}, "remindBriefingMinutes"), 405);
  assert.equal(numberValue({ remindExamDays: 99 }, "remindExamDays"), 7);
  assert.equal(numberValue({ remindNextLessonLead: 4.7 }, "remindNextLessonLead"), 4);
  assert.equal(parseNumberSetting("remindExamDays", "3"), 3);
  assert.equal(parseNumberSetting("remindExamDays", "3.5"), null);
  assert.equal(parseNumberSetting("remindExamDays", ""), null);
  assert.equal(parseNumberSetting("remindExamDays", "8"), null);
  assert.equal(parseNumberSetting("remindBriefingMinutes", "07:30"), 450);
  assert.equal(parseNumberSetting("remindBriefingMinutes", "07:75"), null);
  assert.equal(minutesToTime(405), "06:45");
});
