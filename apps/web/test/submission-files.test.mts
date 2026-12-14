import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  BrowserSchoolGateway,
  fileLimits,
  tokenFileUrl,
} from "../src/school-gateway.ts";

const fixtures = new URL("../../../spec/fixtures/", import.meta.url);
const edu = JSON.parse(readFileSync(new URL("eduvidual.json", fixtures), "utf8"));

test("file URLs keep the token on the Eduvidual host over HTTPS only", () => {
  assert.equal(
    tokenFileUrl("https://eduvidual.at/pluginfile.php/1/a.pdf?forcedownload=1&token=old#x", "t"),
    "https://eduvidual.at/webservice/pluginfile.php/1/a.pdf?forcedownload=1&token=t",
  );
  for (const bad of [
    "http://www.eduvidual.at/pluginfile.php/1/a",
    "https://evil.example/pluginfile.php/1/a",
    "https://www.eduvidual.at.evil.example/pluginfile.php/1/a",
    "https://user:pw@www.eduvidual.at/pluginfile.php/1/a",
    "https://www.eduvidual.at:8443/pluginfile.php/1/a",
    "https://www.eduvidual.at/other.php",
    "not a url",
  ])
    assert.throws(() => tokenFileUrl(bad, "t"), { kind: "permission" }, bad);
});

test("file limits come from the assignment and never exceed the client maximum", () => {
  const cfg = (name: string, value: string) => ({ subtype: "assignsubmission", plugin: "file", name, value });
  assert.deepEqual(fileLimits({}), { count: 20, bytes: 5 * 1024 * 1024 });
  assert.deepEqual(fileLimits({ configs: [cfg("maxfilesubmissions", "3"), cfg("maxsubmissionsizebytes", "1000")] }), { count: 3, bytes: 1000 });
  assert.deepEqual(fileLimits({ configs: [cfg("maxfilesubmissions", "99"), cfg("maxsubmissionsizebytes", "99999999")] }), { count: 20, bytes: 5 * 1024 * 1024 });
});

type Stored = { filename: string; body: string };

function setup(initial: Stored[], options: { maxFiles?: string } = {}) {
  let files = initial;
  let downloadType = "application/pdf";
  let failDownload = false;
  let lostSave = false;
  const log: string[] = [];
  const cfg = (name: string, value: string) => ({ subtype: "assignsubmission", plugin: "file", name, value });
  const mock: typeof fetch = async (endpoint, init) => {
    const url = String(endpoint);
    assert.ok(url.startsWith("https://www.eduvidual.at/"));
    if (url.includes("/webservice/pluginfile.php/")) {
      log.push(`download ${new URL(url).pathname.split("/").pop()}`);
      assert.equal(new URL(url).searchParams.get("token"), "synthetic");
      if (failDownload) throw new TypeError("offline");
      const name = decodeURIComponent(new URL(url).pathname.split("/").pop()!);
      return new Response(files.find((f) => f.filename === name)?.body ?? "", {
        headers: { "content-type": downloadType },
      });
    }
    if (url.endsWith("/webservice/upload.php")) {
      log.push("upload");
      const form = init!.body as FormData;
      const uploaded: { filename: string; body: string }[] = [];
      for (let i = 1; form.has(`file_${i}`); i++) {
        const file = form.get(`file_${i}`) as File;
        uploaded.push({ filename: file.name, body: await file.text() });
      }
      pending = uploaded;
      return Response.json(uploaded.map((f) => ({ component: "user", filearea: "draft", itemid: 55, filename: f.filename })));
    }
    if (url.endsWith("/login/token.php")) return Response.json({ token: "synthetic" });
    const body = init!.body as URLSearchParams;
    switch (body.get("wsfunction")) {
      case "core_webservice_get_site_info":
        return Response.json(edu.site_info);
      case "core_course_get_enrolled_courses_by_timeline_classification":
        return Response.json(edu.courses_end);
      case "mod_assign_get_assignments":
        return Response.json({
          courses: [{ id: 701, assignments: [{ id: 8, submissiondrafts: 1, requiresubmissionstatement: 0, configs: [cfg("enabled", "1"), ...(options.maxFiles ? [cfg("maxfilesubmissions", options.maxFiles)] : [])] }] }],
        });
      case "mod_assign_get_submission_status":
        return Response.json({
          lastattempt: {
            canedit: true,
            submission: {
              plugins: [{
                type: "file",
                fileareas: [{
                  area: "submission_files",
                  files: files.map((f) => ({
                    filename: f.filename,
                    filesize: f.body.length,
                    fileurl: `https://www.eduvidual.at/pluginfile.php/9/assignsubmission_file/submission_files/1/${encodeURIComponent(f.filename)}?forcedownload=1`,
                  })),
                }],
              }],
            },
          },
        });
      case "mod_assign_save_submission":
        log.push("save");
        assert.equal(body.get("plugindata[files_filemanager]"), "55");
        if (lostSave) throw new TypeError("lost");
        files = pending;
        return Response.json([]);
    }
    throw new Error(`unexpected ${body.get("wsfunction")}`);
  };
  let pending: Stored[] = [];
  const gateway = new BrowserSchoolGateway(mock);
  return {
    gateway,
    log,
    get files() { return files.map((f) => f.filename).sort(); },
    set downloadType(value: string) { downloadType = value; },
    set failDownload(value: boolean) { failDownload = value; },
    set lostSave(value: boolean) { lostSave = value; },
  };
}
const bytes = (text: string) => [...new TextEncoder().encode(text)];

test("file set keeps, replaces, adds and removes files in one confirmed save", async () => {
  const s = setup([{ filename: "a.pdf", body: "AAA" }, { filename: "b.pdf", body: "BBB" }]);
  await s.gateway.connectEduvidual("fixture", "synthetic");
  // keep a, drop b, add c
  await s.gateway.eduSetFiles(701, 8, ["a.pdf"], [{ name: "c.pdf", bytes: bytes("CC") }]);
  assert.deepEqual(s.files, ["a.pdf", "c.pdf"]);
  assert.deepEqual(s.log, ["download a.pdf", "upload", "save"]);
  // replace a with new content of the same name
  await s.gateway.eduSetFiles(701, 8, ["c.pdf"], [{ name: "a.pdf", bytes: bytes("NEW!") }]);
  assert.deepEqual(s.files, ["a.pdf", "c.pdf"]);
});

test("file set rejects bad input and permission problems before any write", async () => {
  const s = setup([{ filename: "a.pdf", body: "AAA" }], { maxFiles: "2" });
  await s.gateway.connectEduvidual("fixture", "synthetic");
  const add = (name: string, text = "x") => ({ name, bytes: bytes(text) });
  await assert.rejects(s.gateway.eduSetFiles(701, 8, [], []), { kind: "input" });
  await assert.rejects(s.gateway.eduSetFiles(701, 8, ["a.pdf"], [add("a.pdf")]), { kind: "input" });
  await assert.rejects(s.gateway.eduSetFiles(701, 8, [], [add("../x")]), { kind: "input" });
  await assert.rejects(s.gateway.eduSetFiles(701, 8, [], [{ name: "e", bytes: [] }]), { kind: "input" });
  await assert.rejects(s.gateway.eduSetFiles(701, 8, ["a.pdf"], [add("b"), add("c")]), { kind: "permission" });
  await assert.rejects(s.gateway.eduSetFiles(701, 8, ["fremd.pdf"], []), { kind: "permission" });
  assert.deepEqual(s.log, []);
});

test("a failed or non-file download of a kept file aborts before upload and save", async () => {
  const s = setup([{ filename: "a.pdf", body: "AAA" }]);
  await s.gateway.connectEduvidual("fixture", "synthetic");
  s.failDownload = true;
  await assert.rejects(s.gateway.eduSetFiles(701, 8, ["a.pdf"], [{ name: "n.pdf", bytes: bytes("n") }]));
  s.failDownload = false;
  s.downloadType = "text/html";
  await assert.rejects(s.gateway.eduSetFiles(701, 8, ["a.pdf"], [{ name: "n.pdf", bytes: bytes("n") }]), { kind: "response" });
  assert.deepEqual(s.log, ["download a.pdf", "download a.pdf"]);
  assert.deepEqual(s.files, ["a.pdf"]);
});

test("a lost save response is reported as uncertain", async () => {
  const s = setup([{ filename: "a.pdf", body: "AAA" }]);
  await s.gateway.connectEduvidual("fixture", "synthetic");
  s.lostSave = true;
  await assert.rejects(s.gateway.eduSetFiles(701, 8, ["a.pdf"], [{ name: "n.pdf", bytes: bytes("n") }]), /uncertain/);
});
