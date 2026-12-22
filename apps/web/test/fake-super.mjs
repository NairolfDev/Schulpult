/** Etappe 3 der erfundenen Schule: Kursinhalte, Test, Umfrage, Direktnachrichten, WebUntis-Nachrichten, Sprechstunden, Dienste. */
import { deflateSync } from "node:zlib";

const EDU = "https://www.eduvidual.at";
export const superState = () => ({
  /** `html`: WebUntis antwortet mit einer Seite statt JSON, `denied`: 403. */
  untis: "", eduDenied: false,
  sent: [], confirmed: new Set(), replies: new Map(), ticks: new Map([[70203, 1]]), votes: [],
  attempt: null, finished: 0, answers: {}, sequence: { 1: 1, 2: 1, 3: 1, 4: 1, 5: 1 },
  talks: new Map([[61, [{ id: 1, useridfrom: 90, text: "<p>Hallo Max, hast du die Übung schon gemacht?</p>", timecreated: 1 }]], [62, [{ id: 2, useridfrom: 91, text: "<p>Danke für die Abgabe.</p>", timecreated: 2 }]]]),
  unreadTalks: new Set([61]), multipart: null,
});

/** Kleines echtes PNG (blaues Rechteck), damit Bilder in Fragen sichtbar sind. */
export const PICTURE = (() => {
  const table = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
  const crc = (b) => { let c = 0xffffffff; for (const x of b) c = table[(c ^ x) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (type, data) => { const body = Buffer.concat([Buffer.from(type), data]); const out = Buffer.alloc(body.length + 8); out.writeUInt32BE(data.length, 0); body.copy(out, 4); out.writeUInt32BE(crc(body), body.length + 4); return out; };
  const [w, h] = [240, 90], head = Buffer.alloc(13);
  head.writeUInt32BE(w, 0); head.writeUInt32BE(h, 4); head.set([8, 2, 0, 0, 0], 8);
  const rows = Buffer.concat(Array.from({ length: h }, () => Buffer.concat([Buffer.from([0]), Buffer.alloc(w * 3, Buffer.from([30, 110, 160]))])));
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", head), chunk("IDAT", deflateSync(rows)), chunk("IEND", Buffer.alloc(0))]);
})();

const FUNCTIONS = ["core_webservice_get_site_info", "core_course_get_enrolled_courses_by_timeline_classification", "mod_assign_get_assignments", "core_course_get_contents", "mod_page_get_pages_by_courses", "mod_glossary_get_entries_by_letter", "mod_wiki_get_subwiki_pages", "mod_choice_get_choices_by_courses", "mod_choice_get_choice_options", "mod_choice_get_choice_results", "mod_choice_submit_choice_response", "mod_feedback_get_feedback_access_information", "mod_feedback_get_page_items", "core_completion_update_activity_completion_status_manually", "mod_quiz_get_quizzes_by_courses", "mod_quiz_get_quiz_access_information", "mod_quiz_get_quiz_required_qtypes", "mod_quiz_get_user_attempts", "mod_quiz_get_attempt_access_information", "mod_quiz_start_attempt", "mod_quiz_get_attempt_data", "mod_quiz_save_attempt", "mod_quiz_process_attempt", "mod_quiz_get_attempt_summary", "mod_quiz_get_attempt_review", "mod_forum_get_forum_discussions", "core_calendar_get_action_events_by_timesort", "gradereport_overview_get_course_grades", "core_message_get_conversations", "core_message_get_conversation_messages", "core_message_get_unread_conversations_count", "core_message_send_messages_to_conversation", "core_message_mark_all_conversation_messages_as_read"];
export const functions = (state) => (state.super.eduDenied ? FUNCTIONS.slice(0, 3) : FUNCTIONS).map((name) => ({ name, version: "1" }));

const evil = `<script>document.body.innerHTML="SCRIPT LIEF"</script><img src="https://fremd.example/zaehler.gif" onerror="parent.postMessage('x')">`;
const picture = `<p><img src="${EDU}/webservice/pluginfile.php/9/bild.png" alt="Netzplan"></p>`;

/** Kurs 702 hat von jeder Art eine Aktivität. */
export function richCourse(state) {
  const tick = (id, rule) => ({ completion: rule, completiondata: { state: state.super.ticks.get(id) ?? 0 } });
  const module = (id, modname, name, extra = {}) => ({ id, instance: id - 70000, modname, name, uservisible: true, completion: 0, url: `${EDU}/mod/${modname}/view.php?id=${id}`, ...extra });
  const file = (filename, extra = {}) => ({ type: "file", filename, filepath: "/", filesize: 34, mimetype: "text/plain", fileurl: `${EDU}/webservice/pluginfile.php/1/${filename}`, ...extra });
  return [
    { id: 7021, name: "Woche 1: Grundlagen", summary: `<p>Einstieg in <b>IP-Adressen</b> und Subnetze.</p>${picture}${evil}`, modules: [
      module(70201, "label", "Hinweis", { description: "<p>Bitte bis Freitag durchlesen.</p>" }),
      module(70202, "resource", "Skript Netzwerke", { contents: [file("skript.txt")] }),
      module(70203, "page", "Merkblatt Subnetze", tick(70203, 1)),
      module(70204, "book", "Handbuch", { ...tick(70204, 1), contents: [{ type: "content", filename: "structure", content: JSON.stringify([{ title: "Einführung", href: "1/index.html", subitems: [] }, { title: "Adressen", href: "2/index.html", subitems: [] }]) }, file("index.html", { filepath: "/1/", mimetype: "text/html" }), file("index.html", { filepath: "/2/", mimetype: "text/html" })] }),
      module(70205, "folder", "Übungsdateien", { contents: [file("uebung-1.txt"), file("uebung-2.txt")] }),
      module(70206, "url", "Subnetz-Rechner", { contents: [{ type: "url", filename: "Rechner", fileurl: "https://example.org/subnetz" }] }),
    ] },
    { id: 7022, name: "Woche 2: Üben", summary: "", modules: [
      module(70211, "quiz", "Test: Subnetze", { instance: 7023, ...tick(70211, 2) }),
      module(70212, "assign", "Abgabe 1", { instance: 7021, ...tick(70212, 2) }),
      module(70213, "forum", "Fragen zum Kurs", { instance: 7022 }),
      module(70214, "choice", "Termin für die Wiederholung", { instance: 40 }),
      module(70215, "feedback", "Rückmeldung zum Unterricht", { instance: 41 }),
      module(70216, "glossary", "Fachbegriffe", { instance: 42 }),
      module(70217, "wiki", "Klassenwiki", { instance: 43 }),
      module(70218, "h5pactivity", "Interaktive Übung"),
      module(70219, "kaltura", "Unbekannte Aktivität"),
      module(70220, "quiz", "Drag-and-drop-Test", { instance: 7029 }),
      module(70221, "assign", "Projektarbeit", { uservisible: false, availabilityinfo: "Verfügbar ab <strong>Montag</strong>" }),
    ] },
    { id: 7023, name: "Woche 3", summary: "", modules: [] },
  ];
}

const QUESTIONS = [
  [0, 1, "multichoice", (a) => `<p>Welche Adresse ist privat?</p>${picture}<div class="answer">${["8.8.8.8", "192.168.1.1", "1.1.1.1"].map((t, i) => `<div><input type="radio" name="q9:1_answer" value="${i}" id="a${i}"${a.answer === String(i) ? " checked" : ""}><label for="a${i}">${t}</label></div>`).join("")}</div>`],
  [0, 2, "multichoice", (a) => `<p>Welche sind Übertragungsmedien?</p><div class="answer">${["Kupfer", "Glasfaser", "Router"].map((t, i) => `<div><input type="hidden" name="q9:2_choice${i}" value="0"><input type="checkbox" name="q9:2_choice${i}" value="1" id="b${i}"${a[`choice${i}`] === "1" ? " checked" : ""}><label for="b${i}">${t}</label></div>`).join("")}</div>`],
  [1, 3, "shortanswer", (a) => `<p>Wie viele Bit hat eine IPv4-Adresse? <a href="https://example.org/ipv4">Nachlesen</a></p><p><label for="c">Antwort</label> <input type="text" name="q9:3_answer" id="c" value="${a.answer ?? ""}"></p>`],
  [1, 4, "match", (a) => `<table class="answer"><tr><td>/24</td><td><select name="q9:4_sub0" aria-label="/24"><option value="0">Auswählen …</option><option value="1"${a.sub0 === "1" ? " selected" : ""}>256 Adressen</option><option value="2"${a.sub0 === "2" ? " selected" : ""}>4 Adressen</option></select></td></tr></table>`],
  [2, 5, "essay", (a) => `<p>Erkläre in eigenen Worten, was ein Subnetz ist.</p><textarea name="q9:5_answer" rows="8" aria-label="Antwort">${a.answer ?? ""}</textarea><input type="hidden" name="q9:5_answerformat" value="1">`],
];
const answered = (s, slot) => Object.values(s.answers[slot] ?? {}).some((v) => v !== "" && v !== "0" && v !== "-1") || s.answers[slot]?.answer === "0";
const questionOf = (s, [page, slot, type, body], done = false) => ({
  slot, type, page, number: String(slot), questionnumber: String(slot), sequencecheck: s.sequence[slot], flagged: false,
  state: done || answered(s, slot) ? "complete" : "todo", stateclass: done || answered(s, slot) ? "answersaved" : "notyetanswered", status: done ? "Vollständig" : answered(s, slot) ? "Antwort gespeichert" : "Bisher nicht beantwortet",
  html: `<div id="question-9-${slot}" class="que ${type} deferredfeedback"><div class="info"><h4 class="no">Frage <span class="qno">${slot}</span></h4><div class="state">Bisher nicht beantwortet</div><div class="grade">Erreichbare Punkte: 1,00</div></div><div class="content"><div class="formulation clearfix"><h4 class="accesshide">Fragetext</h4><input type="hidden" name="q9:${slot}_:sequencecheck" value="${s.sequence[slot]}"><div class="qtext">${done ? body(s.answers[slot] ?? {}).replace(/<(input|select|textarea)/g, "<$1 disabled") : body(s.answers[slot] ?? {})}</div>${evil}</div>${done ? '<div class="outcome"><div class="feedback">Danke für die Antwort.</div></div>' : ""}</div></div>`,
});
const moodleError = (errorcode, message) => ({ exception: "moodle_exception", errorcode, message });

/** Antwort oder `undefined`, wenn die Funktion nicht zu Etappe 3 gehört. */
export function superMoodle(fn, body, state, nowMs) {
  const s = state.super, now = Math.floor(nowMs / 1000), id = (key) => Number(body.get(key));
  const fields = [];
  for (let i = 0; body.has(`data[${i}][name]`); i++) fields.push([body.get(`data[${i}][name]`), body.get(`data[${i}][value]`)]);
  if (FUNCTIONS.indexOf(fn) > 2 && s.eduDenied) return moodleError("accessexception", "Zugriff nicht möglich");
  const attempt = () => ({ id: 77, quiz: 7023, attempt: s.finished + 1, state: s.attempt.state, currentpage: s.attempt.page, timestart: s.attempt.start, preview: 0 });
  const password = () => body.get("preflightdata[0][value]") === "netz";
  const closed = moodleError("attemptalreadyclosed", "Dieser Versuch wurde bereits beendet.");
  const take = (count) => {
    for (const [name, value] of fields) {
      const [, slot, key] = /^q9:(\d)_(.+)$/.exec(name) ?? [];
      if (key === ":sequencecheck" && count && Number(value) !== s.sequence[slot]) return moodleError("submissionoutofsequencefriendlymessage", "Diese Frage wurde anderswo beantwortet.");
    }
    const changed = new Set();
    for (const [name, value] of fields) {
      const [, slot, key] = /^q9:(\d)_(.+)$/.exec(name) ?? [];
      if (!slot || key.startsWith(":") || s.answers[slot]?.[key] === value) continue;
      (s.answers[slot] ??= {})[key] = value;
      changed.add(slot);
    }
    if (count) for (const slot of changed) s.sequence[slot]++;
    return null;
  };
  switch (fn) {
    case "mod_page_get_pages_by_courses": return { pages: [{ id: 203, coursemodule: 70203, name: "Merkblatt Subnetze", content: `<h3>So teilst du ein Netz</h3><p>Ein <b>/26</b> hat 64 Adressen. <a href="https://example.org/mehr">Mehr dazu</a></p>${picture}<table border="1"><tr><th>Maske</th><th>Adressen</th></tr><tr><td>/24</td><td>256</td></tr><tr><td>/26</td><td>64</td></tr></table>${evil}` }] };
    case "mod_glossary_get_entries_by_letter": return { count: 2, entries: [{ id: 1, concept: "Router", definition: "<p>Verbindet Netze.</p>" }, { id: 2, concept: "Switch", definition: "<p>Verbindet Geräte in einem Netz.</p>" }] };
    case "mod_wiki_get_subwiki_pages": return { pages: [{ id: 1, title: "Startseite", cachedcontent: "<p>Willkommen im Wiki der 3AHIT.</p>", firstpage: true }] };
    case "mod_choice_get_choices_by_courses": return { choices: [{ id: 40, coursemodule: 70214, name: "Termin für die Wiederholung", allowmultiple: false, allowupdate: true }] };
    case "mod_choice_get_choice_options": return { options: [[1, "Montag"], [2, "Dienstag"], [3, "Mittwoch"]].map(([o, text]) => ({ id: o, text, maxanswers: 0, countanswers: 3 + (s.votes.includes(o) ? 1 : 0), checked: s.votes.includes(o), disabled: o === 2 })) };
    case "mod_choice_submit_choice_response": s.votes = [id("responses[0]")]; return { answers: [], warnings: [] };
    case "mod_choice_get_choice_results": return s.votes.length ? { options: [[1, "Montag", 4], [2, "Dienstag", 2], [3, "Mittwoch", 7]].map(([o, text, numberofuser]) => ({ id: o, text, numberofuser })) } : { options: [] };
    case "mod_feedback_get_feedback_access_information": return { canviewanalysis: false, cancomplete: true, cansubmit: true, isempty: false, isopen: true, isalreadysubmitted: false, isanonymous: true };
    case "mod_feedback_get_page_items": return { items: [{ id: 1, name: "Wie war das Tempo?", typ: "multichoice" }, { id: 2, name: "Was sollen wir ändern?", typ: "textarea" }], hasnextpage: false };
    case "core_completion_update_activity_completion_status_manually": s.ticks.set(id("cmid"), id("completed")); return { status: true, warnings: [] };

    case "mod_quiz_get_quizzes_by_courses": return { quizzes: [
      { id: 7023, coursemodule: 70211, course: 702, name: "Test: Subnetze", intro: "<p>Zum Üben vor der Schularbeit.</p>", timelimit: 600, attempts: 3, grade: 5, navmethod: "free" },
      { id: 7029, coursemodule: 70220, course: 702, name: "Drag-and-drop-Test", intro: "", timelimit: 0, attempts: 0, grade: 5, navmethod: "free" },
    ] };
    case "mod_quiz_get_quiz_access_information": return { canattempt: true, accessrules: ["Zeitbegrenzung: 10 Minuten", "Erlaubte Versuche: 3"], activerulenames: ["quizaccess_timelimit", "quizaccess_numattempts", ...(id("quizid") === 7023 ? ["quizaccess_password"] : [])], preventaccessreasons: [], warnings: [] };
    case "mod_quiz_get_quiz_required_qtypes": return { questiontypes: id("quizid") === 7023 ? ["multichoice", "shortanswer", "match", "essay"] : ["ddwtos"], warnings: [] };
    case "mod_quiz_get_user_attempts": {
      if (id("quizid") !== 7023) return { attempts: [] };
      const done = Array.from({ length: s.finished }, (_, i) => ({ id: 70 + i, attempt: i + 1, state: "finished", timestart: now - 9000, timefinish: now - 8400, sumgrades: 4 }));
      return { attempts: [...(body.get("status") === "unfinished" ? [] : done), ...(body.get("status") !== "finished" && s.attempt && s.attempt.state !== "finished" ? [attempt()] : [])] };
    }
    case "mod_quiz_get_attempt_access_information": return { isfinished: !!id("attemptid") && s.attempt?.state === "finished", ispreflightcheckrequired: true, preventnewattemptreasons: s.finished >= 3 ? ["Keine weiteren Versuche erlaubt"] : [], ...(s.attempt && { endtime: s.attempt.end }) };
    case "mod_quiz_start_attempt":
      if (!password()) return moodleError("preflightcheckfailed", "Das eingegebene Kennwort war falsch.");
      s.attempt = { state: "inprogress", start: now, end: now + 600, page: 0 };
      s.answers = {};
      return { attempt: attempt(), warnings: [] };
    case "mod_quiz_get_attempt_data": {
      if (!password()) return moodleError("preflightcheckfailed", "Das eingegebene Kennwort war falsch.");
      if (s.attempt?.state !== "inprogress") return closed;
      const page = id("page");
      s.attempt.page = page;
      return { attempt: attempt(), messages: [], nextpage: page < 2 ? page + 1 : -1, questions: QUESTIONS.filter((q) => q[0] === page).map((q) => questionOf(s, q)) };
    }
    case "mod_quiz_save_attempt": return s.attempt?.state !== "inprogress" ? closed : (take(false) ?? { status: true, warnings: [] });
    case "mod_quiz_process_attempt": {
      if (s.attempt?.state !== "inprogress") return closed;
      const error = take(true);
      if (error) return error;
      if (id("finishattempt") === 1) { s.attempt.state = "finished"; s.finished++; }
      return { state: s.attempt.state, warnings: [] };
    }
    case "mod_quiz_get_attempt_summary": return { questions: QUESTIONS.map((q) => ({ ...questionOf(s, q), html: "" })), warnings: [] };
    case "mod_quiz_get_attempt_review": return { grade: "4", attempt: attempt(), additionaldata: [{ id: "feedback", title: "Feedback", content: "<p>Gut gemacht.</p>" }], questions: QUESTIONS.map((q) => questionOf(s, q, true)) };

    case "core_calendar_get_action_events_by_timesort": return { events: [[902, "Abgabe 1", "assign", 1, 702, "Netzwerke 3AHIT"], [903, "Test: Subnetze", "quiz", 3, 702, "Netzwerke 3AHIT"], [901, "Erörterung", "assign", 6, 703, "Deutsch 3AHIT"]].map(([eid, name, modulename, days, course, fullname]) => ({ id: eid, name: `${name} ist fällig`, activityname: name, modulename, timesort: now + days * 86400, course: { id: course, fullname } })) };
    case "gradereport_overview_get_course_grades": return { grades: [{ courseid: 701, grade: "1,80", rawgrade: "1.8" }, { courseid: 702, grade: "2,10", rawgrade: "2.1" }, { courseid: 703, grade: "-", rawgrade: null }], warnings: [] };
    case "core_message_get_unread_conversations_count": return s.unreadTalks.size;
    case "core_message_get_conversations": return { conversations: [[61, 90, "Lena Beispiel"], [62, 91, "Mag. Berger"]].map(([cid, uid, fullname]) => ({ id: cid, name: "", type: 1, unreadcount: s.unreadTalks.has(cid) ? 1 : null, members: [{ id: uid, fullname }], messages: s.talks.get(cid).slice(-1).map((m) => ({ ...m, timecreated: m.timecreated < 100 ? now - 7200 * m.timecreated : m.timecreated })) })) };
    case "core_message_get_conversation_messages": return { id: id("convid"), members: [{ id: 90, fullname: "Lena Beispiel" }, { id: 91, fullname: "Mag. Berger" }], messages: [...(s.talks.get(id("convid")) ?? [])].reverse().map((m) => ({ ...m, timecreated: m.timecreated < 100 ? now - 7200 * m.timecreated : m.timecreated })) };
    case "core_message_mark_all_conversation_messages_as_read": s.unreadTalks.delete(id("conversationid")); return null;
    case "core_message_send_messages_to_conversation": {
      const message = { id: now, useridfrom: 77, text: body.get("messages[0][text]"), timecreated: now };
      s.talks.get(id("conversationid"))?.push(message);
      return [message];
    }
    default: return undefined;
  }
}

/** Antwort als `{status, body, type}` oder `undefined`. */
export function superRest(method, path, query, raw, state, now) {
  const s = state.super, json = (body, status = 200) => ({ status, body });
  if (/^(rest\/view\/v\d\/messages|public\/officehours|classreg\/(classservices|exemptions))/.test(path)) {
    if (s.untis === "html") return { status: 200, body: "<!doctype html><title>Login</title>", type: "text/html" };
    if (s.untis === "denied") return json({}, 403);
  }
  if (path === "rest/view/v1/messages/permissions") return json({ recipientOptions: ["TEACHER"], allowRequestReadConfirmation: false, showDraftsTab: false, showSentTab: true, maxFileSize: 5242880, maxFileCount: 2 });
  if (path === "rest/view/v1/messages/status") return json({ unreadMessagesCount: [501, 503].filter((id) => !state.read.has(id)).length });
  if (path === "rest/view/v1/messages/recipients/static/persons") return json([{ type: "TEACHER", persons: [[1, "Berger", ["Deutsch"]], [2, "Huber", ["Englisch", "Geschichte"]], [3, "Langer", ["Mathematik"]], [5, "Winkler", ["Sport"]]].map(([userId, displayName, tags]) => ({ userId, displayName, className: "", tags })) }]);
  if (path === "rest/view/v1/messages/sent") return json({ sentMessages: s.sent });
  const confirm = /^rest\/view\/v1\/messages\/(\d+)\/read-confirmation$/.exec(path);
  if (confirm && method === "POST") { s.confirmed.add(Number(confirm[1])); return { status: 204, body: "" }; }
  if (/^rest\/view\/v1\/messages\/[\w-]+\/attachmentstorageurl$/.test(path)) return json({ downloadUrl: "https://speicher.example/datei?sig=1", additionalHeaders: [{ key: "x-demo", value: "1" }] });
  if (path === "rest/view/v2/messages/users" && method === "POST") {
    const request = /name="request"[\s\S]*?\r\n\r\n([\s\S]*?)\r\n--/.exec(raw);
    if (!request) return json({}, 400);
    const message = JSON.parse(request[1]), names = [...raw.matchAll(/name="attachments"; filename="([^"]*)"/g)].map((m) => m[1]);
    s.multipart = { message, names };
    s.sent.push({ id: 600 + s.sent.length, subject: message.subject, contentPreview: message.content, sentDateTime: now, recipientPersons: message.recipientUserIds.map((id) => ({ displayName: { 1: "Berger", 2: "Huber", 3: "Langer", 5: "Winkler" }[id] })), hasAttachments: names.length > 0 });
    return json({}, 201);
  }
  const reply = /^rest\/view\/v2\/messages\/(\d+)\/reply$/.exec(path);
  if (reply && method === "POST") {
    const id = Number(reply[1]), body = JSON.parse(raw);
    s.replies.set(id, [...(s.replies.get(id) ?? []), { id: 700 + s.sent.length, sender: { displayName: "Max Beispiel" }, content: body.content, sentDateTime: now }]);
    return json({});
  }
  if (path === "public/officehours/classes") return json({ data: [{ id: 1, label: "3AHIT" }, { id: 2, label: "3BHIT" }, { id: 3, label: "4AHIT" }] });
  if (path === "public/officehours/hours") return json({ data: Number(query.get("klasseId")) === 3 ? [] : [
    { teacherName: "Berger", dayName: "Dienstag", startTime: 955, endTime: 1045, room: "112", email: "" },
    { displayNameTeacher: "Huber", startDateTime: `${query.get("date").replace(/(\d{4})(\d{2})(\d{2})/, "$1-$2-$3")}T10:45`, endDateTime: "2026-12-16T11:35", displayNameRooms: "201", email: "huber@school.example" },
    { unbekannt: 1 },
  ] });
  if (path === "classreg/classservices") return json({ data: { classServices: [{ id: 1, name: "Tafeldienst", startDate: Number(query.get("startDate")), endDate: Number(query.get("startDate")) + 4, text: "Max und Lena" }] } });
  if (path === "classreg/exemptions") return json({ data: { exemptions: [] } });
  if (path === "classreg/classregevents") return json({ data: { classRegEvents: [] } });
  return undefined;
}
