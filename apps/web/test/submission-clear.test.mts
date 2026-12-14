import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { BrowserSchoolGateway } from "../src/school-gateway.ts";

const fixtures = new URL("../../../spec/fixtures/", import.meta.url);
const edu = JSON.parse(readFileSync(new URL("eduvidual.json", fixtures), "utf8"));

function setup(initial: string[], options: { deleteFails?: boolean } = {}) {
  let files = initial;
  const log: string[] = [];
  const cfg = (name: string, value: string) => ({ subtype: "assignsubmission", plugin: "file", name, value });
  const mock: typeof fetch = async (endpoint, init) => {
    const url = String(endpoint);
    if (url.endsWith("/webservice/upload.php")) {
      log.push("upload");
      return Response.json([{ component: "user", filearea: "draft", itemid: 77, filename: "leer.txt" }]);
    }
    if (url.endsWith("/login/token.php")) return Response.json({ token: "synthetic" });
    const body = init!.body as URLSearchParams;
    switch (body.get("wsfunction")) {
      case "core_webservice_get_site_info":
        return Response.json(edu.site_info);
      case "core_course_get_enrolled_courses_by_timeline_classification":
        return Response.json(edu.courses_end);
      case "mod_assign_get_assignments":
        return Response.json({ courses: [{ id: 701, assignments: [{ id: 8, submissiondrafts: 1, requiresubmissionstatement: 0, configs: [cfg("enabled", "1")] }] }] });
      case "mod_assign_get_submission_status":
        return Response.json({
          lastattempt: {
            canedit: true,
            submission: { plugins: [{ type: "file", fileareas: [{ area: "submission_files", files: files.map((n) => ({ filename: n, filesize: 3, fileurl: "https://www.eduvidual.at/pluginfile.php/9/x" })) }] }] },
          },
        });
      case "core_files_delete_draft_files":
        log.push("delete");
        assert.equal(body.get("draftitemid"), "77");
        if (options.deleteFails) return Response.json({ exception: "moodle_exception", errorcode: "nofunction", message: "x" });
        return Response.json([]);
      case "mod_assign_save_submission":
        log.push("save");
        assert.equal(body.get("plugindata[files_filemanager]"), "77");
        files = [];
        return Response.json([]);
    }
    throw new Error(`unexpected ${body.get("wsfunction")}`);
  };
  return { gateway: new BrowserSchoolGateway(mock), log, get files() { return files; } };
}

test("the last file of a draft can be removed in one confirmed save", async () => {
  const s = setup(["a.pdf"]);
  await s.gateway.connectEduvidual("fixture", "synthetic");
  await s.gateway.eduClearFiles(701, 8);
  assert.deepEqual(s.log, ["upload", "delete", "save"]);
  assert.deepEqual(s.files, []);
  // nothing left to remove
  await assert.rejects(s.gateway.eduClearFiles(701, 8), { kind: "input" });
});

test("when the placeholder cannot be cleaned up nothing is saved", async () => {
  const s = setup(["a.pdf"], { deleteFails: true });
  await s.gateway.connectEduvidual("fixture", "synthetic");
  await assert.rejects(s.gateway.eduClearFiles(701, 8), /uncertain/);
  assert.deepEqual(s.log, ["upload", "delete"]);
  assert.deepEqual(s.files, ["a.pdf"]);
});
