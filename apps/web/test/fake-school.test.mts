import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { memoryStore, SchoolCache } from "../../../libs/ui/src/school-cache.ts";
import { dayPlan, LiveData, schoolResources } from "../../../libs/ui/src/cached-gateway.ts";
import { BrowserSchoolGateway } from "../src/school-gateway.ts";
// @ts-expect-error reines JavaScript ohne Typen
import { startFakeSchool } from "./fake-school.mjs";

/*
 * Im Browser ansehen: npm run build:web && node apps/web/test/fake-school.mjs
 * Dann http://localhost:4300 (Server demo.webuntis.com, Schule demo, Benutzer max, beliebiges Passwort).
 * http://localhost:4300/__fake/ schaltet Netz, Verzögerung und Sitzung um.
 */
let school: any;
before(async () => { school = await startFakeSchool({ port: 0, delay: 0 }); });
after(() => school.close());

const now = new Date();
const stamp = (d: Date) => d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate();
const day = (offset: number) => stamp(new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset));
const monday = day(-((now.getDay() + 6) % 7));

const gateway = () => new BrowserSchoolGateway(async (url, init) => {
  const { cache, credentials, redirect, referrerPolicy, ...rest } = init ?? {};
  return fetch(school.url + String(url).replace("https://www.eduvidual.at", "/eduvidual"), rest);
});
const login = { server: "demo.webuntis.com", school: "demo", username: "max", password: "x" };

test("the web gateway understands every answer of the fake school", async () => {
  const web = gateway();
  await assert.rejects(web.connect({ ...login, password: "falsch" }), { kind: "auth" });
  await web.connect(login);
  const week = await web.week(monday, day(13));
  assert.ok(week.lessons.length > 20);
  assert.ok(week.lessons.some((lesson) => lesson.code === "cancelled"));
  assert.ok(week.exams.length && week.homeworks.length && !week.failed);
  assert.equal((await web.messages()).length, 3);
  assert.match((await web.messageDetail(501)).text, /volle Text/);
  assert.equal((await web.news(day(0))).length, 1);
  assert.equal((await web.absences(day(-100), day(100))).length, 2);
  assert.ok((await web.lessonInfo(week.lessons[0]))?.topic);
  assert.ok((await web.plannerData(day(-100), day(100))).grades);
  const master = await web.masterData();
  assert.deepEqual([master.rooms.length, master.classes.length, master.timegrid.length], [6, 3, 6]);
  const plan = await dayPlan(web, master, monday);
  assert.equal(plan.missing, 0);
  assert.equal(plan.lessons.length, 18);

  const courses = await web.connectEduvidual("max", "x");
  assert.equal(courses.length, 3);
  const { sections, files } = await web.eduCourse(701);
  assert.deepEqual([sections.length, files.length], [3, 3]);
  assert.equal(new TextDecoder().decode(await web.eduFile(701, files[0].moduleId, 0)), "Erfundenes Skript der Demo-Schule.");
  for (const kind of ["assignments", "forums", "quizzes", "grades", "calendar", "submission", "discussions", "posts", "attempts"] as const)
    assert.ok(await web.eduDetail(kind, 701), kind);
  assert.ok(await web.eduNotifications());
});

test("offline and an ended session keep the saved week, an expired token is renewed silently", async () => {
  const web = gateway();
  await web.connect(login);
  const data = new LiveData(new SchoolCache(memoryStore()));
  let lost = 0;
  data.onAuthLost = () => { lost++; };
  data.open("max");
  data.mode = "online";
  const week = schoolResources(web).week(monday);
  const first = (await data.show(week)).value;
  assert.ok(first?.lessons.length);

  school.state.token++;
  assert.equal((await data.show(week, { force: true })).state, "content");

  school.state.offline = true;
  const offline = await data.show(week, { force: true });
  assert.deepEqual([offline.state, offline.failure], ["contentStale", "network"]);
  assert.equal(offline.value?.lessons.length, first.lessons.length);
  school.state.offline = false;

  school.state.session++;
  const ended = await data.show(week, { force: true });
  assert.equal(ended.value?.lessons.length, first.lessons.length);
  assert.equal(lost, 1);
});
