import assert from "node:assert/strict";
import { test } from "node:test";
import { absenceLevel } from "../../../libs/ui/src/absence-calendar.ts";

test("Warnstufen wie AbsenceSeverity in Flutter", () => {
  assert.equal(absenceLevel(0, 32), "none");
  assert.equal(absenceLevel(1, 32), "low");
  assert.equal(absenceLevel(12, 32), "low");
  assert.equal(absenceLevel(13, 32), "elevated"); // 13/32 >= 0,4
  assert.equal(absenceLevel(23, 32), "elevated");
  assert.equal(absenceLevel(24, 32), "high");
  assert.equal(absenceLevel(32, 32), "critical");
  assert.equal(absenceLevel(5, 0), "low");
});
