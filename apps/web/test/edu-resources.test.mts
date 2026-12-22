import assert from "node:assert/strict";
import { test } from "node:test";
import { LiveData } from "../../../libs/ui/src/cached-gateway.ts";
import { eduResources, migrateEdu, type EduCourse, type EduWords } from "../../../libs/ui/src/edu-resources.ts";
import { EduvidualCache } from "../../../libs/ui/src/eduvidual-cache.ts";
import type { SchoolGateway } from "../../../libs/ui/src/gateway.ts";
import { SchoolCache, memoryStore } from "../../../libs/ui/src/school-cache.ts";

const words = new Proxy({}, { get: (_, key) => (key === "eduStateSubmitted" ? "Abgegeben" : (value: unknown) => `${String(key)}:${value}`) }) as EduWords;
const text = (value: unknown) => (typeof value === "string" ? value.replace(/<[^>]+>/g, "").trim() : "");
const storage = () => {
  const values = new Map<string, string>();
  return {
    get length() { return values.size; },
    clear: () => values.clear(),
    getItem: (key: string) => values.get(key) ?? null,
    key: (index: number) => [...values.keys()][index] ?? null,
    removeItem: (key: string) => void values.delete(key),
    setItem: (key: string, value: string) => void values.set(key, value),
  } as Storage;
};
const setup = (gateway: Partial<SchoolGateway>) => {
  const cache = new SchoolCache(memoryStore());
  const data = new LiveData(cache);
  data.open("edu:p");
  data.mode = "online";
  return { cache, data, res: eduResources(gateway as SchoolGateway, text, () => words, (ms) => String(ms)) };
};

test("sections and files of a course come from one request", async () => {
  let calls = 0;
  const { data, res } = setup({
    eduCourse: async () => (calls++, {
      sections: [{ id: 1, title: "<b>Woche 1</b>", description: "", modules: [{ id: 2, title: "Skript", description: "", type: "resource" }] }],
      files: [{ moduleId: 2, index: 0, name: "skript.pdf", size: 3, mime: "application/pdf" }],
    }),
  });
  await data.show(res.course(7));
  const course = data.live<EduCourse>("course:7").value!;
  assert.equal(calls, 1);
  assert.equal(course.sections[0].title, "Woche 1");
  assert.equal(course.files[0].name, "skript.pdf");
});

test("a malformed Moodle answer is an error, an empty one is empty", async () => {
  let answer: unknown = { warnings: [] };
  const { data, res } = setup({ eduDetail: async () => answer });
  for (const kind of ["assignments", "forums", "quizzes", "grades"] as const) {
    await data.show(res.group(kind, 7));
    assert.equal(data.live(`group:${kind}:7`).state, "failed", kind);
  }
  for (const kind of ["discussions", "posts", "attempts"] as const) {
    await data.show(res.detail(kind, 7));
    assert.equal(data.live(`detail:${kind}:7`).state, "failed", kind);
  }
  await data.show(res.calendar());
  assert.equal(data.live("calendar").state, "failed");
  answer = { courses: [{ assignments: [] }] };
  await data.show(res.group("assignments", 7));
  assert.deepEqual(data.live("group:assignments:7").value, []);
  answer = { courses: [{ assignments: [{ id: 3, name: "Übung", intro: "<p>Text</p>" }] }] };
  await data.show(res.group("assignments", 7), { force: true });
  assert.deepEqual(data.live("group:assignments:7").value, [{ id: 3, title: "Übung", detail: "Text", canStart: false }]);
});

test("notifications are counted and cleaned", async () => {
  const { data, res } = setup({
    eduNotifications: async () => ({ notifications: [
      { id: 1, subject: "Neu", smallmessage: "Hallo", read: false, timecreated: 1700000000 },
      { id: 0, subject: "ungültig" },
      { id: 2, subject: "Alt", fullmessage: "x", read: true },
    ] }),
  });
  await data.show(res.notifications());
  assert.deepEqual(data.live("notifications").value, {
    rows: [
      { id: 1, title: "Neu", text: "Hallo", read: false, date: 1700000000000 },
      { id: 2, title: "Alt", text: "x", read: true, date: undefined },
    ],
    unread: 1,
  });
});

test("saved Eduvidual data of 5.0.1 is taken over once, with its own time", async () => {
  const old = new EduvidualCache("p", storage());
  old.save("anna", "courses", [{ id: 7, title: "Mathe" }]);
  old.save("anna", "contents", [{ id: 1, title: "Woche 1", description: "", modules: [] }], "7");
  old.save("anna", "files", [{ moduleId: 2, index: 0, name: "a.pdf", size: 1, mime: "" }], "7");
  old.save("anna", "group", [{ id: 3, title: "Übung", detail: "" }], "assignments:7");
  const savedAt = old.load("anna", "courses")!.savedAt;
  const { cache, data } = setup({});
  await migrateEdu(cache, "edu:p", old);
  const courses = await data.peek<{ account: string }>("courses");
  assert.deepEqual(courses.value, { account: "anna", courses: [{ id: 7, title: "Mathe" }] });
  assert.equal(courses.at, savedAt);
  assert.equal((await data.peek<EduCourse>("course:7")).value?.files[0].name, "a.pdf");
  assert.equal((await data.peek<unknown[]>("group:assignments:7")).value?.length, 1);
  // Beim zweiten Start gewinnt der neue Stand.
  data.put("courses", { account: "anna", courses: [] });
  await migrateEdu(cache, "edu:p", old);
  assert.deepEqual((await cache.peek<{ courses: unknown[] }>("edu:p", "courses"))?.value.courses, []);
});
