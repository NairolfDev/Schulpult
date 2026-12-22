import assert from "node:assert/strict";
import { test } from "node:test";
import { BrowserSchoolGateway, messageItems } from "../src/school-gateway.ts";

/** Schule, deren Token abläuft; `answer` liefert die REST-Antworten. */
function school(answer: (path: string, token: string | null) => Response | Promise<Response>, options: { cookieAlive?: () => boolean } = {}) {
  const calls: string[] = [];
  let tokens = 0, active = 0, peak = 0;
  const request: typeof fetch = async (endpoint, init) => {
    const url = String(endpoint);
    const method = typeof init?.body === "string" ? JSON.parse(init.body).method : url.replace(/^.*\/api\//, "").replace(/\?.*/, "");
    calls.push(method);
    peak = Math.max(peak, ++active);
    await new Promise((resolve) => setTimeout(resolve, 2));
    active--;
    const alive = options.cookieAlive?.() ?? true;
    if (method === "authenticate") return Response.json({ result: { personId: 7, personType: 5, sessionId: "s" } });
    if (method === "token/new") return alive ? new Response(`a.${++tokens}.c`) : new Response(null, { status: 401 });
    if (method === "getTimetable") return Response.json({ result: [] });
    if (url.includes("jsonrpc")) return alive ? Response.json({ result: {} }) : Response.json({ error: { code: -8520 } });
    return answer(method, new Headers(init?.headers).get("Authorization"));
  };
  const gateway = new BrowserSchoolGateway(request);
  const login = () => gateway.connect({ server: "demo.webuntis.com", school: "demo", username: "max", password: "x" });
  return { gateway, calls, login, peak: () => peak };
}
const count = (calls: string[], name: string) => calls.filter((call) => call === name).length;

test("parallel requests with an expired token renew it once and all continue", async () => {
  const { gateway, calls, login } = school((_, token) =>
    token === "Bearer a.2.c" ? Response.json({ incomingMessages: [], absences: [] }) : new Response(null, { status: 401 }));
  await login();
  const [messages, absences, week] = await Promise.all([gateway.messages(), gateway.absences(20260901, 20270701), gateway.week(20261221, 20261227)]);
  assert.deepEqual([messages, absences, week.exams, week.failed], [[], [], [], undefined]);
  assert.equal(count(calls, "token/new"), 2);
  assert.equal(count(calls, "authenticate"), 1);
});

test("a dead session is reported as such, a single blocked area is not", async () => {
  let alive = true;
  const { gateway, login } = school(() => new Response(null, { status: 401 }), { cookieAlive: () => alive });
  await login();
  await assert.rejects(gateway.messages(), { kind: "permission" });
  assert.deepEqual((await gateway.week(20261221, 20261227)).unavailable, ["exams", "homeworks"]);
  alive = false;
  await assert.rejects(gateway.messages(), { kind: "auth" });
  await assert.rejects(gateway.week(20261221, 20261227), { kind: "auth" });
});

test("failing exams or homework do not fail the timetable", async () => {
  const { gateway, login } = school((path) => {
    if (path === "exams") throw new TypeError("offline");
    return new Response("kaputt", { status: 200 });
  });
  await login();
  const week = await gateway.week(20261221, 20261227);
  assert.deepEqual(week.failed, ["exams", "homeworks"]);
  assert.deepEqual(week.unavailable, []);
});

test("never more than four requests at once", async () => {
  const { gateway, login, peak } = school(() => Response.json({}));
  await login();
  await Promise.all([1, 2, 3, 4, 5].map((week) => gateway.week(20261200 + week, 20261206 + week)));
  assert.equal(peak(), 4);
});

test("messages carry the sender and include those that need a confirmation", () => {
  const items = messageItems({
    incomingMessages: [{ id: 1, subject: "Alt", sentDateTime: "2026-12-01T08:00", sender: { displayName: "Fr. Berger" }, contentPreview: "Kurz", isMessageRead: true }],
    readConfirmationMessages: [
      { id: 2, subject: "Bitte bestätigen", sentDateTime: "2026-12-10T08:00", sender: "Direktion", isMessageRead: false },
      { id: 1, subject: "Alt", sentDateTime: "2026-12-01T08:00" },
    ],
  });
  assert.deepEqual(items.map((item) => [item.id, item.sender ?? "", item.isRead]), [[2, "Direktion", false], [1, "Fr. Berger", true]]);
  assert.deepEqual(messageItems({ data: { incomingMessages: [{ id: 3, subject: "x" }] } }).map((item) => item.id), [3]);
});

test("the full message text is loaded by its number", async () => {
  const { gateway, login } = school((path) => {
    assert.equal(path, "rest/view/v1/messages/9");
    return Response.json({ id: 9, content: "<p>Ganzer Text</p>", sender: { name: "Hr. Huber" }, attachments: [{ name: "plan.pdf", url: "https://x/?token=geheim" }] });
  });
  await login();
  assert.deepEqual(await gateway.messageDetail(9), { text: "<p>Ganzer Text</p>", sender: "Hr. Huber", attachments: ["plan.pdf"] });
  await assert.rejects(gateway.messageDetail(-1), { kind: "input" });
});
