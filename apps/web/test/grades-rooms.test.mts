import assert from "node:assert/strict";
import { test } from "node:test";
import { masterEntities, timegridSlots } from "../src/school-gateway.ts";
import { emptySources, search } from "../../../libs/ui/src/search.ts";

test("masterEntities filters invalid entries, keeps distinct longName, and sorts", () => {
  const result = masterEntities(
    [
      { id: 2, name: "B201", longName: "Labor 2" },
      { id: 1, name: "A101", longName: "A101" },
      { id: 0, name: "INVALID" },
      { id: 3, name: "" },
    ],
    4,
  );
  assert.deepEqual(result, [
    { id: 1, name: "A101", type: 4 },
    { id: 2, name: "B201", longName: "Labor 2", type: 4 },
  ]);
});

test("timegridSlots deduplicates, drops invalid ranges, and sorts by startTime", () => {
  const slots = timegridSlots([
    {
      timeUnits: [
        { name: "2", startTime: 855, endTime: 945 },
        { name: "1", startTime: 800, endTime: 850 },
        { name: "1", startTime: 800, endTime: 850 },
        { name: "bad", startTime: 950, endTime: 900 },
      ],
    },
  ]);
  assert.deepEqual(slots, [
    { name: "1", startTime: 800, endTime: 850 },
    { name: "2", startTime: 855, endTime: 945 },
  ]);
});

test("grade search hits route directly to the dedicated grades view", () => {
  const hits = search("mathe", {
    ...emptySources,
    grades: [{ id: "g1", subject: "AM", subjectLongName: "Angewandte Mathematik", title: "1. Schularbeit" }],
  });
  assert.equal(hits.length, 1);
  assert.equal(hits[0].kind, "grade");
  assert.equal(hits[0].target.view, "grades");
});
