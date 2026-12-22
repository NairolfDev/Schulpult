import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import * as policy from "../../../libs/ui/src/cache-policy.ts";
import { SchoolCache, limiter, memoryStore, withoutSecrets, type CacheStore } from "../../../libs/ui/src/school-cache.ts";

const rules = JSON.parse(readFileSync(new URL("../../../spec/fixtures/cache_policy.json", import.meta.url), "utf8"));
const later = <T,>() => {
  let resolve!: (value: T) => void, reject!: (error: unknown) => void;
  const promise = new Promise<T>((yes, no) => ((resolve = yes), (reject = no)));
  return { promise, resolve, reject };
};
const tick = () => new Promise((resolve) => setTimeout(resolve, 1));

test("the table and all cases match the shared fixture", () => {
  assert.deepEqual(policy.POLICIES, rules.policies);
  assert.equal(policy.MAX_PARALLEL, rules.maxParallel);
  assert.equal(policy.WEEKS_BEFORE, rules.timetableWeeksBefore);
  assert.equal(policy.WEEKS_AFTER, rules.timetableWeeksAfter);
  assert.equal(policy.KEEP_WEEKS, rules.keepWeeks);
  for (const c of rules.freshCases) assert.equal(policy.isFresh(c.policy, c.ageSeconds), c.fresh, JSON.stringify(c));
  for (const c of rules.stateCases) assert.equal(policy.loadState(c), c.state, JSON.stringify(c));
  const files = rules.filePrefetch;
  assert.equal(policy.FILE_PREFETCH_DEFAULT, files.defaultDesktopWeb);
  assert.equal(policy.FILE_LIMIT_MB, files.limitMb);
  assert.equal(policy.FILE_LIMIT_MB_WEB, files.limitMbWeb);
  for (const c of files.cases) assert.equal(policy.filePrefetchAllowed(c.setting, c.metered), c.allowed, JSON.stringify(c));
});

test("two callers share one request and later callers get the saved value while it is fresh", async () => {
  let time = 1_000_000, calls = 0;
  const cache = new SchoolCache(memoryStore(), () => time);
  const answer = later<string>();
  const fetch = () => (calls++, answer.promise);
  const both = [cache.refresh("a", "k", "school", fetch), cache.refresh("a", "k", "school", fetch, true)];
  answer.resolve("neu");
  const [one, two] = await Promise.all(both);
  assert.deepEqual([one, two].map((e) => e.saved), Array(2).fill({ at: time, value: "neu" }));
  assert.equal(calls, 1);
  time += 299_000;
  await cache.refresh("a", "k", "school", fetch);
  assert.equal(calls, 1);
  time += 1_000;
  await cache.refresh("a", "k", "school", fetch);
  assert.equal(calls, 2);
  // Verstellte Uhr: ein Eintrag aus der Zukunft wird gezeigt, aber neu geladen.
  time -= 3_600_000;
  assert.equal((await cache.peek<string>("a", "k"))?.value, "neu");
  await cache.refresh("a", "k", "school", fetch);
  assert.equal(calls, 3);
});

test("an error keeps the saved value and its time; without one it is a failure, never empty", async () => {
  let time = 5_000_000;
  const cache = new SchoolCache(memoryStore(), () => time);
  await cache.refresh("a", "k", "school", async () => ["Hausübung"]);
  time += 600_000;
  for (const [thrown, failure, state] of [
    [new TypeError("offline"), "network", "contentStale"],
    [Object.assign(new Error("auth"), { kind: "auth" }), "auth", "contentStale"],
    ["permission", "forbidden", "forbidden"],
  ] as const) {
    const entry = await cache.refresh("a", "k", "school", () => Promise.reject(thrown));
    assert.deepEqual(entry, { saved: { at: 5_000_000, value: ["Hausübung"] }, loading: false, failure });
    assert.equal(policy.loadState(entry), state);
  }
  const never = await cache.refresh("a", "leer", "school", () => Promise.reject("network"));
  assert.equal(policy.loadState(never), "failed");
});

test("profiles stay apart and a cleared or closed profile drops running answers", async () => {
  const store = memoryStore();
  const cache = new SchoolCache(store);
  await cache.refresh("a", "k", "school", async () => 1);
  await cache.refresh("b", "k", "school", async () => 2);
  const answer = later<number>();
  const running = cache.refresh("a", "k", "school", () => answer.promise, true);
  await tick();
  await cache.clear("a");
  answer.resolve(3);
  assert.equal((await running).saved, null);
  assert.equal(await cache.peek("a", "k"), null);
  assert.equal((await new SchoolCache(store).peek("b", "k"))?.value, 2);
  const old = later<number>();
  const other = cache.refresh("b", "k", "school", () => old.promise, true);
  await tick();
  cache.close("b");
  old.resolve(99);
  await other;
  assert.equal((await cache.peek("b", "k"))?.value, 2);
});

test("a damaged entry or a failing store counts as missing", async () => {
  const entries: Record<string, unknown> = { text: "{", noTime: { value: 1 }, noValue: { at: 1 }, ok: { at: 1, value: [] } };
  const store = { ...memoryStore(), get: async (_: string, key: string) => {
    if (key === "throws") throw new Error("quota");
    return entries[key] ?? null;
  } } as CacheStore;
  const cache = new SchoolCache(store);
  for (const key of ["text", "noTime", "noValue", "throws", "missing"]) assert.equal(await cache.peek("a", key), null, key);
  assert.deepEqual((await cache.peek("a", "ok"))?.value, []);
  const broken = { get: async () => { throw new Error(); }, set: async () => { throw new Error(); }, delete: async () => {}, clear: async () => {}, size: async () => { throw new Error(); } };
  const memoryOnly = new SchoolCache(broken);
  await memoryOnly.refresh("a", "k", "school", async () => 7);
  assert.equal((await memoryOnly.peek("a", "k"))?.value, 7);
  assert.equal(await memoryOnly.size(), 0);
});

test("at most four requests run, prefetching leaves one place and visible data goes first", async () => {
  const cache = new SchoolCache(memoryStore());
  const order: string[] = [];
  const gates = new Map<string, () => void>();
  const start = (key: string, background: boolean) =>
    cache.refresh("a", key, "school", () => new Promise<string>((done) => (order.push(key), gates.set(key, () => done(key)))), { background });
  const all = ["p1", "p2", "p3", "p4", "p5"].map((key) => start(key, true));
  await tick();
  assert.deepEqual(order, ["p1", "p2", "p3"]);
  all.push(start("klick", false), start("klick2", false));
  await tick();
  assert.deepEqual(order, ["p1", "p2", "p3", "klick"]);
  gates.get("p1")!();
  await tick();
  assert.equal(order.at(-1), "klick2");
  // Ein wartender Vorablade-Auftrag rückt vor, sobald ihn jemand sehen will.
  void start("p5", false);
  gates.get("p2")!();
  await tick();
  assert.equal(order.at(-1), "p5");
  for (let round = 0; round < 8; round++) { gates.forEach((go) => go()); await tick(); }
  await Promise.all(all);
});

test("prefetching follows its own limits and never loads other people's plans", async () => {
  let time = 1e9, calls = 0;
  const cache = new SchoolCache(memoryStore(), () => time);
  const fetch = async () => ++calls;
  await cache.refresh("a", "foreign", "foreign", fetch, { background: true });
  assert.equal(calls, 0);
  await cache.refresh("a", "week", "timetable", fetch, { background: true });
  time += 6 * 3600_000 - 1000;
  await cache.refresh("a", "week", "timetable", fetch, { background: true });
  assert.equal(calls, 1);
  time += 1000;
  await cache.refresh("a", "week", "timetable", fetch, { background: true });
  assert.equal(calls, 2);
});

test("after a write a new request starts even when an older one is still running", async () => {
  const cache = new SchoolCache(memoryStore());
  const before = later<string>();
  const old = cache.refresh("a", "k", "school", () => before.promise);
  const fresh = cache.refresh("a", "k", "school", async () => "nachher", { afterWrite: true });
  before.resolve("vorher");
  assert.equal((await old).saved?.value, "vorher");
  assert.equal((await fresh).saved?.value, "nachher");
  assert.equal((await cache.peek("a", "k"))?.value, "nachher");
});

test("old entries of a group are removed, others stay", async () => {
  const store = memoryStore();
  const cache = new SchoolCache(store);
  await cache.refresh("a", "exams", "school", async () => []);
  for (let week = 1; week <= 14; week++) await cache.refresh("a", `week:${week}`, "timetable", async () => week, { keep: 12 });
  await tick();
  const reopened = new SchoolCache(store);
  assert.equal(await reopened.peek("a", "week:2"), null);
  assert.equal((await reopened.peek("a", "week:3"))?.value, 3);
  assert.equal((await reopened.peek("a", "week:14"))?.value, 14);
  assert.deepEqual((await reopened.peek("a", "exams"))?.value, []);
});

test("addresses with tokens and credentials never reach the store", async () => {
  const store = memoryStore();
  const cache = new SchoolCache(store);
  const value = { text: 'Siehe <a href="https://x.at/f.pdf?token=geheim">Datei</a> und https://orf.at/a?b=1',
    list: ["https://s3.x/a?X-Amz-Signature=geheim", "//max:geheim@x.at/", "wstoken=geheim"] };
  const entry = await cache.refresh("a", "k", "school", async () => value);
  assert.equal(entry.saved?.value, value, "der frische Wert bleibt für die Anzeige vollständig");
  const raw = JSON.stringify(await store.get("a", "k").then(async (v) => v ?? (await tick(), store.get("a", "k"))));
  assert.ok(!raw.includes("geheim"), raw);
  assert.ok(raw.includes("https://orf.at/a?b=1"));
  assert.equal(withoutSecrets("Passwort: siehe Tafel, Token: Zahl"), "Passwort: siehe Tafel, Token: Zahl");
});

test("the network limiter never exceeds its maximum and survives errors", async () => {
  const run = limiter(2);
  let active = 0, peak = 0;
  const work = (fail: boolean) => run(async () => {
    peak = Math.max(peak, ++active);
    await tick();
    active--;
    if (fail) throw new Error("x");
  }).catch(() => undefined);
  await Promise.all(Array.from({ length: 9 }, (_, i) => work(i % 3 === 0)));
  assert.equal(peak, 2);
  assert.equal(active, 0);
});
