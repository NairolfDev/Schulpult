import assert from "node:assert/strict";
import { test } from "node:test";
import { absenceMinutes, gaugeDash } from "../../../libs/ui/src/absence-calendar.ts";

test("Ring: Füllung begrenzt auf 0 bis 100 %", () => {
  assert.deepEqual(gaugeDash(16, 32), { track: 75, value: 37.5 });
  assert.equal(gaugeDash(99, 32).value, 75);
  assert.equal(gaugeDash(-1, 32).value, 0);
  assert.equal(gaugeDash(5, 0).value, 0);
});

test("Minuten wie Flutter: eintägig Ende minus Beginn, mehrtägig 50 je Einheit", () => {
  assert.equal(absenceMinutes({ date: "20261012", endDate: "20261012", startTime: "800", endTime: "950" } as never), 110);
  // Montag bis Dienstag ohne Raster: je 540 Min. -> 11 Einheiten à 50
  assert.equal(absenceMinutes({ date: "20261012", endDate: "20261013", startTime: "0" } as never), 2 * 11 * 50);
});
