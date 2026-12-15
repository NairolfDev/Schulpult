import { test } from "node:test";
import assert from "node:assert/strict";
import {
  browserStorageInfo,
  eduErrorCode,
  eduSessionLost,
  effectiveLimit,
  requestPersistence,
} from "../../../libs/ui/src/edu-session.ts";

test("maps desktop strings and browser error kinds to one code", () => {
  assert.equal(eduErrorCode("edu_network"), "edu_network");
  assert.equal(eduErrorCode({ kind: "auth" }), "edu_auth");
  assert.equal(eduErrorCode({ kind: "network" }), "edu_network");
  assert.equal(eduErrorCode({ kind: "permission" }), "edu_denied");
  assert.equal(eduErrorCode(new Error("x")), "edu_failure");
  assert.equal(eduErrorCode(null), "edu_failure");
});

test("only an auth failure ends the session", () => {
  assert.equal(eduSessionLost({ kind: "auth" }), true);
  assert.equal(eduSessionLost("edu_auth"), true);
  assert.equal(eduSessionLost({ kind: "network" }), false);
  assert.equal(eduSessionLost(new Error("offline")), false);
});

test("the limit never exceeds half of the browser quota", () => {
  const cap = 200 * 1024 * 1024;
  assert.equal(effectiveLimit(cap), cap);
  assert.equal(effectiveLimit(cap, {}), cap);
  assert.equal(effectiveLimit(cap, { quota: 0 }), cap);
  assert.equal(effectiveLimit(cap, { quota: 10_000 }), 5_000);
  assert.equal(effectiveLimit(cap, { quota: 10 * cap }), cap);
});

test("storage info tolerates missing and failing browser APIs", async () => {
  assert.deepEqual(await browserStorageInfo(undefined), { usage: undefined, quota: undefined, persisted: undefined });
  const info = await browserStorageInfo({
    estimate: async () => ({ usage: 5, quota: 50 }),
    persisted: async () => { throw new Error("no"); },
  });
  assert.deepEqual(info, { usage: 5, quota: 50, persisted: undefined });
});

test("persistence is requested once and failures are not fatal", async () => {
  let asked = 0;
  assert.equal(await requestPersistence(undefined), false);
  assert.equal(await requestPersistence({ persisted: async () => true, persist: async () => { asked++; return true; } }), true);
  assert.equal(asked, 0);
  assert.equal(await requestPersistence({ persisted: async () => false, persist: async () => { asked++; return true; } }), true);
  assert.equal(asked, 1);
  assert.equal(await requestPersistence({ persist: async () => { throw new Error("x"); } }), false);
});
