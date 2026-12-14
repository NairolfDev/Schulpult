import { test } from "node:test";
import { strict as assert } from "node:assert";
import {
  courseFileList,
  courseFileUrl,
} from "../src/school-gateway.ts";
import {
  EduFileStore,
  type FileKv,
  type StoredMaterial,
} from "../../../libs/ui/src/edu-files.ts";

const contents = [
  {
    id: 1,
    modules: [
      {
        id: 10,
        modname: "resource",
        contents: [
          { type: "file", filename: "a.pdf", filesize: 5, mimetype: "application/pdf", fileurl: "https://www.eduvidual.at/pluginfile.php/1/a.pdf" },
          { type: "url", filename: "link", fileurl: "https://example.com" },
          { type: "file", filename: "b.txt", filesize: 3, mimetype: "text/plain", fileurl: "https://www.eduvidual.at/pluginfile.php/1/b.txt" },
        ],
      },
      { id: 11, modname: "page", contents: [{ type: "content", content: "x" }] },
    ],
  },
];

test("lists only files and never exposes URLs", () => {
  const list = courseFileList(contents);
  assert.deepEqual(list, [
    { moduleId: 10, index: 0, name: "a.pdf", size: 5, mime: "application/pdf" },
    { moduleId: 10, index: 1, name: "b.txt", size: 3, mime: "text/plain" },
  ]);
  assert.ok(!JSON.stringify(list).includes("pluginfile"));
  assert.equal(courseFileUrl(contents, 10, 1)?.size, 3);
  assert.equal(courseFileUrl(contents, 10, 2), undefined);
  assert.equal(courseFileUrl(contents, 11, 0), undefined);
  assert.deepEqual(courseFileList("x"), []);
});

function memory(): FileKv {
  const map = new Map<string, StoredMaterial>();
  return {
    get: async (k) => map.get(k),
    put: async (k, v) => void map.set(k, v),
    delete: async (k) => void map.delete(k),
    keys: async () => [...map.keys()],
  };
}

test("offline store is separated by account and can be cleared", async () => {
  const kv = memory();
  const m = { moduleId: 10, index: 0, name: "a.pdf", mime: "application/pdf" };
  const mine = new EduFileStore(kv, "p1", "anna");
  await mine.put(5, m, new Uint8Array([1, 2]));
  assert.deepEqual([...(await mine.saved(5))], ["10:0"]);
  assert.deepEqual([...(await mine.saved(6))], []);
  assert.deepEqual([...(await new EduFileStore(kv, "p1", "bert").saved(5))], []);
  assert.deepEqual([...(await mine.get(5, m))!.bytes], [1, 2]);
  await assert.rejects(mine.put(5, m, new Uint8Array()));
  await new EduFileStore(kv, "p2", "anna").put(5, m, new Uint8Array([9]));
  await mine.remove(5, m);
  assert.equal(await mine.get(5, m), undefined);
  await new EduFileStore(kv, "p2", "x").clearProfile();
  assert.deepEqual(await kv.keys(), []);
});
