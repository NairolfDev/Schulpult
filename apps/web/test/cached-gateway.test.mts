import assert from "node:assert/strict";
import { test } from "node:test";
import { LiveData, dayPlan, schoolResources, shiftDay, weeksAround } from "../../../libs/ui/src/cached-gateway.ts";
import { SchoolCache, memoryStore } from "../../../libs/ui/src/school-cache.ts";
import type { Lesson, SchoolGateway, SchoolSummary } from "../../../libs/ui/src/gateway.ts";

const tick = () => new Promise((resolve) => setTimeout(resolve, 2));
const summary = (title: string, extra: Partial<SchoolSummary> = {}): SchoolSummary => ({
  lessons: [], exams: [{ id: 1, title }], homeworks: [{ id: 2, title }], ...extra,
});
const lesson = (id: number, date: number, rooms: string[]) =>
  ({ id, date, startTime: 800, endTime: 850, subjects: [], teachers: [], rooms: rooms.map((name) => ({ name })) }) as Lesson;

function setup(gateway: Partial<SchoolGateway>, store = memoryStore()) {
  let time = 1e12;
  const cache = new SchoolCache(store, () => time);
  const data = new LiveData(cache);
  data.open("p");
  data.mode = "online";
  return { cache, data, store, res: schoolResources(gateway as SchoolGateway), pass: (minutes: number) => (time += minutes * 60_000), now: () => time };
}

test("days and the weeks to load ahead cross month and year ends", () => {
  assert.equal(shiftDay(20261228, 7), 20270104);
  assert.equal(shiftDay(20270301, -1), 20270228);
  assert.deepEqual(weeksAround(20261221), [20261221, 20261228, 20261214, 20270104, 20270111, 20270118]);
});

test("the saved week is shown at once, replaced afterwards, and survives a network error", async () => {
  const store = memoryStore();
  const first = setup({ week: async () => summary("alt") }, store);
  await first.data.show(first.res.week(20261221));
  await tick();
  let answer!: (value: SchoolSummary) => void;
  let fail = false;
  const next = setup({ week: () => (fail ? Promise.reject(new TypeError("offline")) : new Promise((done) => (answer = done))) }, store);
  next.pass(10);
  const running = next.data.show(next.res.week(20261221));
  await tick();
  const live = next.data.live<SchoolSummary>("week:20261221");
  assert.equal(live.value?.exams[0].title, "alt");
  assert.equal(live.at, 1e12, "Stand ist die Speicherzeit, nicht jetzt");
  assert.equal(live.state, "content");
  answer(summary("neu"));
  await running;
  assert.equal(live.value?.exams[0].title, "neu");
  next.pass(10);
  fail = true;
  await next.data.show(next.res.week(20261221));
  assert.equal(live.value?.exams[0].title, "neu");
  assert.equal(live.state, "contentStale");
});

test("a late answer lands only under its own week and profile", async () => {
  const answers = new Map<number, (value: SchoolSummary) => void>();
  const { data, res } = setup({ week: (start) => new Promise((done) => answers.set(start, done)) });
  const slow = data.show(res.week(20261221));
  const fast = data.show(res.week(20261228));
  await tick();
  answers.get(20261228)!(summary("zweite"));
  await fast;
  answers.get(20261221)!(summary("erste"));
  await slow;
  assert.equal(data.live<SchoolSummary>("week:20261228").value?.exams[0].title, "zweite");
  assert.equal(data.live<SchoolSummary>("week:20261221").value?.exams[0].title, "erste");
  const late = data.show(res.week(20270104));
  await tick();
  data.open("other");
  answers.get(20270104)!(summary("falsches Profil"));
  await late;
  assert.equal(data.live("week:20270104").value, undefined);
  data.open("p");
  await data.show(res.week(20261221));
  assert.equal(data.live<SchoolSummary>("week:20261221").value?.exams[0].title, "erste");
});

test("failing exams keep the timetable and the exams loaded before, with their own time", async () => {
  let answer = summary("bekannt");
  let calls = 0;
  const { data, res, pass } = setup({ week: async () => (calls++, answer) });
  await data.show(res.week(20261221));
  pass(10);
  answer = { lessons: [lesson(1, 20261221, [])], exams: [], homeworks: [], failed: ["exams"] };
  await data.show(res.week(20261221));
  const live = data.live<SchoolSummary>("week:20261221");
  assert.equal(live.value?.lessons.length, 1);
  assert.equal(live.value?.exams[0].title, "bekannt");
  assert.deepEqual(live.value?.savedAt, { exams: 1e12 });
  assert.deepEqual(live.value?.homeworks, []);
  // Ein unvollständiger Stand wird schon nach einer Minute wieder versucht.
  pass(2);
  await data.show(res.week(20261221));
  assert.equal(calls, 3);
  assert.deepEqual(live.value?.savedAt, { exams: 1e12 });
});

test("without a session only saved data is shown; a lost session is reported once", async () => {
  let calls = 0;
  const { data, res, pass } = setup({ messages: async () => { calls++; throw Object.assign(new Error("auth"), { kind: "auth" }); } });
  let lost = 0;
  data.onAuthLost = () => lost++;
  await data.show(res.messages());
  assert.equal(lost, 1);
  assert.equal(data.live("messages").state, "failed");
  data.mode = "connecting";
  await data.show(res.messages());
  assert.equal(data.live("messages").state, "firstLoad");
  data.mode = "offline";
  pass(60);
  await data.show(res.messages());
  assert.equal(data.live("messages").state, "failed");
  assert.equal(calls, 1);
});

test("missing school-year parts keep the saved ones", async () => {
  let context: Record<string, unknown> = { schoolYear: { id: 1 }, timegrid: [1], holidays: [2] };
  const { data, res, pass } = setup({ absenceContext: async () => context as never });
  await data.show(res.context());
  pass(8 * 24 * 60);
  context = { schoolYear: { id: 2 }, timegrid: null, holidays: null };
  await data.show(res.context());
  assert.deepEqual(data.live("context").value, { schoolYear: { id: 2 }, timegrid: [1], holidays: [2] });
});

test("the plan of a day comes from all classes, four at a time, and falls back to the rooms", async () => {
  let active = 0, peak = 0;
  const asked: string[] = [];
  const classes = Array.from({ length: 9 }, (_, i) => ({ id: i + 1, name: `${i}A`, type: 1 as const }));
  const rooms = [{ id: 50, name: "R1", type: 4 as const }];
  const gateway = (denied: number[]) => ({
    timetableFor: async (type: number, id: number, start: number) => {
      asked.push(`${type}:${id}`);
      peak = Math.max(peak, ++active);
      await tick();
      active--;
      if (denied.includes(type)) throw "permission";
      if (id === 3) throw "network";
      return [lesson(id === 2 ? 1 : id, start, ["R1"])];
    },
  }) as unknown as SchoolGateway;
  const plan = await dayPlan(gateway([]), { classes, rooms, teachers: [], subjects: [], timegrid: [] }, 20261222);
  assert.equal(plan.lessons.length, 7, "dieselbe Stunde zweier Klassen zählt einmal");
  assert.equal(plan.missing, 1);
  assert.ok(peak <= 4);
  asked.length = 0;
  const fromRooms = await dayPlan(gateway([1]), { classes, rooms, teachers: [], subjects: [], timegrid: [] }, 20261222);
  assert.deepEqual(fromRooms.lessons.map((l) => l.id), [50]);
  assert.ok(asked.length < 10, "nach einer Ablehnung wird nicht jede Klasse gefragt");
  await assert.rejects(dayPlan(gateway([1, 4]), { classes, rooms, teachers: [], subjects: [], timegrid: [] }, 20261222), (e) => e === "permission");
});
