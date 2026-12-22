/**
 * Erfundene Schule zum Ausprobieren der gebauten Web-App, ohne Abhängigkeiten und ohne echte Server.
 *
 *   npm run build:web
 *   node apps/web/test/fake-school.mjs [--port 4300] [--delay 3000]
 *
 * Danach http://localhost:4300 öffnen und anmelden: Server demo.webuntis.com, Schule demo, Benutzer max,
 * beliebiges Passwort („falsch“ wird abgelehnt). Eduvidual nimmt ebenfalls jede Anmeldung an.
 * Schalter (im Browser oder mit curl): /__fake/ zeigt alle mit dem aktuellen Stand.
 */
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, join, normalize } from "node:path";
import { fileURLToPath } from "node:url";
import { PICTURE, functions, richCourse, superMoodle, superRest, superState } from "./fake-super.mjs";

const DIST = fileURLToPath(new URL("../dist/browser", import.meta.url));
const MIME = { ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".css": "text/css", ".png": "image/png", ".webmanifest": "application/manifest+json", ".woff": "font/woff", ".woff2": "font/woff2" };

const previewRules = async () =>
  /"Content-Security-Policy",\s*"value": "([^"]+)"/.exec(await readFile(new URL("../firebase.preview.json", import.meta.url), "utf8"))[1];

// --- Erfundene Daten

const SUBJECTS = [[1, "D", "Deutsch"], [2, "E", "Englisch"], [3, "AM", "Angewandte Mathematik"], [4, "DBI", "Datenbanken"], [5, "NVS", "Netzwerke"], [6, "BSP", "Bewegung und Sport"], [7, "RK", "Reparaturwerkstätte und Konstruktionsübungen"]];
const TEACHERS = [[1, "BERG", "Berger"], [2, "HUBE", "Huber"], [3, "LANG", "Langer"], [4, "MOSE", "Moser"], [5, "WINK", "Winkler"]];
const ROOMS = [[1, "R101"], [2, "R102"], [3, "R203"], [4, "EDV1", "Computersaal 1"], [5, "TS", "Turnsaal"], [6, "R204"]];
const CLASSES = [[1, "3AHIT"], [2, "3BHIT"], [3, "4AHIT"]];
const GRID = [[800, 850], [850, 940], [955, 1045], [1045, 1135], [1145, 1235], [1330, 1420]];
const COURSES = [[701, "Datenbanken 3AHIT", 60], [702, "Netzwerke 3AHIT", 35], [703, "Deutsch 3AHIT", 80]];

const entity = (list, id) => {
  const [, name, longname = name] = list.find((item) => item[0] === id);
  return { id, name, longname };
};
const stamp = (d) => d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate();
const dateOf = (n) => new Date(Math.floor(n / 10000), (Math.floor(n / 100) % 100) - 1, n % 100, 12);
const shift = (n, days) => { const d = dateOf(n); d.setDate(d.getDate() + days); return stamp(d); };
/** Verschiebt die Uhr von Schule und App, damit auch abends eine laufende Stunde zu sehen ist. */
let clockShift = 0;
const today = () => stamp(new Date(Date.now() + clockShift));
const iso = (n, time = "08:00") => `${String(n).replace(/(\d{4})(\d{2})(\d{2})/, "$1-$2-$3")}T${time}:00`;
const seconds = (n, hour = 23) => Math.floor(dateOf(n).setHours(hour, 0, 0, 0) / 1000);

/** Stunden aller Klassen eines Tages; aus dem Datum berechnet, damit jede Woche andere, aber feste Daten hat. */
function dayLessons(date) {
  const day = dateOf(date).getDay();
  if (day === 0 || day === 6) return [];
  // Nur mit verstellter Uhr sind in den Ferien keine Stunden; sonst hätte ein Test im Dezember nichts zu prüfen.
  if (clockShift && (date % 10000 >= 1224 || date % 10000 <= 106)) return [];
  return CLASSES.flatMap(([klasse], c) =>
    GRID.slice(0, day === 5 ? 4 : 6).flatMap(([startTime, endTime], slot) => {
      const n = date + slot * 3 + c * 4;
      const lesson = (id, extra) => ({
        id, date, startTime, endTime, kl: [entity(CLASSES, klasse)],
        su: [entity(SUBJECTS, (n % 7) + 1)], te: [entity(TEACHERS, ((n + c) % 5) + 1)], ro: [entity(ROOMS, ((slot + c * 2) % 6) + 1)], ...extra,
      });
      const id = (date % 1000000) * 100 + c * 10 + slot;
      if (c === 0 && day === 2 && slot === 1) return [lesson(id, { code: "cancelled" })];
      if (c === 0 && day === 3 && slot === 2) return [lesson(id, { code: "irregular", substText: "Vertretung" })];
      // Zwei Gruppen gleichzeitig: müssen im Plan nebeneinander stehen.
      if (c === 0 && day === 4 && slot === 3)
        return [lesson(id, { sg: "Gruppe 1" }), lesson(id + 9, { sg: "Gruppe 2", su: [entity(SUBJECTS, 5)], ro: [entity(ROOMS, 4)] })];
      return [lesson(id)];
    }),
  );
}
function timetable({ element, startDate, endDate }) {
  const field = { 1: "kl", 2: "te", 3: "su", 4: "ro" }[element.type];
  const id = field ? element.id : 1;
  const out = [];
  for (let date = startDate, i = 0; date <= endDate && i < 400; date = shift(date, 1), i++)
    out.push(...dayLessons(date).filter((lesson) => lesson[field ?? "kl"].some((e) => e.id === id)));
  return out;
}
const within = (query, items) =>
  items.filter((item) => item.date >= Number(query.get("startDate") ?? 0) && item.date <= Number(query.get("endDate") ?? 99999999));
const list = (rows) => rows.map(([id, name, longName = name]) => ({ id, name, longName }));

function rpc(method, params, state) {
  const year = dateOf(today()).getMonth() >= 7 ? Math.floor(today() / 10000) : Math.floor(today() / 10000) - 1;
  switch (method) {
    case "authenticate":
      if (params.password === "falsch") return { error: { code: -8504, message: "bad credentials" } };
      return { result: { sessionId: `s${state.session}`, personId: 7, personType: 5, klasseId: 1 } };
    case "logout": return { result: null };
    case "getTimetable": return { result: timetable(params.options) };
    case "getKlassen": return { result: list(CLASSES) };
    case "getTeachers": return { result: list(TEACHERS) };
    case "getSubjects": return { result: list(SUBJECTS).map((subject, i) => ({ ...subject, backColor: ["ffff99", "7c3aed", "202020", "ff8000", "", "00c0a0"][i] ?? "" })) };
    case "getRooms": return { result: list(ROOMS) };
    case "getTimegridUnits": return { result: [1, 2, 3, 4, 5].map((day) => ({ day, timeUnits: GRID.map(([startTime, endTime], i) => ({ name: String(i + 1), startTime, endTime })) })) };
    case "getCurrentSchoolyear": return { result: { id: 1, name: `${year}/${year + 1}`, startDate: year * 10000 + 901, endDate: (year + 1) * 10000 + 710 } };
    case "getHolidays": return { result: [{ id: 1, name: "Weihnachtsferien", longName: "Weihnachtsferien", startDate: year * 10000 + 1224, endDate: (year + 1) * 10000 + 106 }] };
    case "getClassregEvents": return { result: [{ date: shift(today(), -1), subject: "DBI", text: "Normalformen wiederholt" }] };
    default: return { error: { code: -32601, message: "method not found" } };
  }
}

function rest(path, query, state) {
  const now = today();
  if (path === "exams")
    return { data: { exams: within(query, [
      { id: 301, subject: "AM", name: "Schularbeit Integralrechnung", text: "Kapitel 4 bis 6", date: shift(now, 2), examType: "Schularbeit" },
      { id: 302, subject: "E", name: "Vocabulary Test", text: "Unit 5", date: shift(now, 8), examType: "Test" },
      { id: 303, subject: "DBI", name: "SQL-Test", text: "", date: shift(now, -10), examType: "Test", grade: "2" },
    ]) } };
  if (path === "homeworks/lessons")
    return { data: { lessons: [{ id: 1, subject: "DBI" }, { id: 2, subject: "D" }], homeworks: within(query, [
      { id: 201, lessonId: 1, date: shift(now, -1), dueDate: shift(now, 1), text: "ER-Diagramm fertig zeichnen" },
      { id: 202, lessonId: 2, date: now, dueDate: shift(now, 3), text: "Erörterung, 400 Wörter" },
      { id: 203, lessonId: 1, date: shift(now, 5), dueDate: shift(now, 7), text: "Abfragen 1 bis 10" },
    ]) } };
  if (path === "classreg/absences/students")
    return { data: { absences: [
      { id: 401, startDate: shift(now, -20), endDate: shift(now, -20), startTime: 800, endTime: 1235, reason: "Krankheit", text: "", isExcused: true },
      { id: 402, startDate: shift(now, -3), endDate: shift(now, -3), startTime: 800, endTime: 850, reason: "Verspätung", text: "Zug", isExcused: false },
      ...state.reported,
    ] } };
  if (path === "classreg/grade/gradeList")
    return { data: { grades: [
      { lesson: { subjects: "D" }, grades: [{ mark: { name: "2", markDisplayValue: 2 }, date: shift(now, -15), text: "Referat", examType: { name: "Mündlich" } }] },
      { lesson: { subjects: "AM" }, grades: [{ mark: { name: "3", markDisplayValue: 3 }, date: shift(now, -30), text: "1. Schularbeit", examType: { name: "Schularbeit" } }] },
    ] } };
  if (path === "public/news/newsWidgetData")
    return { data: { messagesOfDay: [{ id: 1, subject: "Tag der offenen Tür", text: "Am Freitag ab 13 Uhr, <b>Helfer gesucht</b>." }] } };
  if (path === "rest/view/v2/calendar-entry/detail")
    return { calendarEntries: [{ teachingContent: "Übungen am Beispiel der Schulbibliothek", notesAll: "Laptop mitnehmen", homeworks: [{ text: "Seite 42 lesen" }] }] };
  const sender = (name) => ({ displayName: name });
  const messages = [
    { id: 501, subject: "Elternsprechtag", sentDateTime: iso(shift(now, -1)), sender: sender("Direktion"), contentPreview: "Der Elternsprechtag findet am …", isMessageRead: state.read.has(501) },
    { id: 502, subject: "Stundentausch", sentDateTime: iso(shift(now, -4)), sender: sender("Berger"), contentPreview: "Am Donnerstag tauschen wir …", isMessageRead: true, isReplyAllowed: true, hasAttachments: true },
  ];
  const confirm = state.super.confirmed.has(503) ? null : { id: 503, subject: "Skikurs: bitte bestätigen", sentDateTime: iso(shift(now, -2)), sender: sender("Winkler"), contentPreview: "Anmeldung bis Freitag …", isMessageRead: state.read.has(503) };
  if (path === "rest/view/v1/messages") return { incomingMessages: messages, readConfirmationMessages: confirm ? [confirm] : [] };
  const id = Number(path.match(/^rest\/view\/v1\/messages\/(\d+)$/)?.[1]);
  const message = [...messages, confirm].find((item) => item?.id === id);
  if (message) {
    state.read.add(id);
    return { ...message, content: `<p>Liebe Schülerinnen und Schüler,</p><p>das ist der volle Text zu „${message.subject}“.<br>Er ist länger als die Vorschau.</p><p>Liebe Grüße</p>`, attachments: [{ name: "Information.pdf" }], storageAttachments: id === 502 ? [{ id: "ab-502", name: "Tauschplan.pdf" }] : [], replyHistory: state.super.replies.get(id) ?? [] };
  }
  return undefined;
}

function moodle(fn, body, state) {
  const now = today();
  const course = Number(body.get("courseid") ?? body.get("courseids[0]"));
  const item = Number(body.get("assignid") ?? body.get("forumid") ?? body.get("discussionid") ?? body.get("quizid"));
  if (fn === "core_course_get_contents" && course === 702) return richCourse(state);
  if (fn !== "mod_quiz_get_quizzes_by_courses" || course === 702) {
    const answer = superMoodle(fn, body, state, Date.now() + clockShift);
    if (answer !== undefined && (fn !== "mod_quiz_get_user_attempts" || item === 7023 || item === 7029)) return answer;
  }
  switch (fn) {
    case "core_webservice_get_site_info": return { userid: 77, username: "max.beispiel", functions: functions(state), fullname: "Max Beispiel", sitename: "Demo" };
    case "core_course_get_enrolled_courses_by_timeline_classification":
      if (body.get("classification") === "past") return { courses: Number(body.get("offset")) ? [] : [{ id: 690, fullname: "Datenbanken 2AHIT", summary: "", progress: 100 }], nextoffset: 1 };
      if (body.get("classification") === "future") return { courses: [], nextoffset: 0 };
      return { courses: Number(body.get("offset")) ? [] : COURSES.map(([id, fullname, progress]) => ({ id, fullname, summary: `<p>Unterlagen zu ${fullname}</p>`, progress })), nextoffset: COURSES.length };
    case "core_calendar_get_calendar_upcoming_view":
      return { events: COURSES.map(([id, fullname], i) => ({ id: 900 + i, name: `Abgabe ${i + 1} ist fällig`, activityname: `Abgabe ${i + 1}`, modulename: "assign", instance: id * 10 + 1, timesort: seconds(shift(now, i + 1)), course: { id, fullname } })) };
    case "message_popup_get_popup_notifications":
      return { notifications: [{ id: 81, subject: "Neue Unterlage in Datenbanken", smallmessage: "Skript 5 ist da", timecreated: seconds(shift(now, -1), 10), read: state.read.has(81) }], unreadcount: state.read.has(81) ? 0 : 1 };
    case "core_course_get_contents":
      return [1, 2, 3].map((n) => ({ id: course * 10 + n, name: `Thema ${n}`, summary: `<p>Einführung zu Thema ${n}</p>`, modules: [
        { id: course * 100 + n, name: `Skript ${n}`, modname: "resource", description: "", contents: [{ type: "file", filename: `skript-${n}.txt`, filesize: 34, mimetype: "text/plain", fileurl: `https://www.eduvidual.at/pluginfile.php/1/skript-${n}.txt` }] },
        { id: course * 100 + 10 + n, name: `Abgabe ${n}`, modname: "assign", description: "<p>Als PDF abgeben</p>" },
      ] }));
    case "mod_assign_get_assignments": return { courses: [{ id: course, assignments: [{ id: course * 10 + 1, cmid: course * 100 + 11, name: "Abgabe 1", intro: "<p>Als PDF abgeben</p>", duedate: seconds(shift(now, 2)), submissiondrafts: 1, configs: [{ subtype: "assignsubmission", plugin: "onlinetext", name: "enabled", value: "1" }] }] }] };
    case "mod_assign_get_submission_status": return { lastattempt: { canedit: true, gradingstatus: "notgraded", submission: { status: "draft", attemptnumber: 0, timemodified: seconds(now, 8), plugins: [] } } };
    case "mod_forum_get_forums_by_courses": return [{ id: course * 10 + 2, name: "Fragen zum Kurs", intro: "Hier Fragen stellen", cancreatediscussions: true }];
    case "mod_forum_get_forum_discussions":
      if (item === 7022) return { discussions: Array.from({ length: Number(body.get("page")) > 1 ? 0 : Number(body.get("page")) ? 3 : Number(body.get("perpage")) || 10 }, (_, i) => ({ discussion: 90000 - i - 100 * Number(body.get("page")), name: `Frage ${Number(body.get("page")) ? "älter" : "neu"} ${i + 1}`, message: "<p>Wie geht das?</p>", userfullname: "Lena Beispiel", pinned: false })) };
      return { discussions: [{ discussion: item * 10, name: "Frage zu Beispiel 3", message: "<p>Wie geht Punkt b?</p>", userfullname: "Lena Beispiel", pinned: false }] };
    case "mod_forum_get_discussion_posts": return { posts: [{ id: 1, subject: "Frage zu Beispiel 3", message: "<p>Wie geht Punkt b?</p>", author: { fullname: "Lena Beispiel" }, timecreated: seconds(shift(now, -2), 9), capabilities: { reply: true } }] };
    case "mod_quiz_get_quizzes_by_courses": return { quizzes: [{ id: course * 10 + 3, name: "Wiederholung", intro: "", timelimit: 600, attempts: 2, grade: 10 }] };
    case "mod_quiz_get_user_attempts": return { attempts: [{ attempt: 1, state: "finished", timestart: seconds(shift(now, -5), 9), timefinish: seconds(shift(now, -5), 10), sumgrades: 8 }] };
    case "gradereport_user_get_grade_items": return { usergrades: [{ gradeitems: [{ id: 1, itemname: "Abgabe 1", gradeformatted: "9,00" }] }] };
    case "core_message_mark_notification_read":
      state.read.add(Number(body.get("notificationid")));
      return { notificationid: Number(body.get("notificationid")), warnings: [] };
    default: return { exception: "webservice_access_exception", errorcode: "accessexception", message: "Nicht nachgebaut" };
  }
}

// --- Server

/** Startet die erfundene Schule; `state` lässt sich auch im laufenden Betrieb ändern. */
export async function startFakeSchool({ port = 4300, delay = 3000, root = DIST } = {}) {
  const state = { delay, offline: false, session: 1, token: 1, reported: [], read: new Set(), super: superState(), log: [], active: 0, peak: 0 };
  const controls = () => `<!doctype html><meta charset="utf-8"><title>Erfundene Schule</title><h1>Erfundene Schule</h1>
<p>Verzögerung ${state.delay} ms, ${state.offline ? "OHNE NETZ" : "mit Netz"}, höchstens ${state.peak} Anfragen gleichzeitig</p>
<ul><li><a href="/__fake/offline?on=1">Netz aus</a> / <a href="/__fake/offline?on=0">Netz an</a>
<li><a href="/__fake/delay?ms=0">0 ms</a>, <a href="/__fake/delay?ms=3000">3 s</a>, <a href="/__fake/delay?ms=10000">10 s</a> je Anfrage
<li><a href="/__fake/expire?what=token">Token ablaufen lassen</a> (App erneuert still) / <a href="/__fake/expire?what=session">Sitzung beenden</a> (App fragt nach der Anmeldung)
<li>Uhr: <a href="/__fake/clock?at=2026-12-15T10:20">Dienstag 10:20</a>, <a href="/__fake/clock?at=2026-12-17T11:00">zwei Gruppen</a>, <a href="/__fake/clock?at=2026-12-28T09:00">Ferien</a>, <a href="/__fake/clock">echt</a> (danach App zweimal neu laden: der Service Worker zeigt zuerst die gespeicherte Startseite)
<li>Test: <a href="/__fake/quiz?left=20">nur noch 20 s</a>, <a href="/__fake/quiz?elsewhere=1">im Browser weitergemacht</a>, <a href="/__fake/quiz?done=1">im Browser abgegeben</a> (Passwort des Tests: netz)
<li>WebUntis: <a href="/__fake/untis?as=html">HTML statt JSON</a>, <a href="/__fake/untis?as=denied">gesperrt</a>, <a href="/__fake/untis?as=">normal</a>; Eduvidual: <a href="/__fake/edu?denied=1">Funktionen gesperrt</a>, <a href="/__fake/edu?denied=">normal</a>
<li><a href="/__fake/reset">Protokoll leeren</a></ul><pre>${state.log.join("\n")}</pre>`;

  const server = createServer(async (request, response) => {
    const url = new URL(request.url, "http://localhost");
    const send = (status, body, type = "application/json", headers = {}) => {
      response.writeHead(status, { "Content-Type": type, "Cache-Control": "no-store", ...headers });
      response.end(typeof body === "string" || Buffer.isBuffer(body) ? body : JSON.stringify(body));
    };
    try {
      if (url.pathname.startsWith("/__fake/")) {
        const what = url.pathname.slice("/__fake/".length);
        if (what === "offline") state.offline = url.searchParams.get("on") !== "0";
        if (what === "delay") state.delay = Math.max(0, Number(url.searchParams.get("ms")) || 0);
        if (what === "clock") clockShift = (Date.parse(url.searchParams.get("at") ?? "") || Date.now()) - Date.now();
        if (what === "expire") {
          state.token++;
          if (url.searchParams.get("what") !== "token") state.session++;
        }
        const quiz = state.super.attempt;
        if (what === "quiz" && quiz) {
          if (url.searchParams.has("left")) quiz.end = Math.floor((Date.now() + clockShift) / 1000) + Number(url.searchParams.get("left"));
          if (url.searchParams.has("done")) quiz.state = "finished";
          if (url.searchParams.has("elsewhere")) for (const slot of [1, 3, 5]) { state.super.answers[slot] = { answer: slot === 5 ? "Im Browser getippt" : "1" }; state.super.sequence[slot]++; }
        }
        if (what === "untis") state.super.untis = url.searchParams.get("as") ?? "";
        if (what === "edu") state.super.eduDenied = !!url.searchParams.get("denied");
        if (what === "reset") Object.assign(state, { log: [], peak: 0 });
        return what ? send(303, "", "text/plain", { Location: "/__fake/" }) : send(200, controls(), MIME[".html"]);
      }
      if (state.offline) return request.socket.destroy();

      const chunks = [];
      for await (const chunk of request) chunks.push(chunk);
      const raw = Buffer.concat(chunks).toString("utf8");

      if (url.pathname.startsWith("/untis/") || url.pathname.startsWith("/eduvidual/")) {
        const json = url.pathname.endsWith(".do") || url.pathname.endsWith("schoolquery2") ? JSON.parse(raw) : undefined;
        const form = json ? undefined : new URLSearchParams(raw);
        const name = json?.method ?? form?.get("wsfunction") ?? url.pathname.replace(/^.*\/api\//, "");
        state.log.push(`${new Date().toLocaleTimeString("de-AT")} ${name}`);
        state.peak = Math.max(state.peak, ++state.active);
        await new Promise((resolve) => setTimeout(resolve, state.delay));
        state.active--;
        if (state.offline) return request.socket.destroy();

        if (url.pathname.startsWith("/eduvidual/")) {
          if (url.pathname.endsWith("/login/token.php")) return send(200, form.get("password") === "falsch" ? { errorcode: "invalidlogin" } : { token: "erfunden" });
          if (url.pathname.endsWith("bild.png")) return send(200, PICTURE, "image/png");
          if (url.pathname.endsWith("index.html")) return send(200, "<h3>Kapitel</h3><p>Text aus dem Handbuch.</p>", "text/html");
          if (url.pathname.includes("pluginfile.php")) return send(200, "Erfundenes Skript der Demo-Schule.", "text/plain");
          return send(200, moodle(form.get("wsfunction"), form, state));
        }
        if (json?.method === "searchSchool")
          return send(200, { result: { schools: [{ server: "demo.webuntis.com", loginName: "demo", displayName: "Demo-Schule", address: "1010 Wien, Beispielgasse 1" }] } });
        const alive = json?.method === "authenticate" || (request.headers["x-untis-cookie"] ?? "").includes(`JSESSIONID=s${state.session}`);
        if (json) return send(200, { jsonrpc: "2.0", id: json.id, ...(alive ? rpc(json.method, json.params, state) : { error: { code: -8520, message: "not authenticated" } }) });
        const path = url.pathname.replace(/^.*?\/api\//, "");
        if (path === "token/new") return alive ? send(200, `fake.${state.token}.token`, "text/plain") : send(401, {});
        if (!alive || request.headers.authorization !== `Bearer fake.${state.token}.token`) return send(401, {});
        if (request.method === "POST" && path === "classreg/absences/students") {
          const report = JSON.parse(raw);
          state.reported.push({ ...report, id: 450 + state.reported.length, isExcused: false });
          return send(200, {});
        }
        const extra = superRest(request.method, path, url.searchParams, raw, state, iso(today(), "09:30"));
        if (extra) return send(extra.status, extra.body, extra.type);
        const answer = rest(path, url.searchParams, state);
        return answer ? send(200, answer) : send(404, {});
      }

      // Gebaute App wie beim Hosting: Unbekanntes liefert die Startseite.
      const path = normalize(join(root, decodeURIComponent(url.pathname)));
      const file = path.startsWith(normalize(root)) && extname(path) ? await readFile(path).catch(() => undefined) : undefined;
      if (file && extname(path) !== ".html") return send(200, file, MIME[extname(path)] ?? "application/octet-stream");
      // Eduvidual wird sonst direkt angesprochen; hier landet es bei der erfundenen Schule.
      const redirect = `<script>{const real=fetch;globalThis.fetch=(url,init)=>real(String(url).startsWith("https://www.eduvidual.at/")?String(url).replace("https://www.eduvidual.at","/eduvidual"):url,init)}</script>`;
      const clock = clockShift ? `<script>{const Real=Date;globalThis.Date=class extends Real{constructor(...a){a.length?super(...a):super(Real.now()+${clockShift})}static now(){return Real.now()+${clockShift}}}}</script>` : "";
      const html = await readFile(join(root, "index.html"), "utf8").catch(() => "<head></head>Zuerst npm run build:web ausführen.");
      // Dieselben Regeln wie beim Hosting, damit ein gesperrter Rahmen oder ein gesperrtes Bild hier auffällt; nur die zwei Zeilen oben dürfen laufen.
      return send(200, html.replace("<head>", `<head>${clock}${redirect}`), MIME[".html"], { "Content-Security-Policy": `${await previewRules()}; script-src 'self' 'unsafe-inline'` });
    } catch (error) {
      if (!response.headersSent) send(500, { error: String(error) });
    }
  });
  await new Promise((resolve, reject) => server.once("error", reject).listen(port, "127.0.0.1", resolve));
  return { url: `http://localhost:${server.address().port}`, state, close: () => new Promise((resolve) => { server.close(resolve); server.closeAllConnections(); }) };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const option = (name, fallback) => {
    const at = process.argv.indexOf(`--${name}`);
    return at < 0 ? fallback : Number(process.argv[at + 1]);
  };
  const { url, state } = await startFakeSchool({ port: option("port", 4300), delay: option("delay", 3000) });
  console.log(`Erfundene Schule: ${url} (Schalter: ${url}/__fake/), ${state.delay} ms je Anfrage`);
}
