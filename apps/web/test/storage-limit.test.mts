import { test } from "node:test";
import { strict as assert } from "node:assert";
import { EduFileStore, type FileKv, type StoredMaterial } from "../../../libs/ui/src/edu-files.ts";
import { EduvidualCache } from "../../../libs/ui/src/eduvidual-cache.ts";

function memory(): FileKv {
  const map = new Map<string, StoredMaterial>();
  return {
    get: async (k) => map.get(k),
    put: async (k, v) => void map.set(k, v),
    delete: async (k) => void map.delete(k),
    keys: async () => [...map.keys()],
  };
}
const file = (n: number) => ({ moduleId: n, index: 0, name: `f${n}`, mime: "text/plain" });

test("usage counts files and bytes of all profiles", async () => {
  const kv = memory();
  await new EduFileStore(kv, "p1", "a", 100).put(1, file(1), new Uint8Array(10));
  await new EduFileStore(kv, "p2", "b", 100).put(1, file(2), new Uint8Array(5));
  assert.deepEqual(await new EduFileStore(kv, "p1", "a", 100).usage(), { files: 2, bytes: 15 });
});

test("the total limit removes the oldest files first", async () => {
  const kv = memory();
  const store = new EduFileStore(kv, "p1", "a", 25);
  const t = Date.now;
  let now = 1000;
  Date.now = () => now++;
  try {
    await store.put(1, file(1), new Uint8Array(10));
    await store.put(1, file(2), new Uint8Array(10));
    await store.put(1, file(3), new Uint8Array(10));
  } finally {
    Date.now = t;
  }
  assert.deepEqual([...(await store.saved(1))].sort(), ["2:0", "3:0"]);
  assert.deepEqual(await store.usage(), { files: 2, bytes: 20 });
});

test("replacing a file does not count it twice", async () => {
  const store = new EduFileStore(memory(), "p1", "a", 25);
  await store.put(1, file(1), new Uint8Array(20));
  await store.put(1, file(1), new Uint8Array(22));
  assert.deepEqual(await store.usage(), { files: 1, bytes: 22 });
});

test("clearAll empties files and overviews but leaves other keys", async () => {
  const kv = memory();
  await new EduFileStore(kv, "p1", "a").put(1, file(1), new Uint8Array(3));
  await new EduFileStore(kv, "p2", "b").clearAll();
  assert.deepEqual(await new EduFileStore(kv, "p1", "a").usage(), { files: 0, bytes: 0 });

  const data = new Map<string, string>([
    ["schulpult.eduvidual.v1.p1", "12345"],
    ["schulpult.eduvidual.v1.p2", "123"],
    ["schulpult.checkUpdates", "off"],
  ]);
  const storage = {
    get length() { return data.size; },
    key: (i: number) => [...data.keys()][i] ?? null,
    getItem: (k: string) => data.get(k) ?? null,
    removeItem: (k: string) => void data.delete(k),
  } as unknown as Storage;
  assert.equal(EduvidualCache.size(storage), 8);
  EduvidualCache.clearAll(storage);
  assert.deepEqual([...data.keys()], ["schulpult.checkUpdates"]);
});
