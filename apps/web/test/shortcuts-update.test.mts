import { test } from "node:test";
import { strict as assert } from "node:assert";
import { isNewerVersion, newerRelease } from "../../../libs/ui/src/update-check.ts";
import { menuCommand, shortcutFor } from "../../../libs/ui/src/shortcuts.ts";

test("versions compare like in Flutter", () => {
  assert.ok(isNewerVersion("v4.2.1", "4.2.0"));
  assert.ok(isNewerVersion("5", "4.9.9"));
  assert.ok(!isNewerVersion("v4.2.0", "4.2.0+7"));
  assert.ok(isNewerVersion("4.2.0", "4.2.0-beta.1"));
  assert.ok(!isNewerVersion("4.2.0-beta.1", "4.2.0"));
  assert.ok(!isNewerVersion("kaputt", "4.2.0"));
});

test("only a newer, published release of this repository gives a notice", () => {
  const url = "https://github.com/NairolfDev/Schulpult/releases/tag/v4.3.0";
  assert.deepEqual(newerRelease({ tag_name: "v4.3.0", html_url: url }, "4.2.0"), { tag: "v4.3.0", url });
  assert.equal(newerRelease({ tag_name: "v4.2.0", html_url: url }, "4.2.0"), null);
  assert.equal(newerRelease({ tag_name: "v4.3.0", html_url: url, prerelease: true }, "4.2.0"), null);
  assert.equal(newerRelease({ tag_name: "v4.3.0", html_url: "https://evil.example/x" }, "4.2.0"), null);
  assert.equal(newerRelease({ tag_name: "v4.3.0", html_url: url + " --evil" }, "4.2.0"), null);
  assert.equal(newerRelease(null, "4.2.0"), null);
});

test("plain keys map to commands and typing or modifiers do not", () => {
  const views = ["home", "timetable", "settings"];
  assert.deepEqual(shortcutFor({ key: "2" }, views), { kind: "go", view: "timetable" });
  assert.equal(shortcutFor({ key: "7" }, views), null);
  assert.deepEqual(shortcutFor({ key: "r" }, views), { kind: "refresh" });
  assert.deepEqual(shortcutFor({ key: "?" }, views), { kind: "shortcuts" });
  assert.deepEqual(shortcutFor({ key: "]" }, views), { kind: "week", offset: 1 });
  assert.equal(shortcutFor({ key: "r", typing: true }, views), null);
  assert.equal(shortcutFor({ key: "r", ctrlKey: true }, views), null);
  assert.equal(shortcutFor({ key: "x" }, views), null);
});

test("menu ids are validated", () => {
  assert.deepEqual(menuCommand("go:absences"), { kind: "go", view: "absences" });
  assert.deepEqual(menuCommand("week:-1"), { kind: "week", offset: -1 });
  assert.deepEqual(menuCommand("check-update"), { kind: "check-update" });
  assert.equal(menuCommand("week:5"), null);
  assert.equal(menuCommand("refresh:x"), null);
  assert.equal(menuCommand("rm -rf"), null);
});
