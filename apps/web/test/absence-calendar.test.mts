import { test } from "node:test";
import { strict as assert } from "node:assert";
import {
  absenceCalendar,
  absenceStamp,
  absenceUnits,
} from "../../../libs/ui/src/absence-calendar.ts";

test("school year, deduplicated timegrid, half overlaps and holidays", () => {
  const cal = absenceCalendar({
    schoolYear: { dateRange: { start: "2026-09-01", end: "2027-07-09" } },
    timegrid: [
      {
        timeUnits: [
          { name: "1", startTime: 800, endTime: 850 },
          { name: "2", startTime: 900, endTime: 950 },
        ],
      },
      { timeUnits: [{ name: "1", startTime: 800, endTime: 850 }] },
    ],
    holidays: [{ startDate: 20260907, endDate: 20260907 }],
  });
  assert.equal(absenceStamp(cal.year.start), 20260901);
  assert.equal(cal.slots.length, 2);
  assert.equal(
    absenceUnits(
      {
        id: 1,
        title: "",
        date: 20260904,
        endDate: 20260908,
        startTime: 825,
        endTime: 925,
      },
      cal,
    ),
    4,
  );
  assert.equal(
    absenceUnits(
      {
        id: 2,
        title: "",
        date: 20260908,
        endDate: 20260908,
        startTime: 826,
        endTime: 924,
      },
      cal,
    ),
    0,
  );
});

test("missing data sources fall back independently", () => {
  const cal = absenceCalendar(
    { schoolYear: null, timegrid: null, holidays: [] },
    new Date(2026, 9, 1),
  );
  assert.equal(absenceStamp(cal.year.start), 20260901);
  assert.equal(cal.yearFallback, true);
  assert.equal(cal.gridFallback, true);
  assert.equal(cal.holidaysUnavailable, false);
  assert.equal(
    absenceUnits(
      {
        id: 1,
        title: "",
        date: 20260908,
        endDate: 20260908,
        startTime: 800,
        endTime: 940,
      },
      cal,
    ),
    2,
  );
});
