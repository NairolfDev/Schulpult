import assert from "node:assert/strict";
import { test } from "node:test";
import { QuizRun, quizIntro, type QuizField } from "../../../libs/ui/src/quiz-flow.ts";

type Params = Record<string, string | number>;
const fail = (kind: string, code = "", detail = "") => ({ kind, code, detail });

/** Kleiner Moodle-Nachbau: zwei Seiten mit je einer Frage, Zählung wie `sequencecheck`. */
class Fake {
  time = 1_000_000;
  offline = false;
  /** Der nächste Schreibaufruf kommt an, aber die Antwort geht verloren. */
  loseAnswer = false;
  state = "";
  endtime = 0;
  answers = ["", ""];
  sequence = [1, 1];
  review = true;
  calls: { fn: string; params: Params }[] = [];
  store = new Map<string, unknown>();
  timers: { at: number; run: () => void }[] = [];
  running = 0;
  mostWrites = 0;

  writes = () => this.calls.filter((c) => /start|save|process/.test(c.fn)).map((c) => c.fn.replace("mod_quiz_", ""));
  private question = (page: number) => ({ slot: page + 1, type: "essay", page, html: `<div>${this.answers[page]}</div>`, sequencecheck: this.sequence[page], number: String(page + 1), state: this.answers[page] ? "complete" : "todo", status: this.answers[page] ? "Gespeichert" : "Offen" });

  private async answer(fn: string, params: Params, write: boolean): Promise<unknown> {
    if (write) this.mostWrites = Math.max(this.mostWrites, ++this.running);
    try {
      await new Promise((done) => setImmediate(done));
      if (this.offline) throw fail(write ? "uncertain" : "network");
      this.calls.push({ fn, params });
      const result = this.handle(fn, params);
      if (write && this.loseAnswer) {
        this.loseAnswer = false;
        throw fail("uncertain");
      }
      return result;
    } finally {
      if (write) this.running--;
    }
  }
  port = {
    read: (fn: string, params: Params) => this.answer(fn, params, false),
    write: (fn: string, params: Params) => this.answer(fn, params, true),
    now: () => this.time,
    later: (run: () => void, ms: number) => {
      const timer = { at: this.time + ms, run };
      this.timers.push(timer);
      return () => void (this.timers = this.timers.filter((t) => t !== timer));
    },
    load: (key: string) => this.store.get(key),
    keep: (key: string, value: unknown) => void (value === null ? this.store.delete(key) : this.store.set(key, structuredClone(value))),
    changed: () => undefined,
  };
  async pass(ms: number) {
    this.time += ms;
    const due = this.timers.filter((t) => t.at <= this.time);
    this.timers = this.timers.filter((t) => t.at > this.time);
    for (const t of due) t.run();
  }

  private take(params: Params, count: boolean) {
    for (const page of [0, 1])
      for (let i = 0; params[`data[${i}][name]`] !== undefined; i++) {
        const name = params[`data[${i}][name]`], value = String(params[`data[${i}][value]`]);
        if (name === `q9:${page + 1}_:sequencecheck` && count && Number(value) !== this.sequence[page]) throw fail("moodle", "submissionoutofsequencefriendlymessage");
        if (name === `q9:${page + 1}_answer` && value !== this.answers[page]) {
          this.answers[page] = value;
          if (count) this.sequence[page]++;
        }
      }
  }
  private handle(fn: string, params: Params): unknown {
    const open = () => {
      if (this.state !== "inprogress") throw fail("moodle", "attemptalreadyclosed", "Bereits abgegeben");
    };
    switch (fn) {
      case "mod_quiz_get_quiz_access_information": return { canattempt: true, accessrules: ["Zeit: 10 min"], activerulenames: ["quizaccess_password"], preventaccessreasons: [] };
      case "mod_quiz_get_quiz_required_qtypes": return { questiontypes: ["essay"] };
      case "mod_quiz_get_user_attempts": return { attempts: params["status"] === "unfinished" && ["inprogress", "overdue"].includes(this.state) ? [{ id: 77, state: this.state, currentpage: 0 }] : [] };
      case "mod_quiz_get_attempt_access_information": return { isfinished: this.state === "finished", endtime: this.endtime, preventnewattemptreasons: [] };
      case "mod_quiz_start_attempt": this.state = "inprogress"; return { attempt: { id: 77, state: "inprogress", currentpage: 0, timestart: Math.floor(this.time / 1000) } };
      case "mod_quiz_get_attempt_data": open(); return { attempt: { id: 77, state: this.state }, nextpage: params["page"] === 0 ? 1 : -1, questions: [this.question(Number(params["page"]))] };
      case "mod_quiz_save_attempt": open(); this.take(params, false); return { status: true };
      case "mod_quiz_process_attempt": open(); this.take(params, true); if (params["finishattempt"] === 1) this.state = "finished"; return { state: this.state };
      case "mod_quiz_get_attempt_summary": return { questions: [this.question(0), this.question(1)] };
      case "mod_quiz_get_attempt_review": if (!this.review) throw fail("moodle", "noreview", "Erst nach Schluss sichtbar"); return { grade: "8", questions: [this.question(0)], additionaldata: [] };
      default: throw fail("permission");
    }
  }
}
const settle = async () => { for (let i = 0; i < 60; i++) await new Promise((done) => setImmediate(done)); };
const typed = (run: QuizRun, page: number, value: string): QuizField[] => [
  { name: `q9:${page + 1}_:sequencecheck`, value: String(run.questions[0].sequence) },
  { name: `q9:${page + 1}_answer`, value },
];
async function begin(fake: Fake, password = "") {
  const run = new QuizRun(fake.port, { quizId: 30, sequential: false, password });
  await run.start((await quizIntro(fake.port, 30)).running);
  run.ready(typed(run, 0, fake.answers[0]));
  return run;
}

test("intro: gate, password rule and running attempt", async () => {
  const fake = new Fake();
  const intro = await quizIntro(fake.port, 30);
  assert.equal(intro.gate, "app");
  assert.equal(intro.password, true);
  assert.equal(intro.running, undefined);
  fake.state = "inprogress";
  assert.equal((await quizIntro(fake.port, 30)).running?.id, 77);
});

test("three seconds after the last input it is saved once, the draft is kept until then", async () => {
  const fake = new Fake(), run = await begin(fake, "geheim");
  run.input(typed(run, 0, "A"));
  run.input(typed(run, 0, "Ab"));
  assert.ok(JSON.stringify([...fake.store]).includes("Ab"));
  await fake.pass(2900);
  await settle();
  assert.deepEqual(fake.writes(), ["start_attempt"]);
  await fake.pass(200);
  await settle();
  assert.deepEqual(fake.writes(), ["start_attempt", "save_attempt"]);
  assert.equal(fake.answers[0], "Ab");
  assert.ok(!JSON.stringify([...fake.store]).includes("Ab"));
  assert.ok(!JSON.stringify([...fake.store]).includes("geheim"));
  assert.equal(fake.calls.at(-1)!.params["preflightdata[0][value]"], "geheim");
});

test("focus 1: offline keeps the answers, says so and saves once after a fresh look", async () => {
  const fake = new Fake(), run = await begin(fake);
  fake.offline = true;
  run.input(typed(run, 0, "Mein Text"));
  await fake.pass(3000);
  await settle();
  assert.equal(run.notice, "offline");
  assert.equal(run.phase, "page");
  assert.ok(JSON.stringify([...fake.store]).includes("Mein Text"));
  const seen = fake.calls.length;
  await run.go(1);
  assert.equal(run.page, 0);
  fake.offline = false;
  await run.resume();
  await settle();
  assert.equal(run.notice, "");
  assert.equal(fake.answers[0], "Mein Text");
  const after = fake.calls.slice(seen).map((c) => c.fn);
  assert.ok(after.indexOf("mod_quiz_get_attempt_data") < after.indexOf("mod_quiz_save_attempt"));
  assert.equal(after.filter((fn) => fn === "mod_quiz_save_attempt").length, 1);
});

test("focus 1: a restart continues the same attempt with the unsent text", async () => {
  const fake = new Fake(), run = await begin(fake);
  fake.offline = true;
  run.input(typed(run, 0, "Unterwegs"));
  await fake.pass(3000);
  await settle();
  run.close();
  fake.offline = false;
  const again = new QuizRun(fake.port, { quizId: 30, sequential: false, password: "" });
  await again.start((await quizIntro(fake.port, 30)).running);
  assert.equal(again.restore?.find((f) => f.name === "q9:1_answer")?.value, "Unterwegs");
  again.ready(typed(again, 0, "Unterwegs"));
  await fake.pass(3000);
  await settle();
  assert.equal(fake.answers[0], "Unterwegs");
  assert.equal(fake.writes().filter((w) => w === "start_attempt").length, 1);
});

test("a lost start answer continues the attempt instead of starting twice", async () => {
  const fake = new Fake();
  fake.loseAnswer = true;
  const run = await begin(fake);
  assert.equal(run.attempt, 77);
  assert.deepEqual(fake.writes(), ["start_attempt"]);
});

test("page change, overview and one confirmed submit, never two writes at once", async () => {
  const fake = new Fake(), run = await begin(fake);
  run.input(typed(run, 0, "eins"));
  const saving = fake.pass(3000);
  await Promise.all([saving, run.go(1), run.go(1)]);
  await settle();
  assert.equal(run.page, 1);
  assert.equal(fake.writes().filter((w) => w === "process_attempt").length, 1);
  run.ready(typed(run, 1, ""));
  await run.overview();
  assert.equal(run.phase, "overview");
  assert.deepEqual(run.summary.map((q) => q.open), [false, true]);
  await Promise.all([run.submit(), run.submit()]);
  assert.equal(run.phase, "closed");
  assert.equal(run.review?.grade, "8");
  assert.equal(fake.calls.filter((c) => c.params["finishattempt"] === 1).length, 1);
  assert.equal(fake.mostWrites, 1);
});

test("a lost submit answer is never sent again: the server decides", async () => {
  const fake = new Fake(), run = await begin(fake);
  await run.overview();
  fake.loseAnswer = true;
  await run.submit();
  await run.resume();
  assert.equal(run.phase, "closed");
  assert.equal(fake.calls.filter((c) => c.params["finishattempt"] === 1).length, 1);
});

test("a submit that never arrived says so and waits for the next tap", async () => {
  const fake = new Fake(), run = await begin(fake);
  await run.overview();
  fake.offline = true;
  await run.submit();
  assert.equal(run.notice, "uncertain");
  fake.offline = false;
  await run.resume();
  await settle();
  assert.equal(run.phase, "overview");
  assert.equal(run.notice, "notsent");
  assert.equal(fake.state, "inprogress");
});

test("focus 2: time ends in the foreground", async () => {
  const fake = new Fake();
  fake.endtime = fake.time / 1000 + 60;
  const run = await begin(fake);
  assert.equal(run.left(), 60_000);
  run.input(typed(run, 0, "fast fertig"));
  fake.time += 60_000;
  run.tick();
  run.tick();
  await settle();
  const sent = fake.calls.filter((c) => c.params["finishattempt"] === 1);
  assert.equal(sent.length, 1);
  assert.equal(sent[0].params["timeup"], 1);
  assert.equal(fake.answers[0], "fast fertig");
  assert.equal(run.phase, "closed");
});

test("focus 2: after sleep the server decides, also with more time or an attempt already closed", async () => {
  const fake = new Fake();
  fake.endtime = fake.time / 1000 + 60;
  const run = await begin(fake);
  fake.endtime += 600;
  fake.time += 120_000;
  await run.resume();
  assert.equal(run.phase, "page");
  assert.equal(run.left(), 540_000);
  fake.state = "finished";
  fake.time += 600_000;
  await run.resume();
  assert.equal(run.phase, "closed");
  assert.equal(fake.calls.filter((c) => c.params["finishattempt"] === 1).length, 0);
});

test("focus 2: offline at the end tries again only after asking the server", async () => {
  const fake = new Fake();
  fake.endtime = fake.time / 1000 + 60;
  const run = await begin(fake);
  fake.time += 61_000;
  fake.offline = true;
  run.tick();
  await settle();
  assert.equal(run.expired, true);
  assert.equal(run.notice, "offline");
  fake.offline = false;
  const seen = fake.calls.length;
  await run.resume();
  await settle();
  assert.equal(fake.calls[seen].fn, "mod_quiz_get_attempt_access_information");
  assert.equal(run.phase, "closed");
});

test("the server clock counts, not the clock of the device", async () => {
  const fake = new Fake();
  const now = fake.port.now;
  fake.port.now = () => now() + 300_000; // Gerät geht fünf Minuten vor
  fake.endtime = fake.time / 1000 + 60;
  const run = await begin(fake);
  assert.equal(run.left(), 60_000);
});

test("focus 3: continued in the browser: the server state is shown, nothing is overwritten", async () => {
  const fake = new Fake(), run = await begin(fake);
  fake.answers[0] = "aus dem Browser";
  fake.sequence[0]++;
  run.input(typed(run, 0, "hier getippt"));
  await run.go(1);
  assert.equal(run.page, 0);
  assert.equal(run.notice, "changed");
  assert.equal(fake.answers[0], "aus dem Browser");
  assert.match(run.questions[0].html, /aus dem Browser/);
  run.ready(typed(run, 0, "aus dem Browser"));
  assert.equal(run.takeMine()?.find((f) => f.name === "q9:1_answer")?.value, "hier getippt");
  run.input(typed(run, 0, "hier getippt"));
  await run.go(1);
  assert.equal(run.page, 1);
  assert.equal(fake.answers[0], "hier getippt");
});

test("focus 3: input that was already autosaved is not lost silently either", async () => {
  const fake = new Fake(), run = await begin(fake);
  run.input(typed(run, 0, "hier getippt"));
  await fake.pass(3000);
  await run.resume();
  assert.equal(fake.answers[0], "hier getippt");
  fake.answers[0] = "aus dem Browser";
  fake.sequence[0]++;
  await run.overview();
  assert.equal(run.phase, "page");
  assert.equal(run.notice, "changed");
  assert.equal(run.takeMine()?.find((f) => f.name === "q9:1_answer")?.value, "hier getippt");
});

test("focus 2: time ended while the app was closed: the draft is submitted at once", async () => {
  const fake = new Fake();
  fake.endtime = fake.time / 1000 + 60;
  const first = await begin(fake);
  first.input(typed(first, 0, "knapp"));
  first.close();
  fake.time += 61_000;
  const run = new QuizRun(fake.port, { quizId: 30, sequential: false, password: "" });
  await run.start((await quizIntro(fake.port, 30)).running);
  assert.equal(run.phase, "closed");
  assert.equal(run.lost, false);
  assert.equal(fake.answers[0], "knapp");
});

test("focus 2 and 3: time ends while the page was answered elsewhere: submitted once without a loop", async () => {
  const fake = new Fake();
  fake.endtime = 1010;
  const run = await begin(fake);
  run.input(typed(run, 0, "hier getippt"));
  fake.answers[0] = "aus dem Browser";
  fake.sequence[0]++;
  fake.time += 11_000;
  run.tick();
  await run.resume();
  assert.equal(run.phase, "closed");
  assert.equal(run.lost, true);
  assert.equal(fake.answers[0], "aus dem Browser");
  assert.equal(fake.state, "finished");
});

test("focus 3: already submitted elsewhere", async () => {
  const fake = new Fake(), run = await begin(fake);
  fake.state = "finished";
  fake.review = false;
  run.input(typed(run, 0, "zu spät"));
  await fake.pass(3000);
  await settle();
  assert.equal(run.phase, "closed");
  assert.equal(run.review, null);
  assert.equal(run.detail, "Erst nach Schluss sichtbar");
  assert.equal(run.lost, true);
});
