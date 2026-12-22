import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { stripTypeScriptTypes } from "node:module";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { LiveData, schoolResources } from "../../../libs/ui/src/cached-gateway.ts";
import { oldItems, timelineCourses, webLink, type CourseItem } from "../../../libs/ui/src/edu-course.ts";
import { imageType } from "../../../libs/ui/src/foreign-html-clean.ts";
import type { SchoolGateway } from "../../../libs/ui/src/gateway.ts";
import { dueDeadlines } from "../../../libs/ui/src/reminders.ts";
import { SchoolCache, memoryStore } from "../../../libs/ui/src/school-cache.ts";
import { parseClassbook } from "../../../libs/ui/src/study-plan.ts";
import { opensHere, untisExtras } from "../../../libs/ui/src/super-resources.ts";

const refuse = (kind: string) => Object.assign(new Error(kind), { kind });
function open(gateway: Partial<SchoolGateway>) {
  let time = 1e12;
  const data = new LiveData(new SchoolCache(memoryStore(), () => time));
  data.open("p");
  data.mode = "online";
  return { data, extras: untisExtras(gateway as SchoolGateway), school: schoolResources(gateway as SchoolGateway), pass: (minutes: number) => (time += minutes * 60_000) };
}

test("a refused area is remembered as not released, a network error never changes that", async () => {
  let error = "permission";
  const { data, extras, pass } = open({ untisRead: async () => { throw refuse(error); } });
  await data.show(extras.officeClasses());
  assert.deepEqual(data.live("office-classes").value, { released: false });
  error = "network";
  pass(5);
  await data.show(extras.officeClasses());
  assert.deepEqual(data.live("office-classes").value, { released: false });
});

test("a released area stays through a network error", async () => {
  let fail = false;
  const { data, extras, pass } = open({ untisRead: async () => { if (fail) throw refuse("network"); return { unreadMessagesCount: 2 }; } });
  await data.show(extras.unread());
  fail = true;
  pass(60);
  await data.show(extras.unread());
  assert.deepEqual(data.live("message-status").value, { released: true, data: 2 });
});

test("messages: old way when refused, not released when that is a web page too", async () => {
  const rows = [{ id: 1, title: "Alt" }];
  const fallback = open({ untisRead: async () => { throw refuse("permission"); }, messages: async () => rows as never });
  await fallback.data.show(fallback.school.messages());
  assert.deepEqual(fallback.data.live("messages").value, rows);
  const page = open({ untisRead: async () => { throw refuse("permission"); }, messages: async () => { throw refuse("response"); } });
  await page.data.show(page.school.messages());
  assert.equal(page.data.live("messages").state, "forbidden");
  const offline = open({ untisRead: async () => { throw refuse("permission"); }, messages: async () => { throw refuse("network"); } });
  await offline.data.show(offline.school.messages());
  assert.equal(offline.data.live("messages").state, "failed");
});

test("planner: class book events step in when the present query is blocked", async () => {
  const gateway = (classbook: unknown) => ({
    plannerData: async () => ({ classbook }),
    untisSelf: async () => ({ personId: 7, classId: 1 }),
    untisRead: async () => ({ data: { classRegEvents: [{ id: 1, subject: "DBI", date: 20261214, text: "Normalformen" }, { id: 2, date: 20261215, text: "Ohne Fach" }] } }),
  }) as unknown as SchoolGateway;
  const load = async (classbook: unknown) => ((await schoolResources(gateway(classbook)).planner(20261215).load()) as { classbook: unknown }).classbook;
  assert.deepEqual(await load([]), []);
  assert.deepEqual(await load(null), [{ date: 20261214, subjectname: "DBI", text: "Normalformen" }, { date: 20261215, subjectname: "", text: "Ohne Fach" }]);
  assert.deepEqual(parseClassbook(await load(null)).map(({ date, subject, text }) => [date, subject, text]), [["2026-12-15", "", "Ohne Fach"], ["2026-12-14", "DBI", "Normalformen"]]);
});

test("an activity opens here only when the school allows every function it needs", () => {
  const item = (opens: string) => ({ opens }) as CourseItem;
  assert.equal(opensHere(item("page"), ["mod_page_get_pages_by_courses"]), "page");
  assert.equal(opensHere(item("page"), []), "web");
  assert.equal(opensHere(item("quiz"), ["mod_quiz_start_attempt"]), "web");
  assert.equal(opensHere(item("files"), []), "files");
  assert.equal(opensHere(item("page"), undefined), "page");
});

test("past courses and contents saved by an older version", () => {
  assert.deepEqual(timelineCourses({ courses: [{ id: 5, fullname: "Netze &amp; mehr", summary: "<p>Alt</p>", progress: 100 }, { id: 0 }] }), [{ id: 5, title: "Netze & mehr", date: "", description: "Alt", progress: 100 }]);
  assert.throws(() => timelineCourses({}));
  const [section] = oldItems([{ id: 1, title: "Woche 1", description: "", modules: [{ id: 9, title: "Skript", type: "resource" }, { id: 10, title: "Hinweis", type: "label" }] }] as never, [{ moduleId: 9 }] as never);
  assert.deepEqual(section.items.map((row) => row.opens), ["files", "text"]);
});

test("deadlines remind today and tomorrow, not when over", () => {
  const now = new Date(2026, 11, 31, 10), at = (day: number, hour: number) => new Date(2026, 11, day, hour).getTime();
  const event = (id: number, time: number) => ({ id, title: `F${id}`, course: "Netze", at: time }) as never;
  const due = dueDeadlines([event(1, at(31, 9)), event(2, at(31, 23)), event(3, at(32, 8)), event(4, at(33, 8))], now);
  assert.deepEqual(due.map(({ id, days, title }) => [id, days, title]), [["edu:2:20261231", 0, "F2 (Netze)"], ["edu:3:20270101", 1, "F3 (Netze)"]]);
});

test("image types come from the bytes", () => {
  const bytes = (text: string) => Uint8Array.from(text, (c) => c.charCodeAt(0));
  assert.equal(imageType(bytes("\x89PNG\r\n")), "image/png");
  assert.equal(imageType(bytes('<?xml version="1.0"?>\n<svg xmlns="x">')), "image/svg+xml");
  assert.equal(imageType(bytes("<!doctype html><title>Login</title>")), "");
});

const chrome = ["C:/Program Files/Google/Chrome/Application/chrome.exe", "/usr/bin/google-chrome", "/usr/bin/chromium"].find(existsSync);
test("foreign HTML loses scripts, handlers and foreign sources (real browser)", { skip: !chrome && "kein Chrome" }, () => {
  const code = stripTypeScriptTypes(readFileSync(new URL("../../../libs/ui/src/foreign-html-clean.ts", import.meta.url), "utf8")).replace(/^import .*$/gm, "").replace(/^export /gm, "");
  const evil = `<p onclick="x()">Text <b>fett</b></p><script>x()</script><iframe src="https://boese.example/a"></iframe><img src="https://boese.example/b.png" onerror="x()"><a href="javascript:x()">J</a><a href="https://gut.example/">G</a><form action="https://boese.example/c"><input name="q" value="1"></form><svg onload="x()"><use href="https://boese.example/d"></use></svg><p style="background:url(https://boese.example/e)">S</p><style>@import "https://boese.example/f";</style><link rel="stylesheet" href="https://boese.example/g"><meta http-equiv="refresh" content="0;url=https://boese.example/h"><base href="https://boese.example/">`;
  const dir = mkdtempSync(join(tmpdir(), "schulpult-"));
  try {
    const page = join(dir, "t.html");
    writeFileSync(page, `<!doctype html><meta charset="utf-8"><pre id="o"></pre><script type="module">const EDU_SITE="https://www.eduvidual.at";const text=(v)=>typeof v==="string"?v:"";${webLink}${code}
document.getElementById("o").textContent = "[[" + btoa(unescape(encodeURIComponent(cleanHtml(new DOMParser(), ${JSON.stringify(evil).replaceAll("</", "<\\/")})))) + "]]";</script>`);
    const dom = execFileSync(chrome!, ["--headless=new", "--disable-gpu", "--no-first-run", `--user-data-dir=${join(dir, "p")}`, "--virtual-time-budget=2000", "--dump-dom", pathToFileURL(page).href], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"], timeout: 60_000 });
    const clean = Buffer.from(/\[\[([\w+/=]+)\]\]/.exec(dom)![1], "base64").toString("utf8");
    assert.match(clean, /<b>fett<\/b>/);
    assert.match(clean, /https:\/\/gut\.example\//);
    assert.match(clean, /name="q"/);
    assert.doesNotMatch(clean, /<script|<style|<link|<meta|<base|javascript:|\son\w+=/i);
    assert.doesNotMatch(clean, /(src|action|style|xlink:href)="[^"]*boese/i);
    assert.doesNotMatch(clean, /<use[^>]*boese/i);
  } finally {
    rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 300 });
  }
});
