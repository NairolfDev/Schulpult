import { test } from "node:test";
import assert from "node:assert/strict";
import { EduvidualCache, cacheEduText } from "../../../libs/ui/src/eduvidual-cache.ts";

const cacheStorage = (): Storage => {
  const values = new Map<string, string>();
  return {
    get length() { return values.size; },
    clear: () => values.clear(),
    getItem: (key) => values.get(key) ?? null,
    key: (index) => [...values.keys()][index] ?? null,
    removeItem: (key) => { values.delete(key); },
    setItem: (key, value) => { values.set(key, value); },
  };
};

test("distinguishes never-loaded snapshots from successful empty reads", () => {
  const cache = new EduvidualCache("school", cacheStorage());
  assert.equal(cache.load("student", "courses"), undefined);
  cache.save("student", "courses", []);
  assert.deepEqual(cache.load("student", "courses")?.value, []);
  assert.equal(cache.load("student", "group", "assignments:1"), undefined);
  cache.save("student", "group", [], "assignments:1");
  assert.deepEqual(cache.load("student", "group", "assignments:1")?.value, []);
});

test("scopes cached reads and invalidates the previous link on replacement or disconnect", () => {
  const storage = cacheStorage();
  const first = new EduvidualCache("school-one", storage);
  const reopened = new EduvidualCache("school-one", storage);
  const second = new EduvidualCache("school-two", storage);
  first.save("student", "courses", [{ id: 1, title: "Test" }]);
  first.save("student", "contents", [], "1");
  assert.equal(reopened.account, "student");
  assert.equal(second.account, undefined);
  assert.equal(reopened.load("different-student", "contents", "1"), undefined);
  first.save("different-student", "courses", [{ id: 2, title: "Test" }]);
  assert.equal(reopened.account, "different-student");
  assert.equal(reopened.load("student", "courses"), undefined);
  assert.equal(reopened.load("different-student", "contents", "1"), undefined);
  reopened.clear();
  first.save("different-student", "contents", [], "1");
  assert.equal(reopened.account, undefined);
});

test("bounds detail storage while keeping the course snapshot", () => {
  const storage = cacheStorage();
  const cache = new EduvidualCache("school", storage);
  cache.save("student", "courses", []);
  for (let id = 0; id < 75; id++)
    cache.save("student", "group", [], String(id));
  assert.deepEqual(cache.load("student", "courses")?.value, []);
  assert.deepEqual(cache.load("student", "group", "74")?.value, []);
  assert.equal(
    Array.from({ length: 75 }, (_, id) => cache.load("student", "group", String(id))).filter(Boolean).length,
    50,
  );
  for (let id = 0; id < 75; id++)
    cache.save("student", "group", [{ id, title: "title", detail: "a".repeat(12_000) }], String(id));
  assert.ok(storage.getItem(storage.key(0)!)!.length <= 500_000);
});

test("redacts visible credential URLs and standalone token or password parameters", () => {
  assert.equal(
    cacheEduText("Files https://user:secret@example.com/course?token=secret and /content?wstoken=secret password: secret"),
    "Files [link] and [redacted] [redacted]",
  );
});

test("finds the newest stored profile for a start without WebUntis", async () => {
  const storage = cacheStorage();
  assert.equal(EduvidualCache.latest(storage), undefined);
  new EduvidualCache("alt", storage).save("anna", "courses", []);
  await new Promise((resolve) => setTimeout(resolve, 5));
  new EduvidualCache("neu", storage).save("ben", "courses", []);
  storage.setItem("schulpult.eduvidual.v1.kaputt", "{");
  storage.setItem("unrelated", "x");
  const latest = EduvidualCache.latest(storage);
  assert.equal(latest?.profile, "neu");
  assert.equal(latest?.account, "ben");
  assert.equal(EduvidualCache.latest(undefined), undefined);
});
