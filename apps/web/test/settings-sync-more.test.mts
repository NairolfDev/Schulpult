import { test } from "node:test";
import assert from "node:assert/strict";
import {
  SettingsSyncClient,
  homeCardOrder,
  homeHiddenCards,
} from "../../../libs/ui/src/settings-sync-client.ts";

const wire = (t: number, value: unknown) => ({
  mapValue: {
    fields: { t: { integerValue: String(t) }, v: { stringValue: JSON.stringify(value) } },
  },
});
const ok = (body: object, status = 200) => new Response(JSON.stringify(body), { status });

test("home cards keep known ids and append missing ones like Flutter", () => {
  assert.deepEqual(homeCardOrder(["exams", "x", "exams", "now"]), [
    "exams", "now", "day", "news", "absences", "changes", "homework", "eduvidual", "holidays", "messages",
  ]);
  assert.equal(homeCardOrder(undefined).length, 10);
  assert.deepEqual(homeHiddenCards(["news", "bogus", 3]), ["news"]);
});

test("further Flutter settings are read, validated, and written when changed", async () => {
  const commits: any[] = [];
  const request: typeof fetch = async (input, init = {}) => {
    const url = String(input);
    if (url.includes("signInWithPassword"))
      return ok({ localId: "uid", idToken: "t", refreshToken: "r", expiresIn: "3600" });
    if (init.method === "POST") {
      commits.push(JSON.parse(String(init.body)).writes[0]);
      return ok({});
    }
    return ok({
      updateTime: "v1",
      fields: {
        startTab: wire(100, "/grades"),
        timeAxisMode: wire(100, "bogus"),
        remindExamDays: wire(100, 99),
        showLegend: wire(100, false),
        homeCardOrder: wire(100, ["messages", "now"]),
        homeHiddenCards: wire(100, ["news", "zzz"]),
        corsProxyUrl: wire(100, "https://example.invalid"),
      },
    });
  };
  const client = new SettingsSyncClient({ projectId: "p", apiKey: "k" }, request, () => 1000);
  const base = { themeMode: "light", languageCode: "de", timeAxisMode: "time" } as const;
  const first = await client.connect("a@example.invalid", "pw", base);
  assert.equal(first.startTab, "/grades");
  assert.equal(first.timeAxisMode, "time");
  assert.equal(first.remindExamDays, 7);
  assert.equal(first.showLegend, false);
  assert.deepEqual(first.homeHiddenCards, ["news"]);
  assert.equal(first.homeCardOrder![0], "messages");
  assert.equal((first as Record<string, unknown>)["corsProxyUrl"], undefined);
  // Unchanged arrays given as fresh copies do not cause a write.
  await client.sync({ ...first, homeCardOrder: [...first.homeCardOrder!] });
  const written = () => commits.flatMap((c) => Object.keys(c.update.fields));
  assert.ok(!written().some((k) => k.startsWith("home")));
  await client.sync({ ...first, homeHiddenCards: ["news", "exams"] });
  const last = commits.at(-1).update.fields;
  assert.ok(Object.keys(last).includes("homeHiddenCards"));
  assert.ok(!Object.keys(last).includes("startTab"));
  assert.equal(last.homeHiddenCards.mapValue.fields.v.stringValue, '["news","exams"]');
});
