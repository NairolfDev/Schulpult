import assert from "node:assert/strict";
import { test } from "node:test";
import { EduDraftStore } from "../../../libs/ui/src/edu-drafts.ts";

const memory = (): Storage => {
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

test("drafts persist per profile, account and assignment and survive a new instance", () => {
  const storage = memory();
  new EduDraftStore("p", storage).set("anna", 1, 2, "Mein Text");
  const again = new EduDraftStore("p", storage);
  assert.equal(again.get("anna", 1, 2), "Mein Text");
  assert.equal(again.get("ben", 1, 2), undefined);
  assert.equal(again.get("anna", 1, 3), undefined);
  assert.equal(new EduDraftStore("q", storage).get("anna", 1, 2), undefined);
});

test("empty text and remove delete the draft and the storage entry", () => {
  const storage = memory();
  const store = new EduDraftStore("p", storage);
  store.set("a", 1, 2, "x");
  store.set("a", 1, 2, "");
  assert.equal(store.get("a", 1, 2), undefined);
  assert.equal(storage.length, 0);
  store.set("a", 1, 2, "y");
  store.remove("a", 1, 2);
  assert.equal(storage.length, 0);
});

test("keeps only the newest drafts and tolerates broken storage", () => {
  const storage = memory();
  const store = new EduDraftStore("p", storage);
  for (let i = 1; i <= 60; i++) store.set("a", 1, i, `t${i}`);
  const kept = Array.from({ length: 60 }, (_, i) => store.get("a", 1, i + 1)).filter(Boolean);
  assert.equal(kept.length, 50);
  storage.setItem("schulpult.eduDrafts.v1.p", "{kaputt");
  assert.equal(store.get("a", 1, 60), undefined);
  store.set("a", 1, 1, "neu");
  assert.equal(store.get("a", 1, 1), "neu");
  assert.equal(new EduDraftStore("p").get("a", 1, 1), undefined);
});
