import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  BrowserSchoolGateway,
  homeworks,
  timetable,
} from "../src/school-gateway.ts";

const fixtures = new URL("../../../spec/fixtures/", import.meta.url);
const untis = JSON.parse(
  readFileSync(new URL("webuntis.json", fixtures), "utf8"),
);
const edu = JSON.parse(
  readFileSync(new URL("eduvidual.json", fixtures), "utf8"),
);

test("parses the shared WebUntis lesson and homework reference", () => {
  const [lesson] = timetable(untis.timetable_response.result);
  assert.equal(lesson.date, 20261125);
  assert.equal(lesson.subjects[0].name, "DBI");
  const [homework] = homeworks(untis.homeworks_response);
  assert.equal(homework.title, "DBI");
  assert.equal(homework.date, 20261128);
});

test("sends WebUntis requests through the same-origin rewrite without copying optional failures", async () => {
  const mock: typeof fetch = async (endpoint, init) => {
    assert.equal(init?.credentials, "omit");
    assert.equal(init?.redirect, "error");
    assert.ok(String(endpoint).startsWith("/untis/fixture.webuntis.com/"));
    const request = init?.body && JSON.parse(String(init.body));
    if (request?.method === "authenticate") {
      assert.equal(request.params.user, "fixture");
      return Response.json({
        result: { personId: 7, personType: 5, sessionId: "synthetic-cookie" },
      });
    }
    assert.equal(
      new Headers(init?.headers).get("X-Untis-Cookie"),
      "JSESSIONID=synthetic-cookie",
    );
    if (String(endpoint).endsWith("/token/new"))
      return Response.json({ token: "synthetic-token" });
    assert.equal(
      new Headers(init?.headers).get("Authorization"),
      "Bearer synthetic-token",
    );
    if (request?.method === "getTimetable") {
      assert.deepEqual(request.params.options.element, { id: 7, type: 5 });
      return Response.json(untis.timetable_response);
    }
    if (String(endpoint).includes("/exams?"))
      return new Response(null, { status: 403 });
    if (String(endpoint).includes("/homeworks/lessons?"))
      return Response.json(untis.homeworks_response);
    return Response.json({ result: null });
  };
  const gateway = new BrowserSchoolGateway(mock);
  await gateway.connect({
    server: "fixture.webuntis.com",
    school: "fixture",
    username: "fixture",
    password: "synthetic",
  });
  const week = await gateway.week(20261123, 20261129);
  assert.deepEqual(week.unavailable, ["exams"]);
  assert.equal(week.lessons[0].id, 101);
  assert.equal(week.homeworks[0].id, 201);
  await gateway.disconnect();
  await assert.rejects(() => gateway.week(20261123, 20261129), {
    message: "auth",
  });
});

test("rejects a host outside the existing school proxy before sending login data", async () => {
  const gateway = new BrowserSchoolGateway(async () => {
    throw new Error("unexpected network request");
  });
  await assert.rejects(
    () =>
      gateway.connect({
        server: "fixture.webuntis.com.example.invalid",
        school: "fixture",
        username: "fixture",
        password: "synthetic",
      }),
    { message: "input" },
  );
});

test("uses the shared Eduvidual fixtures for direct token login and offset paging", async () => {
  const offsets: string[] = [];
  const mock: typeof fetch = async (endpoint, init) => {
    assert.ok(String(endpoint).startsWith("https://www.eduvidual.at/"));
    assert.ok(init?.body instanceof URLSearchParams);
    if (String(endpoint).endsWith("/login/token.php")) {
      assert.equal(init.body.get("service"), "moodle_mobile_app");
      return Response.json({ token: "synthetic" });
    }
    assert.equal(init.body.get("wstoken"), "synthetic");
    if (init.body.get("wsfunction") === "core_webservice_get_site_info")
      return Response.json(edu.site_info);
    const offset = init.body.get("offset");
    assert.ok(offset !== null);
    offsets.push(offset);
    return Response.json(offset === "0" ? edu.courses_page : edu.courses_end);
  };
  const gateway = new BrowserSchoolGateway(mock);
  const courses = await gateway.connectEduvidual("fixture", "synthetic");
  assert.deepEqual(offsets, ["0", "1"]);
  assert.equal(courses[0].id, 701);
  await gateway.disconnectEduvidual();
  await assert.rejects(() => gateway.courseContents(701), { kind: "auth" });
  await assert.rejects(() => gateway.eduNotifications(), { kind: "auth" });
});

test("loads read-only Eduvidual course sections without exposing URLs or tokens", async () => {
  const mock: typeof fetch = async (endpoint, init) => {
    assert.ok(init?.body instanceof URLSearchParams);
    if (String(endpoint).endsWith("/login/token.php"))
      return Response.json({ token: "synthetic" });
    const fn = init.body.get("wsfunction");
    if (fn === "core_webservice_get_site_info")
      return Response.json(edu.site_info);
    if (fn === "core_course_get_contents") {
      assert.equal(init.body.get("courseid"), "701");
      return Response.json([
        {
          id: 1,
          name: "Topic",
          summary: "Summary",
          modules: [
            {
              id: 2,
              name: "Page",
              modname: "page",
              description: "Text",
              url: "https://example.invalid/?token=secret",
            },
          ],
        },
      ]);
    }
    return Response.json(
      init.body.get("offset") === "0" ? edu.courses_page : edu.courses_end,
    );
  };
  const gateway = new BrowserSchoolGateway(mock);
  await gateway.connectEduvidual("fixture", "synthetic");
  assert.deepEqual(await gateway.courseContents(701), [
    {
      id: 1,
      title: "Topic",
      description: "Summary",
      modules: [{ id: 2, title: "Page", description: "Text", type: "page" }],
    },
  ]);
  await gateway.disconnect();
  await assert.rejects(gateway.courseContents(701));
});

test("reports an absence once with session student ID and handles empty success and permission", async () => {
  let status = 204,
    posts = 0;
  const mock: typeof fetch = async (endpoint, init) => {
    const url = String(endpoint);
    if (url.includes("jsonrpc"))
      return Response.json({
        result: { personId: 7, personType: 5, sessionId: "fixture" },
      });
    if (url.endsWith("/token/new")) return Response.json({ token: "fixture" });
    assert.ok(url.endsWith("/classreg/absences/students"));
    assert.equal(init?.method, "POST");
    posts++;
    assert.deepEqual(JSON.parse(String(init?.body)), {
      studentId: 7,
      startDate: 20261214,
      endDate: 20261215,
      startTime: 0,
      endTime: 2359,
      reason: "Krankheit",
      text: "note",
    });
    return new Response(null, { status });
  };
  const gateway = new BrowserSchoolGateway(mock);
  await gateway.connect({
    server: "fixture.webuntis.com",
    school: "fixture",
    username: "fixture",
    password: "fixture",
  });
  const report = {
    startDate: 20261214,
    endDate: 20261215,
    startTime: 0,
    endTime: 2359,
    reason: "Krankheit" as const,
    note: "note",
  };
  await gateway.reportAbsence(report);
  for (const code of [403, 405]) {
    status = code;
    await assert.rejects(() => gateway.reportAbsence(report), {
      message: "permission",
    });
  }
  assert.equal(posts, 3);
  await assert.rejects(
    () => gateway.reportAbsence({ ...report, startDate: 20260230 }),
    { message: "input" },
  );
  assert.equal(posts, 3);
  status = 503;
  await assert.rejects(() => gateway.reportAbsence(report), {
    message: "network",
  });
  assert.equal(posts, 4);
});

test("uses only read-only Moodle functions and the correct activity identifiers", async () => {
  const calls: string[] = [];
  const mock: typeof fetch = async (endpoint, init) => {
    assert.ok(init?.body instanceof URLSearchParams);
    if (String(endpoint).endsWith("/login/token.php"))
      return Response.json({ token: "synthetic" });
    const fn = init.body.get("wsfunction")!;
    if (fn === "core_webservice_get_site_info")
      return Response.json({ ...edu.site_info, userid: 42 });
    if (fn === "core_course_get_enrolled_courses_by_timeline_classification")
      return Response.json(edu.courses_end);
    calls.push(fn);
    if (fn === "mod_assign_get_assignments")
      assert.equal(init.body.get("courseids[0]"), "701");
    if (fn === "mod_forum_get_forum_discussions")
      assert.equal(init.body.get("forumid"), "12");
    if (fn === "gradereport_user_get_grade_items")
      assert.equal(init.body.get("userid"), "42");
    return Response.json({});
  };
  const gateway = new BrowserSchoolGateway(mock);
  await gateway.connectEduvidual("fixture", "synthetic");
  await gateway.eduDetail("assignments", 701);
  await gateway.eduDetail("discussions", 12);
  await gateway.eduDetail("grades", 701);
  assert.deepEqual(calls, [
    "mod_assign_get_assignments",
    "mod_forum_get_forum_discussions",
    "gradereport_user_get_grade_items",
  ]);
  await assert.rejects(gateway.eduDetail("posts", 0));
  await gateway.disconnect();
  await assert.rejects(gateway.eduDetail("assignments", 701));
});

test("assignment writes enforce Moodle permissions, escape text, and confirm final submission", async () => {
  const writeFixture = JSON.parse(
    readFileSync(new URL("eduvidual_write.json", fixtures), "utf8"),
  );
  const accepted: string = writeFixture.submission.statement;
  let currentStatement: string | undefined = accepted;
  let drafts = 1,
    editable = true,
    canSubmit = true,
    requires = 1,
    submitted = false,
    ambiguous = false;
  const writes: string[] = [];
  const mock: typeof fetch = async (endpoint, init) => {
    assert.ok(init?.body instanceof URLSearchParams);
    if (String(endpoint).endsWith("/login/token.php"))
      return Response.json({ token: "synthetic" });
    const fn = init.body.get("wsfunction");
    if (fn === "core_webservice_get_site_info")
      return Response.json(edu.site_info);
    if (fn === "core_course_get_enrolled_courses_by_timeline_classification")
      return Response.json(edu.courses_end);
    if (fn === "mod_assign_get_assignments")
      return Response.json({
        courses: [
          {
            id: 701,
            assignments: [
              {
                id: 8,
                submissiondrafts: drafts,
                requiresubmissionstatement: requires,
                submissionstatement: currentStatement,
                configs: [
                  {
                    subtype: "assignsubmission",
                    plugin: "onlinetext",
                    name: "enabled",
                    value: "1",
                  },
                ],
              },
            ],
          },
        ],
      });
    if (fn === "mod_assign_get_submission_status")
      return Response.json({
        lastattempt: {
          canedit: editable,
          cansubmit: canSubmit,
          submission: { status: submitted ? "submitted" : "draft" },
        },
      });
    writes.push(fn!);
    if (fn === "mod_assign_save_submission") {
      assert.equal(
        init.body.get("plugindata[onlinetext_editor][text]"),
        "&lt;b&gt;&amp;<br>two",
      );
    }
    if (ambiguous) throw new Error("offline");
    if (fn === "mod_assign_submit_for_grading") {
      assert.equal(init.body.get("acceptsubmissionstatement"), String(requires));
      assert.ok(!init.body.has("submissionstatement"));
      assert.ok(!String(init.body).includes(encodeURIComponent(accepted)));
      submitted = true;
    }
    return Response.json([]);
  };
  const gateway = new BrowserSchoolGateway(mock);
  await gateway.connectEduvidual("fixture", "synthetic");
  drafts = 0;
  await assert.rejects(gateway.eduSaveDraft(701, 8, "<b>&\ntwo"));
  drafts = 1;
  editable = false;
  await assert.rejects(gateway.eduSaveDraft(701, 8, "<b>&\ntwo"));
  editable = true;
  await gateway.eduSaveDraft(701, 8, "<b>&\ntwo");
  await assert.rejects(gateway.eduSubmit(701, 8, null), { kind: "permission" });
  currentStatement = undefined;
  await assert.rejects(gateway.eduSubmit(701, 8, accepted), { kind: "permission" });
  currentStatement = accepted.replace("<p>", "<p class='revised'>");
  await assert.rejects(gateway.eduSubmit(701, 8, accepted), { kind: "permission" });
  requires = 0;
  await assert.rejects(gateway.eduSubmit(701, 8, accepted), { kind: "permission" });
  assert.deepEqual(writes, ["mod_assign_save_submission"]);
  await gateway.eduSubmit(701, 8, null);
  assert.equal(submitted, true);
  submitted = false;
  requires = 1;
  currentStatement = accepted;
  await gateway.eduSubmit(701, 8, accepted);
  assert.equal(submitted, true);
  submitted = false;
  ambiguous = true;
  await assert.rejects(gateway.eduSubmit(701, 8, accepted), /uncertain/);
  assert.equal(
    writes.filter((x) => x === "mod_assign_submit_for_grading").length,
    3,
  );
});

test("first file uploads only to an empty editable Moodle draft and verifies it", async () => {
  let files: unknown[] | null = [], editable = true, uploadFailure = false, changeDuringUpload = false, saveFailure = false, mismatch = false;
  const calls: string[] = [];
  const mock: typeof fetch = async (endpoint, init) => {
    assert.ok(String(endpoint).startsWith("https://www.eduvidual.at/"));
    assert.equal(init?.credentials, "omit");
    assert.equal(init?.redirect, "error");
    if (String(endpoint).endsWith("/webservice/upload.php")) {
      calls.push("upload");
      assert.ok(init?.body instanceof FormData);
      assert.equal(init.body.get("token"), "synthetic");
      assert.equal(init.body.get("filearea"), "draft");
      assert.equal(init.body.get("itemid"), "0");
      const file = init.body.get("file") as File;
      assert.equal(file.name, "neu.pdf");
      assert.equal(await file.text(), "new");
      if (uploadFailure) throw new TypeError("CORS");
      if (changeDuringUpload) files = [{ filename: "alt.pdf", filesize: 3 }];
      return Response.json([{ component: "user", filearea: "draft", itemid: 777, filename: "neu.pdf" }]);
    }
    assert.ok(init?.body instanceof URLSearchParams);
    if (String(endpoint).endsWith("/login/token.php")) return Response.json({ token: "synthetic" });
    const fn = init.body.get("wsfunction");
    if (fn === "core_webservice_get_site_info") return Response.json(edu.site_info);
    if (fn === "core_course_get_enrolled_courses_by_timeline_classification") return Response.json(edu.courses_end);
    if (fn === "mod_assign_get_assignments") return Response.json({ courses: [{ id: 701, assignments: [{ id: 8, submissiondrafts: 1, requiresubmissionstatement: 0, configs: [{ subtype: "assignsubmission", plugin: "file", name: "enabled", value: "1" }] }] }] });
    if (fn === "mod_assign_get_submission_status") return Response.json({ lastattempt: { canedit: editable, submission: { plugins: [{ type: "file", fileareas: [{ area: "submission_files", files }] }] } } });
    if (fn === "mod_assign_save_submission") {
      calls.push("save");
      assert.equal(init.body.get("plugindata[files_filemanager]"), "777");
      if (saveFailure) throw new TypeError("lost response");
      files = [{ filename: "neu.pdf", filesize: mismatch ? 2 : 3, fileurl: "https://www.eduvidual.at/private?token=secret" }];
      return Response.json([]);
    }
    throw new Error("unexpected call");
  };
  const gateway = new BrowserSchoolGateway(mock);
  await gateway.connectEduvidual("fixture", "synthetic");
  files = [{ filename: "alt.pdf", filesize: 3 }];
  await assert.rejects(gateway.eduAddFirstFile(701, 8, "neu.pdf", [110, 101, 119]), { kind: "permission" });
  files = null;
  await assert.rejects(gateway.eduAddFirstFile(701, 8, "neu.pdf", [110, 101, 119]), { kind: "permission" });
  files = []; editable = false;
  await assert.rejects(gateway.eduAddFirstFile(701, 8, "neu.pdf", [110, 101, 119]), { kind: "permission" });
  editable = true; uploadFailure = true;
  await assert.rejects(gateway.eduAddFirstFile(701, 8, "neu.pdf", [110, 101, 119]), /uncertain/);
  uploadFailure = false; changeDuringUpload = true;
  await assert.rejects(gateway.eduAddFirstFile(701, 8, "neu.pdf", [110, 101, 119]), { kind: "permission" });
  assert.deepEqual(calls, ["upload", "upload"]);
  files = []; changeDuringUpload = false; saveFailure = true;
  await assert.rejects(gateway.eduAddFirstFile(701, 8, "neu.pdf", [110, 101, 119]), /uncertain/);
  assert.deepEqual(calls, ["upload", "upload", "upload", "save"]);
  files = []; saveFailure = false; mismatch = true;
  await assert.rejects(gateway.eduAddFirstFile(701, 8, "neu.pdf", [110, 101, 119]), /uncertain/);
  assert.deepEqual(calls, ["upload", "upload", "upload", "save", "upload", "save"]);
  files = []; mismatch = false;
  await gateway.eduAddFirstFile(701, 8, "neu.pdf", [110, 101, 119]);
  const status = await gateway.eduDetail("submission", 8);
  assert.ok(!JSON.stringify(status).includes("fileurl"));
  assert.ok(!JSON.stringify(status).includes("secret"));
  assert.deepEqual(calls, ["upload", "upload", "upload", "save", "upload", "save", "upload", "save"]);
});

test("Moodle forum actions check current permissions and require confirmed new IDs", async () => {
  const { discussion, reply } = JSON.parse(
    readFileSync(new URL("eduvidual_write.json", fixtures), "utf8"),
  );
  const { posts } = JSON.parse(
    readFileSync(new URL("eduvidual_details.json", fixtures), "utf8"),
  );
  const writes: string[] = [];
  let canCreate = false;
  let confirmed = true;
  const gateway = new BrowserSchoolGateway(async (endpoint, init) => {
    assert.ok(init?.body instanceof URLSearchParams);
    if (String(endpoint).endsWith("/login/token.php"))
      return Response.json({ token: "synthetic" });
    const fn = init.body.get("wsfunction");
    if (fn === "core_webservice_get_site_info")
      return Response.json(edu.site_info);
    if (fn === "core_course_get_enrolled_courses_by_timeline_classification")
      return Response.json(edu.courses_end);
    if (fn === "mod_forum_get_forums_by_courses") {
      assert.equal(init.body.get("courseids[0]"), "101");
      return Response.json([{ id: 8, cancreatediscussions: canCreate }]);
    }
    if (fn === "mod_forum_get_discussion_posts") {
      assert.equal(init.body.get("discussionid"), "91");
      return Response.json(posts.response);
    }
    const fixture = fn === discussion.function ? discussion : reply;
    assert.equal(fn, fixture.function);
    writes.push(fn!);
    for (const [key, value] of Object.entries(fixture.formSubset)) {
      assert.equal(init.body.get(key), value);
    }
    assert.equal(init.body.get("messageformat"), "1");
    return Response.json(confirmed ? fixture.response : { warnings: [] });
  });
  await gateway.connectEduvidual("fixture", "synthetic");
  const topic = {
    kind: "topic" as const,
    scopeId: 101,
    id: 8,
    subject: " Frage ",
    text: "Wie?",
  };
  await assert.rejects(gateway.eduPostForum(topic), /permission/);
  canCreate = true;
  await gateway.eduPostForum(topic);
  const post = {
    kind: "reply" as const,
    scopeId: 91,
    id: 900,
    subject: "Re: Test am Montag",
    text: "a < b",
  };
  await assert.rejects(
    gateway.eduPostForum({ ...post, id: 903 }),
    /permission/,
  );
  await gateway.eduPostForum(post);
  confirmed = false;
  await assert.rejects(gateway.eduPostForum(post), /uncertain/);
  assert.deepEqual(writes, [
    discussion.function,
    reply.function,
    reply.function,
  ]);
});

test("Moodle notification changes require confirmation for the selected notification", async () => {
  const { notifications } = JSON.parse(
    readFileSync(new URL("eduvidual_details.json", fixtures), "utf8"),
  );
  let responseId = 4;
  let writes = 0;
  const gateway = new BrowserSchoolGateway(async (endpoint, init) => {
    assert.ok(init?.body instanceof URLSearchParams);
    if (String(endpoint).endsWith("/login/token.php"))
      return Response.json({ token: "synthetic" });
    const fn = init.body.get("wsfunction");
    if (fn === "core_webservice_get_site_info")
      return Response.json({ ...edu.site_info, userid: 42 });
    if (fn === "core_course_get_enrolled_courses_by_timeline_classification")
      return Response.json(edu.courses_end);
    if (fn === "message_popup_get_popup_notifications") {
      assert.equal(init.body.get("useridto"), "42");
      assert.equal(init.body.get("limit"), "50");
      return Response.json(notifications.response);
    }
    assert.equal(fn, "core_message_mark_notification_read");
    assert.equal(init.body.get("notificationid"), "4");
    writes++;
    return Response.json({ notificationid: responseId, warnings: [] });
  });
  await gateway.connectEduvidual("fixture", "synthetic");
  assert.deepEqual(await gateway.eduNotifications(), notifications.response);
  await gateway.eduMarkRead(4);
  responseId = 5;
  await assert.rejects(gateway.eduMarkRead(4), /uncertain/);
  assert.equal(writes, 2);
});
