import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { runInNewContext } from "node:vm";

const origin = "https://schule.test";
const page = (name: string) => `<html><head><link rel="stylesheet" href="${name}.css"><link rel="manifest" href="manifest.webmanifest"></head><script src="${name}.js" type="module"></script></html>`;
const html = (body: string) => new Response(body, { headers: { "content-type": "text/html" } });

/** Führt sw.js mit nachgebautem Cache aus. */
function worker(saved: Record<string, Record<string, string>> = {}) {
  const stores = new Map(Object.entries(saved).map(([name, entries]) => [name, new Map(Object.entries(entries).map(([url, body]) => [url, new Response(body)]))]));
  const url = (key: string | Request) => (typeof key === "string" ? key : key.url);
  const open = async (name: string) => {
    if (!stores.has(name)) stores.set(name, new Map());
    const entries = stores.get(name)!;
    return {
      match: async (key: string) => entries.get(url(key))?.clone(),
      put: async (key: string, value: Response) => void entries.set(url(key), value),
      delete: async (key: string) => entries.delete(url(key)),
    };
  };
  const caches = { open, keys: async () => [...stores.keys()], delete: async (name: string) => stores.delete(name), match: async (key: string, { cacheName }: { cacheName: string }) => (await open(cacheName)).match(key) };
  const files: Record<string, () => Response> = {};
  const requested: string[] = [];
  let online = true;
  const fetch = async (request: string | Request) => {
    const path = url(request).replace(origin, "");
    requested.push(path);
    if (!online) throw new TypeError("offline");
    return (files[path] ?? files["/"])();
  };
  const listeners: Record<string, (event: any) => void> = {};
  const self = { location: new URL(origin), addEventListener: (name: string, run: (event: any) => void) => (listeners[name] = run), skipWaiting: () => {}, clients: { claim: async () => {} } };
  runInNewContext(readFileSync(new URL("../src/pwa/sw.js", import.meta.url), "utf8"), { self, caches, fetch, URL, Response, Promise });
  const fire = async (name: string, event: Record<string, unknown> = {}) => {
    const waits: Promise<unknown>[] = [];
    let answer: Promise<Response> | undefined;
    listeners[name]({ ...event, waitUntil: (p: Promise<unknown>) => waits.push(p), respondWith: (p: Promise<Response>) => (answer = p) });
    const response = await answer;
    await Promise.all(waits);
    return response;
  };
  const get = (path: string, mode = "cors", method = "GET") => fire("fetch", { request: { url: path.startsWith("http") ? path : origin + path, method, mode } });
  const deploy = (name: string) => {
    for (const path of Object.keys(files)) delete files[path];
    files["/"] = () => html(page(name));
    files[`/${name}.js`] = () => new Response(name, { headers: { "content-type": "text/javascript" } });
    files[`/${name}.css`] = () => new Response(name, { headers: { "content-type": "text/css" } });
  };
  return { stores, files, requested, fire, get, deploy, offline: () => (online = false) };
}

test("the app starts without network and never stores school answers", async () => {
  const sw = worker();
  sw.deploy("a");
  await sw.fire("install");
  assert.equal(await sw.get("/untis/demo.webuntis.com/WebUntis/api/exams"), undefined);
  assert.equal(await sw.get("/untis/demo.webuntis.com/x.png"), undefined);
  assert.equal(await sw.get("https://www.eduvidual.at/a.png"), undefined);
  assert.equal(await sw.get("/a.js", "cors", "POST"), undefined);
  sw.offline();
  assert.match(await (await sw.get("/", "navigate"))!.text(), /a\.js/);
  assert.equal(await (await sw.get("/a.js"))!.text(), "a");
  assert.deepEqual([...sw.stores.get("schulpult-app-1")!.keys()].sort(), ["/", "/a.css", "/a.js"].map((path) => origin + path));
});

test("a new version is used only once it is complete", async () => {
  const sw = worker();
  sw.deploy("a");
  await sw.fire("install");
  sw.deploy("b");
  delete sw.files["/b.js"]; // Das Hosting liefert dafür die Startseite.
  await sw.get("/", "navigate");
  assert.match(await (await sw.get("/", "navigate"))!.text(), /a\.js/);
  sw.deploy("b");
  await sw.get("/", "navigate");
  assert.match(await (await sw.get("/", "navigate"))!.text(), /b\.js/);
  assert.equal(sw.stores.get("schulpult-app-1")!.has(`${origin}/a.js`), false);
});

test("fonts of the stylesheet are stored for offline use and never block an update", async () => {
  const sw = worker();
  const css = (font: string) => () => new Response(`@font-face{src:url("./media/${font}.woff") format("woff")}@font-face{src:url(./media/fehlt.woff)}`, { headers: { "content-type": "text/css" } });
  const font = () => new Response("wOFF", { headers: { "content-type": "font/woff" } });
  sw.deploy("a");
  sw.files["/a.css"] = css("eins");
  sw.files["/media/eins.woff"] = font;
  await sw.fire("install");
  const store = sw.stores.get("schulpult-app-1")!;
  assert.ok(store.has(`${origin}/media/eins.woff`));
  assert.equal(store.has(`${origin}/media/fehlt.woff`), false); // Das Hosting liefert dafür die Startseite.
  sw.deploy("b");
  sw.files["/b.css"] = css("zwei");
  sw.files["/media/zwei.woff"] = font;
  await sw.get("/", "navigate");
  assert.match(await (await sw.get("/", "navigate"))!.text(), /b\.js/);
  assert.deepEqual([store.has(`${origin}/media/eins.woff`), store.has(`${origin}/media/zwei.woff`)], [false, true]);
  sw.offline();
  assert.equal(await (await sw.get("/media/zwei.woff"))!.text(), "wOFF");
});

test("the old Flutter cache is removed, other caches stay", async () => {
  const sw = worker({ "flutter-app-cache": { x: "alt" }, "flutter-temp-cache": {}, "flutter-app-manifest": {}, fremd: {} });
  await sw.fire("activate");
  assert.deepEqual([...sw.stores.keys()], ["fremd"]);
  assert.match(readFileSync(new URL("../src/pwa/flutter_service_worker.js", import.meta.url), "utf8"), /importScripts\("\/sw\.js"\)/);
});
