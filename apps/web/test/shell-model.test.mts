import assert from "node:assert/strict";
import { test } from "node:test";
import { BrowserSchoolGateway } from "../src/school-gateway.ts";
import { parseSchools, fnv1a, initials, isoWeek, layoutWeek, lessonProgress, subjectColors, greetingKey } from "../../../libs/ui/src/shell-model.ts";

const lesson = (date: number, startTime: number, endTime: number) => ({
  id: startTime, date, startTime, endTime, subjects: [], rooms: [], teachers: [],
});

test("fnv1a matches the 32-bit reference values", () => {
  assert.equal(fnv1a(""), 0x811c9dc5);
  assert.equal(fnv1a("a"), 0xe40c292c);
  assert.equal(fnv1a("foobar"), 0xbf9cf968);
});

test("subject colours are stable, case-insensitive and have no purple", () => {
  assert.deepEqual(subjectColors("dbi", false), subjectColors(" DBI ", false));
  assert.equal(subjectColors("", false).stripe, "#475569");
  for (const s of ["AM", "D", "E", "GGP", "RK", "WIR", "SYP", "NVS", "POS"])
    for (const dark of [false, true]) assert.match(subjectColors(s, dark).stripe, /^#[0-9A-F]{6}$/);
});

test("week layout puts double lessons over two rows", () => {
  const layout = layoutWeek([
    [lesson(1, 800, 850), lesson(1, 850, 940)],
    [lesson(2, 800, 940)],
  ]);
  assert.deepEqual(layout.slots, [800, 850]);
  assert.deepEqual(layout.columns[1][0], { lesson: lesson(2, 800, 940), row: 1, span: 2 });
  assert.equal(layout.columns[0][1].row, 2);
});

test("progress is only reported while the lesson runs", () => {
  const l = lesson(20261215, 955, 1045);
  assert.equal(lessonProgress(l, 20261215, new Date(2026, 11, 15, 10, 20)), 0.5);
  assert.equal(lessonProgress(l, 20261215, new Date(2026, 11, 15, 11, 0)), null);
  assert.equal(lessonProgress(l, 20261216, new Date(2026, 11, 15, 10, 20)), null);
});

test("initials, calendar week and greeting", () => {
  assert.equal(initials("max.mustermann"), "MM");
  assert.equal(initials("anna"), "A");
  assert.equal(isoWeek(new Date(2026, 11, 15)), 51);
  assert.equal(greetingKey(new Date(2026, 11, 15, 9)), "morning");
});

test("school search parses the WebUntis answer and drops entries without server", () => {
  const answer = { result: { schools: [
    { server: "demo.webuntis.com", loginName: "demo", displayName: "Demo Schule", address: "1010 Wien" },
    { server: "", loginName: "x" },
  ] } };
  assert.deepEqual(parseSchools(answer), [{ server: "demo.webuntis.com", loginName: "demo", displayName: "Demo Schule", address: "1010 Wien" }]);
  assert.deepEqual(parseSchools({ error: { code: -6003 } }), []);
});

test("browser gateway searches schools through the same-origin proxy and skips short queries", async () => {
  const calls: string[] = [];
  const mock: typeof fetch = async (endpoint, init) => {
    calls.push(String(endpoint));
    assert.equal(JSON.parse(String(init?.body)).params[0].search, "gries");
    return Response.json({ result: { schools: [{ server: "a.webuntis.com", loginName: "a", displayName: "A", address: "Ort" }] } });
  };
  const gateway = new BrowserSchoolGateway(mock);
  assert.deepEqual(await gateway.searchSchools("ab"), []);
  assert.equal((await gateway.searchSchools(" gries ")).length, 1);
  assert.deepEqual(calls, ["/untis/mobile.webuntis.com/ms/schoolquery2"]);
});

test("simultaneous lessons get lanes side by side, others stay as they are", () => {
  const [day] = layoutWeek([[lesson(1, 800, 850), lesson(1, 850, 940), lesson(2, 800, 940), lesson(3, 850, 940), lesson(4, 940, 1030)]]).columns;
  assert.deepEqual(day.map(({ lane, lanes }) => [lane, lanes]), [[1, 3], [1, 3], [0, 3], [2, 3], [undefined, undefined]]);
  assert.deepEqual(layoutWeek([[lesson(1, 800, 850), lesson(2, 800, 850)]]).columns[0].map(({ lane, lanes }) => [lane, lanes]), [[0, 2], [1, 2]]);
});
