import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { callFailure } from "../../../libs/ui/src/calls.ts";
import { failureOf } from "../../../libs/ui/src/cache-policy.ts";
import { newPassport } from "../../../libs/ui/src/edu-course.ts";
import { LocalDrafts } from "../../../libs/ui/src/local-drafts.ts";
import { BrowserSchoolGateway } from "../src/school-gateway.ts";

const read = (name: string) => JSON.parse(readFileSync(new URL(`../../../spec/fixtures/${name}.json`, import.meta.url), "utf8"));
const edu = read("eduvidual"), fixture = read("superschul");
type Seen = { url: string; init: RequestInit };

/** Angemeldetes Gateway; `answer` beantwortet alles nach der Anmeldung. */
async function signedIn(answer: (url: string, init: RequestInit) => Response | Promise<Response>) {
  const seen: Seen[] = [];
  let ready = false;
  const gateway = new BrowserSchoolGateway(async (input, init = {}) => {
    const url = String(input), body = init.body instanceof URLSearchParams ? init.body : null, fn = body?.get("wsfunction");
    if (!ready) {
      if (url.includes("jsonrpc")) return Response.json({ result: { personId: 7, personType: 5, klasseId: 3, sessionId: "geheim-cookie" } });
      if (url.endsWith("/token/new")) return Response.json({ token: "geheim-bearer" });
      if (fn === "core_webservice_get_site_info") return Response.json({ ...edu.site_info, userid: 42 });
      if (fn) return Response.json(edu.courses_end);
    }
    seen.push({ url, init });
    return answer(url, init);
  });
  await gateway.connect({ server: "fixture.webuntis.com", school: "f", username: "f", password: "f" });
  const { username } = await gateway.connectEduvidualToken("geheimtoken");
  assert.equal(username, "fixture");
  ready = true;
  return { gateway, seen };
}
const kind = (want: string) => (error: unknown) => callFailure(error).kind === want;

test("Moodle calls: only listed functions, flat params, rights and network errors stay apart", async () => {
  let answer: () => Response = () => Response.json([]);
  const { gateway, seen } = await signedIn(() => answer());
  assert.deepEqual((await gateway.eduSite()).userId, 42);
  assert.ok((await gateway.eduSite()).functions.includes("mod_assign_get_assignments"));
  await gateway.eduRead("core_course_get_contents", { courseid: 701 });
  const body = seen[0].init.body as URLSearchParams;
  assert.equal(body.get("wsfunction"), "core_course_get_contents");
  assert.equal(body.get("courseid"), "701");
  assert.ok(!seen[0].url.includes("geheimtoken"));
  await assert.rejects(gateway.eduRead("core_user_get_users", {}), kind("input"));
  await assert.rejects(gateway.eduRead("mod_quiz_process_attempt", {}), kind("input"));
  await assert.rejects(gateway.eduSend("mod_quiz_get_attempt_data", {}), kind("input"));
  assert.equal(seen.length, 1);
  for (const code of ["accessexception", "nopermissions"]) {
    answer = () => Response.json({ exception: "x", errorcode: code, message: "Nein" });
    await assert.rejects(gateway.eduRead("mod_choice_get_choice_options", { choiceid: 1 }), (e) => failureOf(e) === "forbidden");
  }
  answer = () => Response.json({ exception: "x", errorcode: "noreview", message: "Erst später" });
  await assert.rejects(gateway.eduRead("mod_quiz_get_attempt_review", {}), (e) => kind("moodle")(e) && callFailure(e).detail === "Erst später" && failureOf(e) === "network");
  answer = () => Response.json({ exception: "x", errorcode: "invalidtoken" });
  await assert.rejects(gateway.eduRead("mod_quiz_get_attempt_review", {}), kind("auth"));
  answer = () => { throw new TypeError("offline"); };
  await assert.rejects(gateway.eduRead("mod_quiz_get_attempt_review", {}), (e) => failureOf(e) === "network");
});

test("a write is sent once: lost answers are uncertain, refusals are clear", async () => {
  let answer: () => Response = () => Response.json({ status: true });
  const { gateway, seen } = await signedIn(() => answer());
  await gateway.eduSend("mod_quiz_save_attempt", { attemptid: 1 });
  for (const lost of [() => { throw new TypeError("offline"); }, () => new Response("kaputt", { status: 502 }), () => new Response("<html>")]) {
    seen.length = 0;
    answer = lost;
    await assert.rejects(gateway.eduSend("mod_quiz_process_attempt", { attemptid: 1 }), kind("uncertain"));
    assert.equal(seen.length, 1);
  }
  answer = () => Response.json({ exception: "x", errorcode: "attemptalreadyclosed", message: "zu" });
  await assert.rejects(gateway.eduSend("mod_quiz_process_attempt", { attemptid: 1 }), kind("moodle"));
});

test("WebUntis: listed paths, HTML means not released, network errors do not", async () => {
  let answer: (url: string) => Response = () => Response.json(fixture.untisMessages.response);
  const { gateway, seen } = await signedIn((url) => answer(url));
  assert.deepEqual(await gateway.untisSelf(), { personId: 7, classId: 3 });
  await gateway.untisRead("public/officehours/hours", { date: 20261214, klasseId: 3 });
  assert.equal(seen[0].url, "/untis/fixture.webuntis.com/WebUntis/api/public/officehours/hours?date=20261214&klasseId=3");
  await assert.rejects(gateway.untisRead("token/new"), kind("input"));
  await assert.rejects(gateway.untisRead("rest/view/v2/messages/users"), kind("input"));
  answer = () => new Response("<html>login</html>");
  await assert.rejects(gateway.untisRead("public/officehours/classes"), (e) => failureOf(e) === "forbidden");
  for (const status of [403, 404]) {
    answer = () => new Response("", { status });
    await assert.rejects(gateway.untisRead("rest/view/v1/messages/permissions"), (e) => failureOf(e) === "forbidden");
  }
  answer = (url) => url.endsWith("/token/new") ? Response.json({ token: "neu" }) : new Response("", { status: 401 });
  await assert.rejects(gateway.untisRead("rest/view/v1/messages/permissions"), (e) => failureOf(e) === "forbidden");
  answer = () => new Response("", { status: 503 });
  await assert.rejects(gateway.untisRead("rest/view/v1/messages/permissions"), (e) => failureOf(e) === "network");
});

test("WebUntis messages are sent as multipart once, replies as JSON", async () => {
  let answer: () => Response = () => new Response(null, { status: 204 });
  const { gateway, seen } = await signedIn(() => answer());
  const { body, multipartJsonField, multipartFileField } = fixture.untisSend;
  await gateway.untisSend("rest/view/v2/messages/users", body, [{ name: "a.pdf", bytes: [1, 2] }]);
  assert.ok(seen[0].url.endsWith(fixture.untisSend.path));
  const form = seen[0].init.body as FormData;
  assert.equal(new Headers(seen[0].init.headers).get("content-type"), null);
  assert.deepEqual(JSON.parse(await (form.get(multipartJsonField) as File).text()), body);
  assert.equal((form.get(multipartFileField) as File).name, "a.pdf");
  await gateway.untisSend("rest/view/v2/messages/11/reply", fixture.untisReply.body);
  assert.ok(seen[1].url.endsWith(fixture.untisReply.path));
  assert.deepEqual(JSON.parse(String(seen[1].init.body)), fixture.untisReply.body);
  await gateway.untisSend("rest/view/v1/messages/12/read-confirmation", {});
  assert.equal(seen[2].init.method, "POST");
  await assert.rejects(gateway.untisSend("rest/view/v1/messages", {}), kind("input"));
  for (const lost of [() => { throw new TypeError("offline"); }, () => new Response("", { status: 500 })]) {
    seen.length = 0;
    answer = lost;
    await assert.rejects(gateway.untisSend("rest/view/v2/messages/users", body, []), kind("uncertain"));
    assert.equal(seen.length, 1);
  }
  answer = () => new Response("", { status: 403 });
  await assert.rejects(gateway.untisSend("rest/view/v2/messages/users", body, []), kind("permission"));
});

test("cookies and tokens never reach a foreign host", async () => {
  let target: unknown = { downloadUrl: "https://speicher.example/datei?sig=1", additionalHeaders: [{ key: "x-amz-a", value: "1" }, { key: "Cookie", value: "y" }] };
  const { gateway, seen } = await signedIn((url) => (url.includes("attachmentstorageurl") ? Response.json(target) : new Response(new Uint8Array([5, 6]))));
  assert.deepEqual([...(await gateway.untisAttachment("ab-1"))], [5, 6]);
  assert.ok(seen[0].url.endsWith("/api/rest/view/v1/messages/ab-1/attachmentstorageurl"));
  const foreign = seen[1], headers = new Headers(foreign.init.headers);
  assert.equal(foreign.url, "https://speicher.example/datei?sig=1");
  assert.deepEqual([...headers.keys()].sort(), ["accept", "x-amz-a"]);
  assert.equal(foreign.init.credentials, "omit");
  assert.ok(!JSON.stringify([...headers]).includes("geheim"));
  target = { downloadUrl: "http://speicher.example/datei" };
  await assert.rejects(gateway.untisAttachment("ab-1"), kind("permission"));
  await assert.rejects(gateway.untisAttachment("../x"), kind("input"));
  seen.length = 0;
  for (const url of ["https://fremd.example/pluginfile.php/1/a.png", "http://www.eduvidual.at/pluginfile.php/1/a.png", "https://www.eduvidual.at/theme/a.png"])
    await assert.rejects(gateway.eduImage(url), kind("permission"));
  assert.equal(seen.length, 0);
  await gateway.eduImage("https://www.eduvidual.at/webservice/pluginfile.php/1/a.png");
  assert.equal(new URL(seen[0].url).hostname, "www.eduvidual.at");
});

test("images are limited to 5 MB, a bad token is not used", async () => {
  const { gateway } = await signedIn(() => new Response(new Uint8Array(5 * 1024 * 1024 + 1)));
  await assert.rejects(gateway.eduImage("https://www.eduvidual.at/webservice/pluginfile.php/1/a.png"), kind("response"));
  await assert.rejects(gateway.connectEduvidualToken("a&b"), kind("input"));
  assert.equal(newPassport().length, 32);
});

test("drafts live per profile, survive a restart and vanish only when deleted", () => {
  const values = new Map<string, string>();
  const storage = { getItem: (k: string) => values.get(k) ?? null, setItem: (k: string, v: string) => void values.set(k, v), removeItem: (k: string) => void values.delete(k) } as unknown as Storage;
  new LocalDrafts("a", storage).set("untis:new", { subject: "Frage" });
  assert.deepEqual(new LocalDrafts("a", storage).get("untis:new"), { subject: "Frage" });
  assert.equal(new LocalDrafts("b", storage).get("untis:new"), undefined);
  assert.equal(new LocalDrafts("a", storage).get("__proto__"), undefined);
  new LocalDrafts("a", storage).set("untis:new", null);
  assert.equal(values.size, 0);
  const full = { ...storage, getItem: () => null, setItem: () => { throw new Error("quota"); } } as unknown as Storage;
  assert.equal(new LocalDrafts("a", full).set("x", 1), false);
});
