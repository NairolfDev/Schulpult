import { test } from "node:test";
import assert from "node:assert/strict";
import { SettingsSyncClient } from "../../../libs/ui/src/settings-sync-client.ts";

const initial = { themeMode: "light", languageCode: "de" } as const;
const wire = (t: number, value: string) => ({
  mapValue: {
    fields: {
      t: { integerValue: String(t) },
      v: { stringValue: JSON.stringify(value) },
    },
  },
});
const ok = (body: object, status = 200) =>
  new Response(JSON.stringify(body), { status });

test("pulls Flutter values, writes only changed supported fields, and retries conflicts", async () => {
  const calls: { url: string; init: RequestInit }[] = [];
  let reads = 0;
  let commits = 0;
  const request: typeof fetch = async (input, init = {}) => {
    const url = String(input);
    calls.push({ url, init });
    assert.equal(init.redirect, "error");
    if (url.includes("signInWithPassword"))
      return ok({
        localId: "uid",
        idToken: "token",
        refreshToken: "refresh",
        expiresIn: "3600",
      });
    if (init.method === "POST") {
      commits++;
      if (commits === 1)
        return ok({ error: { status: "FAILED_PRECONDITION" } }, 409);
      return ok({});
    }
    reads++;
    return ok({
      updateTime: `version${reads}`,
      fields: {
        themeMode: wire(100, "dark"),
        languageCode: wire(0, "en"),
        appLock: wire(500, "secret"),
      },
    });
  };
  const client = new SettingsSyncClient(
    { projectId: "project", apiKey: "key" },
    request,
    () => 1000,
  );
  assert.deepEqual(
    await client.connect("person@example.invalid", "password", initial),
    { themeMode: "dark", languageCode: "en" },
  );
  assert.equal(commits, 0);
  assert.deepEqual(
    await client.sync({ themeMode: "light", languageCode: "en" }),
    { themeMode: "light", languageCode: "en" },
  );
  assert.equal(commits, 2);
  const writes = calls
    .filter((call) => call.url.includes(":commit"))
    .map((call) => JSON.parse(String(call.init.body)).writes[0]);
  assert.deepEqual(
    writes.map((write) => write.currentDocument),
    [{ updateTime: "version2" }, { updateTime: "version3" }],
  );
  assert.deepEqual(writes[1].updateMask.fieldPaths, ["`themeMode`"]);
  assert.deepEqual(writes[1].update.fields, { themeMode: wire(1000, "light") });
  assert.equal(
    writes[1].update.name,
    "projects/project/databases/(default)/documents/users/uid/schulpult/settings",
  );
  client.disconnect();
  await assert.rejects(client.sync(initial), /Not connected/);
});

test("creates absent document with zero timestamps and refreshes expired token", async () => {
  const calls: { url: string; init: RequestInit }[] = [];
  let now = 0;
  const request: typeof fetch = async (input, init = {}) => {
    const url = String(input);
    calls.push({ url, init });
    if (url.includes("signInWithPassword"))
      return ok({
        localId: "uid",
        idToken: "token",
        refreshToken: "refresh",
        expiresIn: "3600",
      });
    if (url.includes("securetoken"))
      return ok({
        id_token: "new-token",
        refresh_token: "new-refresh",
        expires_in: "3600",
      });
    if (url.includes(":commit")) return ok({});
    return ok({}, 404);
  };
  const client = new SettingsSyncClient(
    { projectId: "project", apiKey: "key" },
    request,
    () => now,
  );
  await client.connect("user", "password", initial);
  const write = JSON.parse(
    String(calls.find((call) => call.url.includes(":commit"))!.init.body),
  ).writes[0];
  assert.deepEqual(write.currentDocument, { exists: false });
  assert.deepEqual(write.update.fields, {
    themeMode: wire(0, "light"),
    languageCode: wire(0, "de"),
  });
  now = 3600000;
  await client.sync(initial);
  assert.match(
    String(calls.find((call) => call.url.includes("securetoken"))!.init.body),
    /refresh_token=refresh/,
  );
});

test("retains the time of a failed edit so a newer remote edit wins", async () => {
  let now = 100;
  let remoteTime = 100;
  let remoteValue = "dark";
  let failWrite = true;
  let commits = 0;
  const request: typeof fetch = async (input, init = {}) => {
    assert.equal(init.cache, "no-store");
    assert.equal(init.credentials, "omit");
    assert.equal(init.referrerPolicy, "no-referrer");
    assert.ok(init.signal);
    if (String(input).includes("signInWithPassword"))
      return ok({
        localId: "uid",
        idToken: "token",
        refreshToken: "refresh",
        expiresIn: "3600",
      });
    if (String(input).includes(":commit")) {
      commits++;
      if (failWrite) throw new Error("offline");
      return ok({});
    }
    return ok({
      updateTime: "version",
      fields: {
        themeMode: wire(remoteTime, remoteValue),
        languageCode: wire(100, "de"),
      },
    });
  };
  const client = new SettingsSyncClient(
    { projectId: "project", apiKey: "key" },
    request,
    () => now,
  );
  assert.equal(
    (await client.connect("user", "password", initial)).themeMode,
    "dark",
  );
  now = 200;
  await assert.rejects(client.sync(initial), /offline/);
  now = 400;
  remoteTime = 300;
  remoteValue = "system";
  failWrite = false;
  assert.equal((await client.sync(initial)).themeMode, "system");
  assert.equal(commits, 1);
});

test("preserves a remote value unknown to this version when the displayed fallback is unchanged", async () => {
  let commits = 0;
  const request: typeof fetch = async (input) => {
    if (String(input).includes("signInWithPassword"))
      return ok({
        localId: "uid",
        idToken: "token",
        refreshToken: "refresh",
        expiresIn: "3600",
      });
    if (String(input).includes(":commit")) {
      commits++;
      return ok({});
    }
    return ok({
      updateTime: "version",
      fields: {
        themeMode: wire(100, "future-theme"),
        languageCode: wire(100, "de"),
      },
    });
  };
  const client = new SettingsSyncClient(
    { projectId: "project", apiKey: "key" },
    request,
    () => 200,
  );
  const result = await client.connect("user", "password", initial);
  assert.deepEqual(result, initial);
  await client.sync(result);
  assert.equal(commits, 0);
});

test("disconnect aborts an in-flight sign-in", async () => {
  const request: typeof fetch = async (_input, init = {}) =>
    new Promise((_resolve, reject) => {
      init.signal!.addEventListener(
        "abort",
        () => reject(new Error("aborted")),
        { once: true },
      );
    });
  const client = new SettingsSyncClient(
    { projectId: "project", apiKey: "key" },
    request,
  );
  const connecting = client.connect("user", "password", initial);
  client.disconnect();
  await assert.rejects(connecting, /aborted/);
  await assert.rejects(client.sync(initial), /Not connected/);
});

test("appearance settings round-trip between clients without touching device-only fields", async () => {
  const fields: Record<string, unknown> = { appLock: wire(50, "device-only") };
  let version = 0;
  const request: typeof fetch = async (input, init = {}) => {
    const url = String(input);
    if (url.includes("signInWithPassword")) return ok({ localId: "uid", idToken: "token", refreshToken: "refresh", expiresIn: "3600" });
    if (url.includes(":commit")) {
      const write = JSON.parse(String(init.body)).writes[0];
      Object.assign(fields, write.update.fields);
      version++;
      return ok({});
    }
    return ok({ updateTime: `version${version}`, fields });
  };
  let now = 100;
  const a = new SettingsSyncClient({ projectId: "project", apiKey: "key" }, request, () => now);
  const b = new SettingsSyncClient({ projectId: "project", apiKey: "key" }, request, () => now);
  const defaults = { ...initial, accentColor: "blue", compactDensity: false, reduceMotion: false, amoledDark: false, dimPastLessons: true, defaultTimetableView: "week" } as const;
  await a.connect("a", "password", defaults);
  await b.connect("b", "password", defaults);
  now = 200;
  const edited = { ...defaults, accentColor: "teal", compactDensity: true, reduceMotion: true, amoledDark: true, dimPastLessons: false, defaultTimetableView: "day" } as const;
  await a.sync(edited);
  assert.deepEqual(await b.sync(defaults), edited);
  assert.deepEqual(fields.accentColor, wire(200, "teal"));
  assert.deepEqual(fields.compactDensity, { mapValue: { fields: { t: { integerValue: "200" }, v: { stringValue: "true" } } } });
  assert.deepEqual(fields.appLock, wire(50, "device-only"));
});

const raw = (t: number, v: string) => ({ mapValue: { fields: { t: { integerValue: String(t) }, v: { stringValue: v } } } });

test("absence limit and excuse deadline sync as Flutter numbers and are clamped", async () => {
  const fields: Record<string, unknown> = {
    absenceThresholdHours: raw(300, "9999"),
    excuseDeadlineDays: raw(300, "\"sieben\""),
  };
  let version = 0;
  const request: typeof fetch = async (input, init = {}) => {
    const url = String(input);
    if (url.includes("signInWithPassword")) return ok({ localId: "uid", idToken: "token", refreshToken: "refresh", expiresIn: "3600" });
    if (url.includes(":commit")) {
      Object.assign(fields, JSON.parse(String(init.body)).writes[0].update.fields);
      version++;
      return ok({});
    }
    return ok({ updateTime: `version${version}`, fields });
  };
  const client = new SettingsSyncClient({ projectId: "project", apiKey: "key" }, request, () => 400);
  const local = { ...initial, absenceThresholdHours: 20, excuseDeadlineDays: 5 };
  const merged = await client.connect("user", "password", local);
  // A newer, out-of-range remote number is clamped; an unusable remote value keeps the local one.
  assert.equal(merged.absenceThresholdHours, 500);
  assert.equal(merged.excuseDeadlineDays, 5);
  const edited = await client.sync({ ...merged, excuseDeadlineDays: 14 });
  assert.equal(edited.excuseDeadlineDays, 14);
  assert.deepEqual(fields.excuseDeadlineDays, raw(400, "14"));
});

test("setting ranges follow the Flutter model", async () => {
  const { clampSetting, ABSENCE_THRESHOLD, EXCUSE_DEADLINE } = await import("../../../libs/ui/src/settings-sync-client.ts");
  assert.equal(clampSetting(0, ABSENCE_THRESHOLD), 1);
  assert.equal(clampSetting(501, ABSENCE_THRESHOLD), 500);
  assert.equal(clampSetting(undefined, ABSENCE_THRESHOLD), 32);
  assert.equal(clampSetting(99, EXCUSE_DEADLINE), 60);
  assert.equal(clampSetting("x", EXCUSE_DEADLINE), 7);
  assert.equal(clampSetting(7.9, EXCUSE_DEADLINE), 7);
});
