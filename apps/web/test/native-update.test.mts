import { test } from "node:test";
import { strict as assert } from "node:assert";
import { newerNativeRelease } from "../../../libs/ui/src/update-check.ts";

const rel = (tag: string, extra = {}) => ({
  tag_name: tag,
  html_url: `https://github.com/NairolfDev/Schulpult/releases/tag/${tag}`,
  ...extra,
});

test("only native- releases are compared, the newest wins", () => {
  const list = [rel("v9.0.0"), rel("native-v0.3.0"), rel("native-v0.2.0"), rel("native-v0.9.0", { draft: true })];
  assert.equal(newerNativeRelease(list, "0.1.0")?.tag, "native-v0.3.0");
  assert.equal(newerNativeRelease(list, "0.3.0"), null);
});

test("without native- releases there is no notice", () => {
  assert.equal(newerNativeRelease([rel("v9.0.0"), rel("v4.3.0")], "0.1.0"), null);
  assert.equal(newerNativeRelease([], "0.1.0"), null);
  assert.equal(newerNativeRelease({ message: "x" }, "0.1.0"), null);
});
