import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { contrast, isPurple, LOOK_KEYS, LOOKS, lookColors, lookOf, lookVars, pastFill, roleVar, subjectHue, subjectPair, type LookMode } from "../../../libs/ui/src/looks.ts";
import { SettingsSyncClient } from "../../../libs/ui/src/settings-sync-client.ts";

const fixture = JSON.parse(readFileSync(new URL("../../../spec/fixtures/looks.json", import.meta.url), "utf8"));
const MODES: LookMode[] = ["light", "dark", "amoled"];

test("jeder Wert der drei Looks steht genau so in looks.json", () => {
  assert.deepEqual(LOOK_KEYS, fixture.order);
  assert.equal(lookOf(undefined), fixture.default);
  assert.deepEqual(JSON.parse(JSON.stringify(LOOKS)), fixture.looks);
  for (const look of LOOK_KEYS)
    for (const mode of MODES) {
      const { light, dark, amoled, radius, font } = fixture.looks[look];
      const colors = mode === "light" ? light : mode === "dark" ? dark : { ...dark, ...amoled };
      const vars = lookVars(look, mode);
      for (const [role, value] of Object.entries(colors)) assert.equal(vars[roleVar(role)], value, `${look}/${mode}/${role}`);
      assert.deepEqual([vars["--r-card"], vars["--r-control"], vars["--r-tile"]], [radius.card, radius.control, radius.tile].map((r) => `${r}px`));
      assert.ok(vars["--font-title"].includes(font.title) && vars["--font-body"].startsWith(`"${font.body}"`));
      assert.equal(vars["--w-title"], String(font.titleWeight));
    }
});

test("Rollen, die der Code schon kennt, behalten ihren Namen", () => {
  assert.deepEqual(["canvas", "surface", "text1", "onAccent", "navActive", "rulerPast", "exam"].map(roleVar), ["--bg", "--panel", "--ink", "--on-accent", "--nav-active", "--ruler-past", "--k-exam"]);
});

test("unbekannter Look ist der Linienplan", () => {
  for (const value of ["purple", "", null, undefined, 3, {}]) assert.equal(lookOf(value), "linie");
  for (const look of LOOK_KEYS) assert.equal(lookOf(look), look);
});

test("Fachfarbe: Palette nach Kürzel, eigene Farbe zuerst, nie lila, immer lesbar", () => {
  for (const look of LOOK_KEYS)
    for (const dark of [false, true]) {
      const palette = fixture.looks[look].subjects[dark ? "dark" : "light"];
      for (const subject of ["AM", " am ", "D", "E", "GGP", "BSPK", ""]) assert.deepEqual(subjectPair(look, dark, subject), palette[subjectHue(subject)]);
      for (const purple of ["7C3AED", "#7C3AED", "#4F46E5", "#a855f7", "#FF00FF", "#0000ff"]) assert.deepEqual(subjectPair(look, dark, "AM", purple), palette[subjectHue("AM")]);
      for (const broken of ["", "rot", "#fff", null, undefined]) assert.deepEqual(subjectPair(look, dark, "AM", broken), palette[subjectHue("AM")]);
      assert.deepEqual(subjectPair(look, dark, "AM", "#FFFFFF"), ["#FFFFFF", "#000000"]);
      assert.deepEqual(subjectPair(look, dark, "AM", "000000"), ["#000000", "#FFFFFF"]);
      for (const custom of ["#777777", "#757575", "#E5484D", "#00FF00", "#1F5CF0", "#808000"]) assert.ok(contrast(...subjectPair(look, dark, "AM", custom)) >= 4.5, custom);
    }
  assert.equal(subjectHue("AM"), subjectHue(" am "));
});

test("Lila wie in tool/check_looks.py", () => {
  assert.deepEqual(["#7C3AED", "#4F46E5", "#DB2777", "#2563EB", "#808080"].map(isPurple), [true, true, false, false, false]);
});

const mix = (a: string, b: string, share: number) =>
  "#" + [1, 3, 5].map((i) => Math.round(parseInt(a.slice(i, i + 2), 16) * share + parseInt(b.slice(i, i + 2), 16) * (1 - share)).toString(16).padStart(2, "0")).join("");

test("Text auf den Flächen der Bausteine ist lesbar", () => {
  for (const look of LOOK_KEYS)
    for (const mode of MODES) {
      const c = lookColors(look, mode);
      const readable = (on: string, fill: string, what: string) => assert.ok(contrast(on, fill) >= 4.5, `${look}/${mode}: ${what} nur ${contrast(on, fill).toFixed(2)}`);
      // Ausgewähltes und Hinweise: 12 % Akzent auf der Karte (--accent-soft) mit Haupttext.
      readable(c["text1"], mix(c["accent"], c["surface"], 0.12), "Text auf Auswahl");
      // Statuszeichen stehen in Statusfarbe mit dem Grund als Schrift.
      for (const role of ["cancelled", "substitution", "roomChange", "exam", "homework", "accent", "success"]) readable(c["canvas"], c[role], role);
      if (look === "heft") readable("#ffffff", c["past"], "vergangene Kachel");
      if (look === "block") readable(c["text2"], c["past"], "vergangenes Band");
      // Der vergangene Anteil der laufenden Stunde ist in „Farbblöcke“ dunkler, aber lesbar.
      if (look === "block")
        for (const [fill, on] of [...LOOKS.block.subjects[mode === "light" ? "light" : "dark"], [c["now"], c["onNow"]] as const])
          {
          readable(on, pastFill([fill, on]), `vergangener Anteil ${fill}`);
          assert.notEqual(pastFill([fill, on]).toUpperCase(), fill);
        }
    }
});

// --- Abgleich

const wire = (t: number, value: unknown) => ({ mapValue: { fields: { t: { integerValue: String(t) }, v: { stringValue: JSON.stringify(value) } } } });
const answer = (body: object) => new Response(JSON.stringify(body));
/** Konto mit den angegebenen Feldern; sammelt, was geschrieben wird. */
function account(fields: Record<string, unknown>) {
  const written: Record<string, unknown> = {};
  const request: typeof fetch = async (input, init = {}) => {
    if (String(input).includes("signInWithPassword")) return answer({ localId: "u", idToken: "t", refreshToken: "r", expiresIn: "3600" });
    if (init.method !== "POST") return answer({ updateTime: "v1", fields });
    Object.assign(written, JSON.parse(String(init.body)).writes[0].update.fields);
    return answer({});
  };
  return { written, client: new SettingsSyncClient({ projectId: "p", apiKey: "k" }, request, () => 1000) };
}
const base = { themeMode: "light", languageCode: "de" } as const;

test("der Look wird abgeglichen; Unbekanntes lässt den eigenen stehen", async () => {
  assert.equal((await account({ look: wire(100, "heft") }).client.connect("a", "b", base)).look, "heft");
  assert.equal((await account({ look: wire(100, "purple") }).client.connect("a", "b", { ...base, look: "block" })).look, "block");

  const { written, client } = account({});
  const first = await client.connect("a", "b", base);
  assert.equal(first.look, undefined);
  assert.ok(!("look" in written), "ohne Auswahl wird nichts hochgeladen");
  assert.equal((await client.sync({ ...first, look: "block" })).look, "block");
  assert.deepEqual(written["look"], wire(1000, "block"));
});

test("die alte Akzentfarbe wird nur durchgereicht", async () => {
  const { client } = account({ accentColor: wire(100, "teal") });
  assert.equal((await client.connect("a", "b", { ...base, accentColor: "blue" })).accentColor, "teal");
});

test("Statuswörter bleiben auf ihrer blassen Fläche lesbar", () => {
  for (const look of LOOK_KEYS)
    for (const mode of MODES) {
      const vars = lookVars(look, mode);
      for (const role of ["--success", "--k-cancelled", "--k-substitution", "--k-roomChange"])
        assert.ok(contrast(vars[role], mix(vars[role], vars["--bg"], 0.06)) >= 4.5, `${look} ${mode} ${role}`);
      assert.ok(contrast(vars["--on-accent"], mix(vars["--on-accent"], vars["--accent"], 0.08)) >= 4.5, `${look} ${mode} Zähler`);
    }
});
