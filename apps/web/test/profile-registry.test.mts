import { test } from "node:test";
import { strict as assert } from "node:assert";
import { PROFILES_KEY, ProfileRegistry } from "../../../libs/ui/src/profile-registry.ts";
import { EduDraftStore } from "../../../libs/ui/src/edu-drafts.ts";
import { EduvidualCache } from "../../../libs/ui/src/eduvidual-cache.ts";
import { PersonalWorkspace } from "../../../libs/ui/src/personal-workspace.ts";

function memory() {
  const data = new Map<string, string>();
  return {
    data,
    getItem: (key: string) => data.get(key) ?? null,
    setItem: (key: string, value: string) => void data.set(key, value),
    removeItem: (key: string) => void data.delete(key),
    key: (index: number) => [...data.keys()][index] ?? null,
    get length() {
      return data.size;
    },
  };
}

const a = "p_0123456789abcdef0123";
const b = "p_11111111111111111111";
const me = (id: string, username: string) => ({ id, server: "x.webuntis.com", school: "HTL", username });

test("profiles are listed newest first, updated in place and validated", () => {
  const storage = memory();
  const registry = new ProfileRegistry(storage);
  registry.remember(me(a, "anna"));
  registry.remember(me(b, "ben"));
  registry.remember({ ...me(a, "anna"), school: "HTL 2" });
  assert.deepEqual(registry.list().map((p) => [p.id, p.school]), [[a, "HTL 2"], [b, "HTL"]]);
  registry.remember(me("kaputt", "x"));
  registry.remember(me(b, ""));
  assert.equal(registry.list().length, 2);
  storage.setItem(PROFILES_KEY, "{kaputt");
  assert.deepEqual(registry.list(), []);
  assert.deepEqual(new ProfileRegistry(undefined).list(), []);
});

test("removing a profile deletes only its own data", () => {
  const storage = memory();
  const registry = new ProfileRegistry(storage);
  registry.remember(me(a, "anna"));
  registry.remember(me(b, "ben"));
  for (const id of [a, b]) {
    const workspace = new PersonalWorkspace(id, storage);
    workspace.saveNote("S:DBI", `Notiz ${id}`);
    new EduDraftStore(id, storage).set("acc", 1, 2, "Entwurf");
    new EduvidualCache(id, storage).save("acc", "courses", [{ id: 1, title: "K" }]);
  }
  storage.setItem(`schulpult.profile-sync.uid1.${a}`, "{}");
  storage.setItem("schulpult-native.settings.v1", "{}");
  const before = storage.data.size;
  assert.equal(registry.remove(a), 4);
  assert.equal(storage.data.size, before - 4 - 0);
  assert.deepEqual(registry.list().map((p) => p.id), [b]);
  assert.equal(new PersonalWorkspace(a, storage).note("S:DBI"), "");
  assert.equal(new PersonalWorkspace(b, storage).note("S:DBI"), `Notiz ${b}`);
  assert.ok(storage.getItem("schulpult-native.settings.v1"));
  assert.equal(registry.remove("../etc"), 0);
});
