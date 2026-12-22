import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { allowed, callFailure, calls } from "../../../libs/ui/src/calls.ts";
import {
  choiceOptions, courseItems, deadlines, forumPage, gradeOverview, md5, newPassport, quizGate, ssoLaunchUrl, ssoToken, NATIVE_QUIZ_RULES, NATIVE_QUIZ_TYPES,
  conversations, conversationMessages,
} from "../../../libs/ui/src/edu-course.ts";
import {
  attachmentTarget, classRows, dateRows, officeHourClasses, officeHours, replyBody, sendBody, sentMessages, untisMessage, untisMessages, untisPermissions, untisRecipients, REPLY_PATH, SEND_PATH,
} from "../../../libs/ui/src/untis-extras.ts";

const fixture = JSON.parse(readFileSync(new URL("../../../spec/fixtures/superschul.json", import.meta.url), "utf8"));

test("untisMessages: newest first, with confirmation and reply flags", () => {
  const got = untisMessages(fixture.untisMessages.response);
  assert.deepEqual(
    got.map((m) => ({ id: m.id, subject: m.title, needsConfirmation: m.needsConfirmation, read: m.isRead, canReply: m.canReply })),
    fixture.untisMessages.expected,
  );
  assert.equal(got[1].sender, "Huber");
  assert.equal(got[1].hasFiles, true);
  assert.deepEqual(untisMessages({ data: { incomingMessages: null } }), []);
  assert.throws(() => untisMessages("<html>"), /response/);
});

test("a message shows its history and only downloads stored attachments", () => {
  const got = untisMessage({
    content: "Hallo", sender: { displayName: "Huber" }, isReplyAllowed: true, requestConfirmation: true,
    attachments: [{ name: "alt.pdf" }], storageAttachments: [{ id: "a-1", name: "plan.pdf" }, { id: "../x", name: "böse.pdf" }],
    replyHistory: [{ id: 3, sender: { displayName: "Anna" }, content: "Danke", sentDateTime: "2026-12-14T09:00:00" }],
  });
  assert.equal(got.text, "Hallo");
  assert.deepEqual(got.attachments, ["alt.pdf", "plan.pdf", "böse.pdf"]);
  assert.deepEqual(got.files, [{ name: "alt.pdf" }, { id: "a-1", name: "plan.pdf" }, { name: "böse.pdf" }]);
  assert.deepEqual(got.replies, [{ sender: "Anna", date: "2026-12-14T09:00:00", text: "Danke" }]);
  assert.equal(got.canReply, true);
});

test("untisPermissions, untisRecipients, untisSend and untisReply", () => {
  for (const { response, expected } of Object.values<any>(fixture.untisPermissions)) {
    const { canWrite, showSent, showDrafts } = untisPermissions(response);
    assert.deepEqual({ canWrite, showSent, showDrafts }, expected);
  }
  assert.equal(untisPermissions(fixture.untisPermissions.student.response).maxFileCount, 5);
  assert.deepEqual(untisRecipients(fixture.untisRecipients.response), fixture.untisRecipients.expected);
  const { body, path } = fixture.untisSend;
  assert.deepEqual(sendBody(body.subject, body.content, body.recipientUserIds), body);
  assert.equal(`/WebUntis/api/${SEND_PATH}`, path);
  assert.deepEqual(replyBody("Wandertag", "Danke!"), fixture.untisReply.body);
  assert.deepEqual(replyBody("Re: Wandertag", "Danke!"), fixture.untisReply.body);
  assert.equal(`/WebUntis/api/${REPLY_PATH(11)}`, fixture.untisReply.path);
  assert.deepEqual(sentMessages({ sentMessages: [{ id: 4, subject: "Frage", recipientPersons: [{ displayName: "Huber" }], sentDateTime: "2026-12-14T08:00:00" }] }).map((m) => [m.id, m.title, m.sender]), [[4, "Frage", "Huber"]]);
});

test("attachments go to https only and never carry session headers", () => {
  const got = attachmentTarget({ downloadUrl: "https://files.example/a?sig=1", additionalHeaders: [{ key: "x-amz-meta", value: "1" }, { key: "Cookie", value: "x" }, { key: "X-Untis-Cookie", value: "x" }] });
  assert.deepEqual(got, { url: "https://files.example/a?sig=1", headers: { "x-amz-meta": "1" } });
  assert.equal(attachmentTarget({ downloadUrl: "http://files.example/a" }), null);
  assert.equal(attachmentTarget({ downloadUrl: "https://u:p@files.example/a" }), null);
  assert.equal(attachmentTarget("<html>"), null);
});

test("officeHours skips unknown rows", () => {
  assert.deepEqual(officeHourClasses(fixture.officeHours.classes), [{ id: 7, name: "5A" }]);
  assert.deepEqual(officeHours(fixture.officeHours.hours), fixture.officeHours.expected);
  assert.throws(() => officeHours("<html>login</html>"), /response/);
});

test("services and exemptions show only recognised fields", () => {
  assert.deepEqual(dateRows({ data: { classServices: [{ id: 1, name: "Tafeldienst", startDate: 20261214, endDate: 20261218, text: "bitte", x: { y: 1 } }, { foo: 1 }] } }), [
    { title: "Tafeldienst", from: 20261214, to: 20261218, text: "bitte" },
  ]);
  assert.deepEqual(dateRows({ data: [{ student: { name: "Anna" }, reason: { name: "Sport" }, startDate: "2026-12-14" }] }), [{ title: "Anna", from: 20261214, text: "Sport" }]);
  assert.deepEqual(dateRows({ data: [{ foo: 1 }] }), []);
  assert.deepEqual(classRows({ data: { classRegEvents: [{ date: 20261214, subject: "D", text: "Heft vergessen" }] } }), [{ title: "D", from: 20261214, text: "Heft vergessen" }]);
});

test("courseContents decides what opens and what can be ticked", () => {
  const [section] = courseItems(fixture.courseContents.response);
  assert.equal(section.title, "Woche 1");
  assert.deepEqual(
    section.items.map(({ id, opens, tick, done, hint }) => ({ id, opens, tick, ...(done !== undefined && { done }), ...(hint && { hint }) })),
    fixture.courseContents.expected,
  );
  assert.deepEqual(courseItems([{ id: 2, name: "Leer", modules: [] }])[0].items, []);
  assert.equal(courseItems([{ id: 2, modules: [{ id: 1, modname: "kaltura" }] }])[0].items[0].opens, "web");
  assert.throws(() => courseItems({ exception: "x" }), /response/);
  const opened = (modname: string, extra = {}) => courseItems([{ id: 1, modules: [{ id: 9, modname, ...extra }] }])[0].items[0];
  assert.equal(opened("url", { contents: [{ type: "url", fileurl: "javascript:alert(1)" }] }).link, "https://www.eduvidual.at/mod/url/view.php?id=9");
  assert.equal(opened("url", { contents: [{ type: "url", fileurl: "https://orf.at/" }] }).link, "https://orf.at/");
  assert.equal(opened("hvp", { url: "https://böse.example/x" }).link, "https://www.eduvidual.at/mod/hvp/view.php?id=9");
  for (const type of ["../x", "lesson?a=b"]) assert.equal(opened(type).link, "https://www.eduvidual.at/course/view.php");
});

test("quizGate", () => {
  assert.deepEqual(NATIVE_QUIZ_TYPES, fixture.quizGate.nativeTypes);
  assert.deepEqual(NATIVE_QUIZ_RULES, fixture.quizGate.nativeRules);
  for (const c of fixture.quizGate.cases) assert.equal(quizGate(c.qtypes, c.rules, c.can, c.prevent), c.expected);
});

test("ssoLink is only accepted with the own passport", () => {
  const { site, passport, token, scheme } = fixture.ssoLink;
  const link = (pass: string, base = site) => `${scheme}://token=${Buffer.from(`${createHash("md5").update(base + pass).digest("hex")}:::${token}:::private`).toString("base64")}`;
  assert.equal(ssoToken(link(passport), passport), token);
  assert.equal(ssoToken(link(passport, "https://eduvidual.at"), passport), token);
  assert.equal(ssoToken(`  ${link(passport)}\n`, passport), token);
  assert.equal(ssoToken(link("fremd"), passport), null);
  assert.equal(ssoToken(link(""), ""), null);
  assert.equal(ssoToken("moodlemobile://token=%%%", passport), null);
  assert.equal(ssoToken("", passport), null);
  const url = new URL(ssoLaunchUrl(passport));
  assert.equal(url.origin + url.pathname, `${site}/admin/tool/mobile/launch.php`);
  assert.equal(url.searchParams.get("passport"), passport);
  assert.equal(url.searchParams.get("urlscheme"), scheme);
  assert.match(newPassport(), /^[0-9a-f]{32}$/);
  assert.notEqual(newPassport(), newPassport());
  for (const text of ["", "abc", "ä€", "x".repeat(55), "x".repeat(56), "x".repeat(64), "x".repeat(200)])
    assert.equal(md5(text), createHash("md5").update(text).digest("hex"), text);
});

test("choice", () => {
  assert.deepEqual(choiceOptions(fixture.choice.response).map((o) => [o.id, o.text, o.open]), fixture.choice.expected);
});

test("deadlines, grade overview, direct messages and forum pages", () => {
  assert.deepEqual(deadlines({ events: [{ id: 2, name: "B", timesort: 200, course: { id: 7, fullname: "D" }, action: { actionable: true } }, { id: 1, name: "A", timesort: 100 }] }).map((e) => [e.id, e.at]), [[1, 100_000], [2, 200_000]]);
  assert.deepEqual(gradeOverview({ grades: [{ courseid: 7, grade: "1,50", rawgrade: "1.5" }, { courseid: 8, grade: "-", rawgrade: null }] }), [{ courseId: 7, grade: "1,50" }]);
  const [talk] = conversations({ conversations: [{ id: 5, name: "", type: 1, unreadcount: 2, members: [{ id: 9, fullname: "Lehrerin" }], messages: [{ text: "<p>Hallo</p>", timecreated: 10 }] }] });
  assert.deepEqual([talk.id, talk.name, talk.unread, talk.last, talk.at], [5, "Lehrerin", 2, "Hallo", 10_000]);
  const messages = conversationMessages({ members: [{ id: 9, fullname: "Lehrerin" }], messages: [{ id: 2, useridfrom: 1, text: "b", timecreated: 20 }, { id: 1, useridfrom: 9, text: "a", timecreated: 10 }] }, 1);
  assert.deepEqual(messages.map((m) => [m.id, m.mine, m.sender]), [[1, false, "Lehrerin"], [2, true, ""]]);
  assert.equal(forumPage([{ id: 1 }, { id: 2 }], [{ id: 2 }, { id: 3 }]).length, 3);
});

test("only listed calls are allowed", () => {
  assert.ok(allowed(calls.untisRead, "rest/view/v1/messages/11"));
  for (const path of ["rest/view/v1/messages/11/../../x", "rest/view/v1/messages/", "rest/view/v1/messages/11?x=1", "token/new"]) assert.ok(!allowed(calls.untisRead, path), path);
  assert.ok(allowed(calls.untisWrite, "rest/view/v2/messages/users"));
  assert.ok(!allowed(calls.untisRead, "rest/view/v2/messages/users"));
  for (const fn of calls.eduRead) assert.ok(!calls.eduWrite.includes(fn), fn);
  assert.deepEqual(callFailure("edu_denied"), { kind: "permission", code: "", detail: "" });
  assert.equal(callFailure({ kind: "moodle", code: "noreview", detail: "Nein" }).detail, "Nein");
  assert.equal(callFailure(new Error("uncertain")).kind, "uncertain");
  assert.equal(callFailure(new TypeError("boom")).kind, "response");
});
