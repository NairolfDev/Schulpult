import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { test } from "node:test";
import {
  PersonalWorkspace,
  assessmentStatistics,
  gradeValue,
  requiredGrade,
  subjectGrades,
} from "../../../libs/ui/src/personal-workspace.ts";
import {
  ProfileSyncState,
  schoolProfileId,
} from "../../../libs/ui/src/profile-sync.ts";
import { SettingsSyncClient } from "../../../libs/ui/src/settings-sync-client.ts";

const profile = "p_0123456789abcdef0123";
const otherProfile = "p_11111111111111111111";
const initialSettings = { themeMode: "light", languageCode: "de" } as const;
const note = "n:S:DBI";

function memory() {
  const data = new Map<string, string>();
  return {
    getItem: (key: string) => data.get(key) ?? null,
    setItem: (key: string, value: string) => {
      data.set(key, value);
    },
  };
}

test("derives exactly the Flutter school profile identifier", async () => {
  const hash = createHash("sha1")
    .update("fixture.webuntis.com|testschule|fixture")
    .digest("hex")
    .slice(0, 20);
  assert.equal(
    await schoolProfileId(
      " HTTPS://Fixture.WebUntis.com/WebUntis ",
      " Testschule ",
      " Fixture ",
    ),
    `p_${hash}`,
  );
});

test("isolates local planner state and preserves edits while sync is in flight", () => {
  const storage = memory();
  let book = new PersonalWorkspace(profile, storage);
  book.saveTodo({
    id: "lesson",
    title: "Aufgabe",
    createdAt: "2026-12-13T10:00:00Z",
    done: true,
    checklist: [{ text: "Schritt", done: true }],
  });
  book.saveNote("S:DBI", "Vorher");
  book.setHomeworkDone(201, true);
  const sent = book.snapshot();
  const times = book.editTimestamps();
  const removed = book.clearDone();
  assert.equal(book.todos().length, 0);
  book.restoreTodos(removed);
  book.saveNote("S:DBI", "Während des Abgleichs");
  book.applySynced(new Map([[note, '"Andere Änderung"']]), sent, times);
  assert.equal(book.note("S:DBI"), "Während des Abgleichs");
  assert.equal(book.homeworkDone(201), false);
  book = new PersonalWorkspace(profile, storage);
  assert.equal(book.note("S:DBI"), "Während des Abgleichs");
  assert.deepEqual(
    new PersonalWorkspace(otherProfile, storage).snapshot(),
    new Map(),
  );
});

test("converts grades and uses the Flutter category weights and target cutoff", () => {
  const book = new PersonalWorkspace(profile, memory());
  const entry = {
    id: "1",
    subject: "DBI",
    subjectLongName: "Datenbanken",
    title: "Test",
    category: "test",
    date: "2026-12-13T10:00:00",
    status: "done",
    source: "manual",
    note: "",
  } as const;
  book.saveGrade({ ...entry, actualPercent: 75, estimateGrade: 3 });
  assert.equal(gradeValue(book, book.grades()[0]), 2);
  book.saveGrade({
    ...entry,
    id: "2",
    category: "schoolwork",
    actualGrade: 4,
    estimatePercent: 64,
  });
  assert.equal(subjectGrades(book, "DBI").average, (2 * 20 + 4 * 50) / 70);
  assert.equal(requiredGrade(book, "DBI", 1, "test").state, "unreachable");
  assert.equal(requiredGrade(book, "DBI", 5, "test").state, "safe");
  assert.deepEqual(assessmentStatistics(book), {
    count: 2,
    deviation: 1,
    hitRate: 0,
  });
  assert.throws(() => book.saveGradeKey([80, 90, 60, 50]));
  book.saveGradeKey([80, 70, 60, 50], "DBI");
  assert.equal(gradeValue(book, { ...entry, actualPercent: 81 }), 1);
});

test("keeps an offline deletion timestamp across a restart and ignores unknown keys", () => {
  const storage = memory();
  const state = new ProfileSyncState(storage, "state");
  const initial = new Map([[note, '"Alt"']]);
  assert.equal(state.prepare(initial, 10).get(note)?.t, 0);
  state.finish(new Map([[note, { t: 10, v: '"Alt"' }]]));
  const offline = new ProfileSyncState(storage, "state");
  const after = offline.prepare(
    new Map([["future", '"private"']]),
    400,
    new Map([[note, 180]]),
  );
  assert.deepEqual(after.get(note), { t: 180, v: null });
  assert.equal(after.has("future"), false);
  assert.equal(
    new ProfileSyncState(storage, "state").prepare(new Map(), 500).get(note)?.t,
    180,
  );
});

test("uses the profile document path, escaped mask and tombstone over the shared Firebase session", async () => {
  const courseNote = "n:S:D`BI";
  const commits: any[] = [];
  let current = { t: { integerValue: "20" }, v: { stringValue: '"Remote"' } };
  const client = new SettingsSyncClient(
    { projectId: "fixture-project", apiKey: "synthetic" },
    async (url, init) => {
      if (String(url).includes("signInWithPassword"))
        return Response.json({
          localId: "fixture",
          idToken: "fixture",
          refreshToken: "fixture",
          expiresIn: "3600",
        });
      if (String(url).endsWith(":commit")) {
        const request = JSON.parse(String(init?.body));
        const write = request.writes[0];
        if (write.update.name.endsWith(profile)) {
          commits.push(write);
          current = write.update.fields[courseNote].mapValue.fields;
        }
        return Response.json({});
      }
      if (String(url).endsWith("/settings"))
        return new Response(null, { status: 404 });
      assert.ok(String(url).endsWith(`/users/fixture/schulpult/${profile}`));
      return Response.json({
        updateTime: "2026-12-13T10:00:00Z",
        fields: {
          [courseNote]: { mapValue: { fields: current } },
          future: { mapValue: { fields: current } },
        },
      });
    },
    () => 10_000,
  );
  await client.connect("fixture@example.invalid", "synthetic", initialSettings);
  const synced = await client.syncProfile(
    profile,
    new Map([[courseNote, '"Lokal"']]),
  );
  assert.equal(synced.get(courseNote), '"Remote"');
  assert.equal(synced.has("future"), false);
  await client.syncProfile(profile, new Map(), new Map([[courseNote, 50]]));
  assert.deepEqual(commits[0].updateMask.fieldPaths, ["`n:S:D\\`BI`"]);
  assert.deepEqual(commits[0].currentDocument, {
    updateTime: "2026-12-13T10:00:00Z",
  });
  assert.deepEqual(current, {
    t: { integerValue: "50" },
    v: { nullValue: null },
  });
});

test("Selbsteinschätzung, Kategorie-Schnitte und Rundung wie Flutter", async () => {
  const { selfAssessment, categoryAverages, roundedGrade } = await import(
    "../../../libs/ui/src/personal-workspace.ts"
  );
  assert.equal(roundedGrade(null), null);
  assert.equal(roundedGrade(2.5), 3);
  assert.equal(roundedGrade(2.49), 2);
  assert.equal(roundedGrade(5.4), 5);
  const book = new PersonalWorkspace(profile, memory());
  const base = { subjectLongName: "", note: "", source: "manual", date: "2026-01-02T10:00:00" } as const;
  book.saveGrade({ ...base, id: "a", subject: "M", title: "A", category: "test", estimateGrade: 1, actualGrade: 2, status: "done" });
  book.saveGrade({ ...base, id: "b", subject: "M", title: "B", category: "oral", estimatePercent: 90, actualGrade: 1, status: "done" });
  book.saveGrade({ ...base, id: "c", subject: "E", title: "C", category: "test", estimateGrade: 4, actualGrade: 1, status: "done" });
  book.saveGrade({ ...base, id: "d", subject: "E", title: "D", category: "test", estimateGrade: 1, actualGrade: 5, status: "skipped" });
  const stats = selfAssessment(book);
  assert.equal(stats.count, 3);
  assert.equal(stats.meanError, (-1 + 0 + 3) / 3);
  assert.equal(stats.hitRate, 1 / 3);
  assert.equal(stats.accuracyScore, 100 * (1 - (4 / 3) / 4));
  assert.equal(stats.bias, "pessimistic");
  assert.deepEqual(stats.buckets, [0, 0, 1, 1, 0, 0, 1]);
  assert.deepEqual(
    stats.perSubject.map((row) => [row.subject, row.meanAbsoluteError]),
    [["M", 0.5], ["E", 3]],
  );
  assert.deepEqual(
    categoryAverages(book).map((row) => [row.category, row.average, row.count]),
    [["oral", 1, 1], ["test", 1.5, 2]],
  );
  assert.equal(selfAssessment(new PersonalWorkspace(profile, memory())).bias, "spotOn");
});

test("Aufgaben sortiert wie PlannerLogic.sortTodos", async () => {
  const { compareTodos } = await import("../../../libs/ui/src/personal-workspace.ts");
  const t = (id: string, o: object = {}) => ({ id, title: id, createdAt: "2026-01-01", done: false, ...o });
  const list = [
    t("done-old", { done: true, doneAt: "2026-02-01" }),
    t("nodate-new", { createdAt: "2026-03-01" }),
    t("late", { due: "2026-05-01" }),
    t("done-new", { done: true, doneAt: "2026-03-01" }),
    t("early", { due: "2026-04-01" }),
    t("nodate-old"),
  ];
  assert.deepEqual(list.sort(compareTodos).map((x) => x.id), [
    "early", "late", "nodate-old", "nodate-new", "done-new", "done-old",
  ]);
});
