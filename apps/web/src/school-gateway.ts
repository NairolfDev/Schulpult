import { validAbsenceReport } from "../../../libs/ui/src/absence-validation.ts";
import { MAX_MATERIAL_BYTES } from "../../../libs/ui/src/edu-files.ts";
import { courseProgress, postAttachment, stripPostUrls } from "../../../libs/ui/src/edu-extras.ts";
import { allowed, calls, type CallKind, type CallParams } from "../../../libs/ui/src/calls.ts";
import { attachmentTarget, ATTACHMENT_ID } from "../../../libs/ui/src/untis-extras.ts";
import { lessonInfoFrom, lessonRange } from "../../../libs/ui/src/lesson-info.ts";
import { schoolProfileId } from "../../../libs/ui/src/profile-sync.ts";
import { limiter } from "../../../libs/ui/src/school-cache.ts";
import { parseSchools } from "../../../libs/ui/src/shell-model.ts";
import type {
  SchoolHit,
  AbsenceReport,
  Lesson,
  LessonEntity,
  LessonInfo,
  CourseSection,
  EduDetail,
  EduFileAdd,
  EduForumPost,
  EduMaterial,
  EduSite,
  MasterData,
  MasterEntity,
  MessageDetail,
  PlannerData,
  SchoolGateway,
  SchoolItem,
  SchoolSummary,
  TimegridSlot,
  UntisLogin,
} from "@schulpult/ui";

type Fields = Record<string, unknown>;
type Request = typeof fetch;
type ErrorKind = CallKind;

interface Session {
  base: string;
  school: string;
  personId: number;
  personType: number;
  classId: number;
  cookie: string;
  bearer?: string;
  /** Laufende Erneuerung, damit gleichzeitige Anfragen nur einen neuen Token holen. */
  renewal?: Promise<void>;
  profileId: string;
}

export class SchoolRequestError extends Error {
  readonly kind: ErrorKind;

  /** Fehlercode und Hinweis von Moodle. */
  readonly code: string;
  readonly detail: string;

  constructor(kind: ErrorKind, code = "", detail = "") {
    super(kind);
    this.kind = kind;
    this.code = code;
    this.detail = detail;
  }
}

const EDUVIDUAL = "https://www.eduvidual.at";
const TIMETABLE_FIELDS = ["id", "name", "longname"];

export class BrowserSchoolGateway implements SchoolGateway {
  private session?: Session;
  private eduToken?: string;
  private eduUserId = 0;
  private eduFunctions: string[] = [];
  private eduProfile?: string;
  /** Rohe Kursinhalte dieses Laufs: nur für Dateiadressen, nie gespeichert. */
  private readonly eduRaw = new Map<number, unknown>();
  /** Höchstens vier Anfragen gleichzeitig, egal wer sie stellt. */
  private readonly limit = limiter();
  private eduWriting = false;
  private operations = new AbortController();
  private requestId = 0;
  private readonly request: Request;

  constructor(request: Request = globalThis.fetch.bind(globalThis)) {
    this.request = request;
  }

  async searchSchools(query: string): Promise<SchoolHit[]> {
    const search = query.trim();
    if (search.length < 3) return [];
    const response = await this.send(
      "/untis/mobile.webuntis.com/ms/schoolquery2",
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ id: "schulpult", method: "searchSchool", params: [{ search }], jsonrpc: "2.0" }),
      },
    );
    return parseSchools(await response.json());
  }

  async connect(login: UntisLogin): Promise<void> {
    this.session = undefined;
    this.renewOperations();
    const operation = this.operations.signal;
    const base = `/untis/${schoolHost(login.server)}/WebUntis`;
    const school = login.school.trim();
    const user = login.username.trim();
    if (!school || !user || !login.password) {
      throw new SchoolRequestError("input");
    }
    const response = await this.send(
      `${base}/jsonrpc.do?${new URLSearchParams({ school })}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(
          this.rpcBody("authenticate", {
            user,
            password: login.password,
            client: "Schulpult",
          }),
        ),
      },
      operation,
    );
    const result = record(await this.rpcResult(response));
    const cookies = readCookies(response.headers.get("x-untis-set-cookie"));
    const sessionId = string(result["sessionId"]);
    if (!cookies.has("JSESSIONID") && sessionId) {
      cookies.set("JSESSIONID", sessionId);
    }
    if (!cookies.has("JSESSIONID")) {
      throw new SchoolRequestError("auth");
    }
    const session = {
      base,
      school,
      personId: integer(result["personId"]),
      personType: integer(result["personType"]) || 5,
      classId: integer(result["klasseId"]),
      cookie: [...cookies].map(([key, value]) => `${key}=${value}`).join("; "),
      profileId: await schoolProfileId(
        login.server,
        login.school,
        login.username,
      ),
    } satisfies Session;
    let bearer: string | undefined;
    try {
      const token = await this.send(
        `${base}/api/token/new`,
        {
          headers: this.sessionHeaders(session),
        },
        operation,
      );
      const body = await token.text();
      bearer = readToken(body);
    } catch (error) {
      if (operation.aborted) throw error;
    }
    if (operation.aborted) throw new SchoolRequestError("auth");
    this.session = { ...session, bearer };
    // Neu angemeldet mit demselben Profil: Eduvidual bleibt verbunden, sonst nie.
    if (this.eduProfile !== session.profileId) this.clearEdu();
  }

  async disconnect(): Promise<void> {
    const previous = this.session;
    this.clear();
    if (previous) {
      await this.rpc(previous, "logout", {}).catch(() => undefined);
    }
  }

  async profileId(): Promise<string | null> {
    return this.session?.profileId ?? null;
  }

  async week(start: number, end: number): Promise<SchoolSummary> {
    const session = this.active();
    const dates = { startDate: start, endDate: end };
    const unavailable: NonNullable<SchoolSummary["unavailable"]> = [];
    const failed: NonNullable<SchoolSummary["failed"]> = [];
    const optional = async (
      module: "exams" | "homeworks",
      request: Promise<unknown>,
    ): Promise<unknown> => {
      try {
        return await request;
      } catch (error) {
        // Eine abgelaufene Sitzung betrifft alles; jeder andere Fehler nur diesen Teil, nie den Stundenplan.
        if (!(error instanceof SchoolRequestError) || error.kind === "auth") throw error;
        (error.kind === "permission" ? unavailable : failed).push(module);
        return [];
      }
    };
    const summary = await Promise.all([
      this.rpc(session, "getTimetable", {
        options: {
          element: { id: session.personId, type: session.personType },
          ...dates,
          showInfo: true,
          showSubstText: true,
          showLsText: true,
          showLsNumber: true,
          showStudentgroup: true,
          klasseFields: TIMETABLE_FIELDS,
          roomFields: TIMETABLE_FIELDS,
          subjectFields: TIMETABLE_FIELDS,
          teacherFields: TIMETABLE_FIELDS,
        },
      }),
      optional(
        "exams",
        this.rest(session, "exams", {
          ...dates,
          ...(session.personId ? { studentId: session.personId } : {}),
          klasseId: -1,
          withGrades: "true",
        }),
      ),
      optional("homeworks", this.rest(session, "homeworks/lessons", dates)),
    ]);
    return {
      lessons: timetable(summary[0]),
      exams: exams(summary[1]),
      homeworks: homeworks(summary[2]),
      unavailable,
      ...(failed.length && { failed }),
    };
  }

  async masterData(): Promise<MasterData> {
    const session = this.active();
    const safe = async (method: string): Promise<unknown> => {
      try {
        return await this.rpc(session, method, {});
      } catch (error) {
        if (error instanceof SchoolRequestError && (error.kind === "permission" || error.kind === "response"))
          return [];
        throw error;
      }
    };
    const [roomsRaw, teachersRaw, classesRaw, subjectsRaw, gridRaw] = await Promise.all([
      safe("getRooms"),
      safe("getTeachers"),
      safe("getKlassen"),
      safe("getSubjects"),
      safe("getTimegridUnits"),
    ]);
    return {
      rooms: masterEntities(roomsRaw, 4),
      teachers: masterEntities(teachersRaw, 2),
      classes: masterEntities(classesRaw, 1),
      subjects: masterEntities(subjectsRaw, 3),
      timegrid: timegridSlots(gridRaw),
    };
  }

  async timetableFor(elementType: number, elementId: number, start: number, end: number): Promise<Lesson[]> {
    const session = this.active();
    const result = await this.rpc(session, "getTimetable", {
      options: {
        element: { id: elementId, type: elementType },
        startDate: start,
        endDate: end,
        showInfo: true,
        showSubstText: true,
        showLsText: true,
        showLsNumber: true,
        showStudentgroup: true,
        klasseFields: TIMETABLE_FIELDS,
        roomFields: TIMETABLE_FIELDS,
        subjectFields: TIMETABLE_FIELDS,
        teacherFields: TIMETABLE_FIELDS,
      },
    });
    return timetable(result);
  }

  async plannerData(start: number, end: number): Promise<PlannerData> {
    const session = this.active();
    const dates = { startDate: start, endDate: end };
    // A part the school does not allow stays null; login and network errors still fail.
    const part = async (request: Promise<unknown>): Promise<unknown> => {
      try {
        return await request;
      } catch (error) {
        if (error instanceof SchoolRequestError && (error.kind === "permission" || error.kind === "response")) return null;
        throw error;
      }
    };
    const [exams, grades, classbook] = await Promise.all([
      part(
        this.rest(session, "exams", {
          ...dates,
          ...(session.personId ? { studentId: session.personId } : {}),
          klasseId: -1,
          withGrades: "true",
        }),
      ),
      part(this.rest(session, "classreg/grade/gradeList", { ...dates, personId: session.personId })),
      part(
        this.rpc(session, "getClassregEvents", dates).then((v) =>
          Array.isArray(v) ? v : this.rest(session, "classreg/events", dates),
        ),
      ),
    ]);
    return { exams, grades, classbook };
  }

  async absenceContext() {
    const session = this.active();
    const [schoolYear, timegrid, holidays] = await Promise.all(
      ["getCurrentSchoolyear", "getTimegridUnits", "getHolidays"].map(
        (method) => this.rpc(session, method, {}).catch(() => null),
      ),
    );
    return { schoolYear, timegrid, holidays };
  }

  async absences(start: number, end: number): Promise<SchoolItem[]> {
    const session = this.active();
    const result = await this.rest(session, "classreg/absences/students", {
      startDate: start,
      endDate: end,
      studentId: session.personId,
      excuseStatusId: -1,
    });
    return records(result, "absences", "items", "rows").map((item) => ({
      id: integer(item["id"]),
      title: string(item["reason"] ?? item["reasonName"]),
      date: integer(item["startDate"]),
      description: string(item["text"]),
      endDate: integer(item["endDate"]),
      startTime: integer(item["startTime"]),
      endTime: integer(item["endTime"]),
      isExcused: absenceBoolean(item["isExcused"] ?? item["excused"]),
      excuseStatus:
        typeof item["excuseStatus"] === "object" &&
        item["excuseStatus"] !== null
          ? string(
              (item["excuseStatus"] as Record<string, unknown>)["name"] ??
                (item["excuseStatus"] as Record<string, unknown>)["longname"],
            )
          : string(item["excuseStatus"]),
      deadline:
        typeof item["deadline"] === "string" ||
        typeof item["deadline"] === "number"
          ? item["deadline"]
          : null,
    }));
  }

  async reportAbsence(report: AbsenceReport): Promise<void> {
    if (!validAbsenceReport(report)) throw new SchoolRequestError("input");
    const session = this.active();
    if (!Number.isSafeInteger(session.personId) || session.personId <= 0)
      throw new SchoolRequestError("auth");
    await this.send(
      `${session.base}/api/classreg/absences/students`,
      {
        method: "POST",
        headers: {
          ...this.sessionHeaders(session),
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          studentId: session.personId,
          startDate: report.startDate,
          endDate: report.endDate,
          startTime: report.startTime,
          endTime: report.endTime,
          reason: report.reason,
          text: report.note,
        }),
      },
      this.operations.signal,
      true,
    );
  }

  async messages(): Promise<SchoolItem[]> {
    const session = this.active();
    const result = await this.rest(session, "rest/view/v1/messages");
    return messageItems(result);
  }

  /** Voller Text; der Server markiert die Nachricht dabei als gelesen. */
  async messageDetail(id: number): Promise<MessageDetail> {
    if (!Number.isSafeInteger(id) || id <= 0) throw new SchoolRequestError("input");
    const item = record(await this.rest(this.active(), `rest/view/v1/messages/${id}`));
    return {
      text: string(item["content"] ?? item["body"]),
      sender: senderName(item["sender"]),
      attachments: records(item["attachments"] ?? item["storageAttachments"])
        .map((file) => string(file["name"] ?? file["fileName"] ?? file["displayName"]))
        .filter(Boolean),
    };
  }

  async news(date: number): Promise<SchoolItem[]> {
    if (!Number.isInteger(date) || date < 20000101 || date > 29991231) throw new SchoolRequestError("input");
    const result = await this.rest(this.active(), "public/news/newsWidgetData", { date });
    return newsItems(result);
  }

  async lessonInfo(lesson: Lesson): Promise<LessonInfo | null> {
    const session = this.active();
    const { start, end } = lessonRange(lesson);
    return lessonInfoFrom(
      await this.rest(session, "rest/view/v2/calendar-entry/detail", {
        elementId: session.personId,
        elementType: session.personType || 5,
        startDateTime: start,
        endDateTime: end,
        homeworkOption: "DUE",
      }),
    );
  }

  async connectEduvidual(
    username: string,
    password: string,
  ): Promise<SchoolItem[]> {
    this.clearEdu();
    const operation = this.operations.signal;
    const tokenBody = new URLSearchParams({
      username: username.trim(),
      password,
      service: "moodle_mobile_app",
    });
    if (!username.trim() || !password) throw new SchoolRequestError("input");
    const login = await this.send(
      `${EDUVIDUAL}/login/token.php`,
      { method: "POST", body: tokenBody },
      operation,
    );
    const token = string(record(await this.json(login))["token"]);
    if (!token) throw new SchoolRequestError("auth");
    return (await this.openEdu(token, operation)).courses;
  }

  /** Der Zugang gilt nur für diese Sitzung und wird nirgends gespeichert. */
  async connectEduvidualToken(token: string): Promise<{ username: string; courses: SchoolItem[] }> {
    this.clearEdu();
    if (!/^\w+$/.test(token)) throw new SchoolRequestError("input");
    return this.openEdu(token, this.operations.signal);
  }

  private async openEdu(token: string, operation: AbortSignal): Promise<{ username: string; courses: SchoolItem[] }> {
    const info = await this.moodle(
      token,
      "core_webservice_get_site_info",
      {},
      operation,
    );
    const functions = record(info)["functions"];
    const coursesFn =
      "core_course_get_enrolled_courses_by_timeline_classification";
    if (
      Array.isArray(functions) &&
      !functions.some((item) => record(item)["name"] === coursesFn)
    ) {
      throw new SchoolRequestError("permission");
    }

    const courses = new Map<number, SchoolItem>();
    let offset = 0;
    for (let page = 0; page < 40; page += 1) {
      const result = record(
        await this.moodle(
          token,
          coursesFn,
          { classification: "inprogress", limit: 50, offset },
          operation,
        ),
      );
      if (!Array.isArray(result["courses"]))
        throw new SchoolRequestError("response");
      for (const raw of result["courses"]) {
        const course = record(raw);
        const id = integer(course["id"]);
        if (id > 0) {
          courses.set(id, {
            id,
            title: string(course["fullname"] ?? course["shortname"]),
            description: string(course["summary"]),
            ...progressField(course["progress"]),
          });
        }
      }
      const next = integer(result["nextoffset"]);
      if (!result["courses"].length || next <= offset) break;
      offset = next;
    }
    if (operation.aborted) throw new SchoolRequestError("auth");
    this.eduUserId = integer(record(info)["userid"]);
    this.eduFunctions = records(functions).map((item) => string(item["name"]));
    this.eduToken = token;
    this.eduProfile = this.session?.profileId;
    return { username: string(record(info)["username"]), courses: [...courses.values()] };
  }

  async eduSite(): Promise<EduSite> {
    if (!this.eduToken) throw new SchoolRequestError("auth");
    return { userId: this.eduUserId, functions: this.eduFunctions };
  }

  async eduRead(fn: string, params: CallParams): Promise<unknown> {
    if (!calls.eduRead.includes(fn)) throw new SchoolRequestError("input");
    const result = await this.eduCall(fn, params);
    if (fn === "core_course_get_contents" && Array.isArray(result)) this.eduRaw.set(Number(params["courseid"]), result);
    return result;
  }

  async eduSend(fn: string, params: CallParams): Promise<unknown> {
    if (!calls.eduWrite.includes(fn)) throw new SchoolRequestError("input");
    return lostAnswer(this.eduCall(fn, params));
  }

  private async eduCall(fn: string, params: CallParams): Promise<unknown> {
    if (!this.eduToken) throw new SchoolRequestError("auth");
    try {
      return await this.moodle(this.eduToken, fn, params, this.operations.signal);
    } catch (error) {
      if (!(error instanceof SchoolRequestError) || error.kind !== "response" || !error.code || ["json", "http"].includes(error.code)) throw error;
      throw new SchoolRequestError(calls.eduDenied.includes(error.code) ? "permission" : "moodle", error.code, error.detail);
    }
  }

  async eduImage(url: string): Promise<Uint8Array> {
    if (!this.eduToken) throw new SchoolRequestError("auth");
    const response = await this.send(tokenFileUrl(url, this.eduToken), { method: "GET" });
    if (/json|html/i.test(response.headers.get("content-type") ?? "") || Number(response.headers.get("content-length")) > MAX_FILE_BYTES)
      throw new SchoolRequestError("response");
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (bytes.length > MAX_FILE_BYTES) throw new SchoolRequestError("response");
    return bytes;
  }

  async untisSelf(): Promise<{ personId: number; classId: number }> {
    const { personId, classId } = this.active();
    return { personId, classId };
  }

  /** HTML statt JSON heißt: Die Schule bietet diesen Bereich nicht an. */
  async untisRead(path: string, query: CallParams = {}): Promise<unknown> {
    if (!allowed(calls.untisRead, path)) throw new SchoolRequestError("input");
    try {
      return await this.rest(this.active(), path, query);
    } catch (error) {
      throw error instanceof SchoolRequestError && error.code === "json" ? new SchoolRequestError("permission") : error;
    }
  }

  async untisSend(path: string, body: unknown, files?: EduFileAdd[]): Promise<unknown> {
    if (!allowed(calls.untisWrite, path)) throw new SchoolRequestError("input");
    const session = this.active();
    let options: RequestInit = { headers: { "Content-Type": "application/json" }, body: JSON.stringify(body ?? {}) };
    if (files) {
      const form = new FormData();
      form.append("request", new Blob([JSON.stringify(body)], { type: "application/json" }));
      for (const file of files) form.append("attachments", new Blob([Uint8Array.from(file.bytes)]), file.name);
      options = { body: form };
    }
    const response = await lostAnswer(this.restResponse(session, path, {}, { ...options, method: "POST" }));
    return response.json().catch(() => null);
  }

  async untisAttachment(id: string): Promise<Uint8Array> {
    if (!ATTACHMENT_ID.test(id)) throw new SchoolRequestError("input");
    const target = attachmentTarget(await this.rest(this.active(), `rest/view/v1/messages/${id}/attachmentstorageurl`));
    if (!target) throw new SchoolRequestError("permission");
    // Fremder Speicherdienst: `send` hängt nie Cookie oder Token an.
    const response = await this.send(target.url, { headers: target.headers });
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (bytes.length > MAX_MATERIAL_BYTES) throw new SchoolRequestError("response");
    return bytes;
  }

  async eduSessionEnded(): Promise<void> {
    this.eduToken = undefined;
  }

  async disconnectEduvidual(): Promise<void> {
    this.clearEdu();
  }

  async courseContents(id: number): Promise<CourseSection[]> {
    return (await this.eduCourse(id)).sections;
  }

  async eduCourseFiles(courseId: number): Promise<EduMaterial[]> {
    return (await this.eduCourse(courseId)).files;
  }

  /** Abschnitte und Dateien aus einem einzigen Aufruf. */
  async eduCourse(id: number): Promise<{ sections: CourseSection[]; files: EduMaterial[]; raw: unknown }> {
    const data = await this.rawCourseContents(id);
    return {
      sections: records(data).map((section) => ({
        id: integer(section["id"]),
        title: string(section["name"]),
        description: string(section["summary"]),
        modules: records(section["modules"]).map((module) => ({
          id: integer(module["id"]),
          title: string(module["name"]),
          description: string(module["description"]),
          type: string(module["modname"]),
        })),
      })),
      files: courseFileList(data),
      raw: data,
    };
  }

  async eduFile(courseId: number, moduleId: number, index: number): Promise<Uint8Array> {
    const token = this.eduToken;
    if (!token) throw new SchoolRequestError("auth");
    const file =
      courseFileUrl(this.eduRaw.get(courseId), moduleId, index) ??
      courseFileUrl(await this.rawCourseContents(courseId), moduleId, index);
    if (!file || file.size > MAX_MATERIAL_BYTES) throw new SchoolRequestError("input");
    const response = await this.send(tokenFileUrl(file.url, token), { method: "GET" }, this.operations.signal);
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (/json/i.test(response.headers.get("content-type") ?? "") && /"(?:exception|errorcode)"/.test(new TextDecoder().decode(bytes.subarray(0, 2000))))
      throw new SchoolRequestError("response");
    if (bytes.length > MAX_MATERIAL_BYTES) throw new SchoolRequestError("response");
    return bytes;
  }

  private async rawCourseContents(id: number): Promise<unknown> {
    if (!this.eduToken) throw new SchoolRequestError("auth");
    if (!Number.isSafeInteger(id) || id <= 0) throw new SchoolRequestError("input");
    const data = await this.moodle(this.eduToken, "core_course_get_contents", { courseid: id }, this.operations.signal);
    if (!Array.isArray(data)) throw new SchoolRequestError("response");
    this.eduRaw.set(id, data);
    return data;
  }

  async eduDetail(kind: EduDetail, id: number): Promise<unknown> {
    const result = await this.eduFetch(kind, id);
    if (kind === "submission") redactFileUrls(result);
    if (kind === "posts") stripPostUrls(result);
    return result;
  }

  async eduPostFile(discussionId: number, postId: number, index: number): Promise<Uint8Array> {
    const token = this.eduToken;
    if (!token) throw new SchoolRequestError("auth");
    const file = postAttachment(await this.eduFetch("posts", discussionId), postId, index);
    if (!file || file.size > MAX_MATERIAL_BYTES) throw new SchoolRequestError("input");
    const response = await this.send(tokenFileUrl(file.url, token), { method: "GET" }, this.operations.signal);
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (/json/i.test(response.headers.get("content-type") ?? "") && /"(?:exception|errorcode)"/.test(new TextDecoder().decode(bytes.subarray(0, 2000))))
      throw new SchoolRequestError("response");
    if (bytes.length > MAX_MATERIAL_BYTES) throw new SchoolRequestError("response");
    return bytes;
  }

  // Internal only: the result may still contain file URLs.
  private async eduFetch(kind: EduDetail, id: number): Promise<unknown> {
    if (!this.eduToken) throw new SchoolRequestError("auth");
    if (!Number.isSafeInteger(id) || id <= 0)
      throw new SchoolRequestError("input");
    const calls: Record<EduDetail, [string, Record<string, string | number>]> =
      {
        assignments: ["mod_assign_get_assignments", { "courseids[0]": id }],
        submission: ["mod_assign_get_submission_status", { assignid: id }],
        forums: ["mod_forum_get_forums_by_courses", { "courseids[0]": id }],
        discussions: [
          "mod_forum_get_forum_discussions",
          { forumid: id, sortorder: -1, page: 0, perpage: 50 },
        ],
        posts: ["mod_forum_get_discussion_posts", { discussionid: id }],
        quizzes: ["mod_quiz_get_quizzes_by_courses", { "courseids[0]": id }],
        attempts: ["mod_quiz_get_user_attempts", { quizid: id, status: "all" }],
        grades: [
          "gradereport_user_get_grade_items",
          { courseid: id, userid: this.eduUserId },
        ],
        calendar: ["core_calendar_get_calendar_upcoming_view", {}],
      };
    const call = calls[kind];
    if (!call || (kind === "grades" && !this.eduUserId))
      throw new SchoolRequestError("input");
    return this.moodle(this.eduToken, call[0], call[1], this.operations.signal);
  }

  async eduNotifications(): Promise<unknown> {
    if (!this.eduToken || !this.eduUserId) throw new SchoolRequestError("auth");
    return this.moodle(
      this.eduToken,
      "message_popup_get_popup_notifications",
      {
        useridto: this.eduUserId,
        limit: 50,
        offset: 0,
        newestfirst: 1,
      },
      this.operations.signal,
    );
  }

  async eduMarkRead(id: number): Promise<void> {
    if (!Number.isSafeInteger(id) || id <= 0)
      throw new SchoolRequestError("input");
    await this.eduExclusive(() =>
      this.eduConfirmedWrite(
        "core_message_mark_notification_read",
        { notificationid: id },
        "notificationid",
        id,
      ),
    );
  }

  async eduPostForum(post: EduForumPost): Promise<void> {
    const { kind, scopeId, id } = post;
    const subject = post.subject.trim();
    const message = moodleHtml(post.text);
    if (
      (kind !== "topic" && kind !== "reply") ||
      !Number.isSafeInteger(scopeId) ||
      scopeId <= 0 ||
      !Number.isSafeInteger(id) ||
      id <= 0 ||
      !subject ||
      subject.length > 255 ||
      !message ||
      post.text.length > 12000
    )
      throw new SchoolRequestError("input");
    await this.eduExclusive(async () => {
      const token = this.eduToken;
      const scope = await this.eduDetail(
        kind === "topic" ? "forums" : "posts",
        scopeId,
      );
      const allowed =
        kind === "topic"
          ? records(scope).some(
              (forum) =>
                integer(forum["id"]) === id &&
                forum["cancreatediscussions"] === true,
            )
          : records(record(scope)["posts"]).some(
              (row) =>
                integer(row["id"]) === id &&
                row["isdeleted"] !== true &&
                record(row["capabilities"])["reply"] === true,
            );
      if (!allowed || token !== this.eduToken)
        throw new SchoolRequestError("permission");
      const parameters = { subject, message, messageformat: 1 };
      if (kind === "topic") {
        await this.eduConfirmedWrite(
          "mod_forum_add_discussion",
          { ...parameters, forumid: id },
          "discussionid",
        );
      } else {
        await this.eduConfirmedWrite(
          "mod_forum_add_discussion_post",
          { ...parameters, postid: id },
          "postid",
        );
      }
    });
  }

  private async eduConfirmedWrite(
    fn: string,
    params: Record<string, string | number>,
    key: string,
    expectedId?: number,
  ): Promise<void> {
    if (!this.eduToken) throw new SchoolRequestError("auth");
    try {
      const result = record(
        await this.moodle(this.eduToken, fn, params, this.operations.signal),
      );
      const id = integer(result[key]);
      if (
        id > 0 &&
        (expectedId === undefined || id === expectedId) &&
        (!Array.isArray(result["warnings"]) || result["warnings"].length === 0)
      )
        return;
    } catch {
      // The response can be lost after Moodle has accepted the request.
    }
    throw new Error("uncertain");
  }

  private async eduWriteContext(courseId: number, assignmentId: number) {
    if (
      !Number.isSafeInteger(courseId) ||
      courseId <= 0 ||
      !Number.isSafeInteger(assignmentId) ||
      assignmentId <= 0
    )
      throw new SchoolRequestError("input");
    const [assignments, status] = await Promise.all([
      this.eduDetail("assignments", courseId),
      this.eduDetail("submission", assignmentId),
    ]);
    const course = records(record(assignments)["courses"]).find(
      (c) => integer(c["id"]) === courseId,
    );
    const assignment = records(course?.["assignments"]).find(
      (a) => integer(a["id"]) === assignmentId,
    );
    const last = record(record(status)["lastattempt"]);
    if (
      !assignment ||
      !Object.hasOwn(assignment, "submissiondrafts") ||
      !Object.hasOwn(assignment, "requiresubmissionstatement")
    )
      throw new SchoolRequestError("permission");
    return { assignment, last };
  }
  async eduSaveDraft(
    courseId: number,
    assignmentId: number,
    text: string,
  ): Promise<void> {
    return this.eduExclusive(() =>
      this.saveEduDraft(courseId, assignmentId, text),
    );
  }
  async eduAddFirstFile(courseId: number, assignmentId: number, name: string, bytes: number[]): Promise<void> {
    return this.eduExclusive(() => this.addFirstFile(courseId, assignmentId, name, bytes));
  }
  private async addFirstFile(courseId: number, assignmentId: number, name: string, bytes: number[]): Promise<void> {
    if (!name || name === "." || name === ".." || new TextEncoder().encode(name).length > 255 || /[\x00-\x1f\x7f/\\]/.test(name) || !Array.isArray(bytes) || !bytes.length || bytes.length > 5 * 1024 * 1024 || bytes.some((b) => !Number.isInteger(b) || b < 0 || b > 255))
      throw new SchoolRequestError("input");
    const token = this.eduToken;
    if (!token) throw new SchoolRequestError("auth");
    const before = await this.eduWriteContext(courseId, assignmentId);
    if (this.eduToken !== token || !fileEditAllowed(before.assignment, before.last)) throw new SchoolRequestError("permission");
    const form = new FormData();
    form.set("token", token);
    form.set("filearea", "draft");
    form.set("itemid", "0");
    form.append("file", new Blob([new Uint8Array(bytes)]), name);
    let itemId: number;
    try {
      const response = await this.send(`${EDUVIDUAL}/webservice/upload.php`, { method: "POST", body: form }, this.operations.signal);
      const result = await this.json(response);
      const item = Array.isArray(result) && result.length === 1 ? record(result[0]) : {};
      itemId = integer(item["itemid"]);
      if (itemId <= 0 || item["component"] !== "user" || item["filearea"] !== "draft" || item["filename"] !== name) throw new Error("upload");
    } catch { throw new Error("uncertain"); }
    const fresh = await this.eduWriteContext(courseId, assignmentId);
    if (this.eduToken !== token || !fileEditAllowed(fresh.assignment, fresh.last)) throw new SchoolRequestError("permission");
    await this.eduWrite("mod_assign_save_submission", { assignmentid: assignmentId, "plugindata[files_filemanager]": itemId });
    try {
      if (this.eduToken !== token) throw new Error("account");
      const status = record(await this.eduDetail("submission", assignmentId));
      if (this.eduToken !== token) throw new Error("account");
      const files = submissionFiles(record(status["lastattempt"]));
      if (!files || files.length !== 1 || files[0]["filename"] !== name || integer(files[0]["filesize"]) !== bytes.length) throw new Error("unconfirmed");
    } catch { throw new Error("uncertain"); }
  }
  async eduSetFiles(courseId: number, assignmentId: number, keep: string[], added: EduFileAdd[]): Promise<void> {
    return this.eduExclusive(() => this.setFiles(courseId, assignmentId, keep, added));
  }
  /** Uploads files into a new draft area and returns its id; failures are uncertain. */
  private async uploadDraft(token: string, files: [string, Uint8Array][]): Promise<number> {
    const form = new FormData();
    form.set("token", token);
    form.set("filearea", "draft");
    form.set("itemid", "0");
    files.forEach(([name, bytes], i) => form.append(`file_${i + 1}`, new Blob([bytes as BlobPart]), name));
    let itemId: number;
    try {
      const response = await this.send(`${EDUVIDUAL}/webservice/upload.php`, { method: "POST", body: form }, this.operations.signal);
      const result = await this.json(response);
      const items = Array.isArray(result) ? result.map(record) : [];
      itemId = integer(items[0]?.["itemid"]);
      if (
        itemId <= 0 ||
        items.length !== files.length ||
        !items.every((item, i) => integer(item["itemid"]) === itemId && item["component"] === "user" && item["filearea"] === "draft" && item["filename"] === files[i][0])
      )
        throw new Error("upload");
    } catch { throw new Error("uncertain"); }
    return itemId;
  }
  async eduClearFiles(courseId: number, assignmentId: number): Promise<void> {
    return this.eduExclusive(() => this.clearFiles(courseId, assignmentId));
  }
  // Removes every file of the draft. Moodle needs a draft area id for that, so
  // a placeholder is uploaded and deleted from the draft again before saving.
  // This never submits for grading.
  private async clearFiles(courseId: number, assignmentId: number): Promise<void> {
    const token = this.eduToken;
    if (!token) throw new SchoolRequestError("auth");
    const before = await this.eduWriteContext(courseId, assignmentId);
    if (!fileSetAllowed(before.assignment, before.last)) throw new SchoolRequestError("permission");
    const current = submissionFiles(record(record(await this.eduFetch("submission", assignmentId))["lastattempt"]));
    if (!current?.length) throw new SchoolRequestError("input");
    const itemId = await this.uploadDraft(token, [["leer.txt", new Uint8Array([32])]]);
    await this.eduWrite("core_files_delete_draft_files", { draftitemid: itemId, "files[0][filepath]": "/", "files[0][filename]": "leer.txt" });
    const fresh = await this.eduWriteContext(courseId, assignmentId);
    if (this.eduToken !== token || !fileSetAllowed(fresh.assignment, fresh.last) || !sameFiles(submissionFiles(fresh.last), current))
      throw new SchoolRequestError("permission");
    await this.eduWrite("mod_assign_save_submission", { assignmentid: assignmentId, "plugindata[files_filemanager]": itemId });
    try {
      if (this.eduToken !== token) throw new Error("account");
      const status = record(await this.eduDetail("submission", assignmentId));
      if (this.eduToken !== token || submissionFiles(record(status["lastattempt"]))?.length !== 0) throw new Error("unconfirmed");
    } catch { throw new Error("uncertain"); }
  }
  // Moodle replaces the whole file list on save, so kept files are downloaded
  // and uploaded again together with the new ones. Nothing is written until
  // every kept file was read. This never submits for grading.
  private async setFiles(courseId: number, assignmentId: number, keep: string[], added: EduFileAdd[]): Promise<void> {
    if (!Array.isArray(keep) || !Array.isArray(added)) throw new SchoolRequestError("input");
    const names = [...keep, ...added.map((f) => f?.name)];
    if (
      !names.length ||
      names.length > MAX_SUBMISSION_FILES ||
      new Set(names).size !== names.length ||
      !names.every(validFileName) ||
      !added.every((f) => validFileBytes(f.bytes))
    )
      throw new SchoolRequestError("input");
    const token = this.eduToken;
    if (!token) throw new SchoolRequestError("auth");
    const before = await this.eduWriteContext(courseId, assignmentId);
    const limits = fileLimits(before.assignment);
    if (this.eduToken !== token || !fileSetAllowed(before.assignment, before.last) || names.length > limits.count)
      throw new SchoolRequestError("permission");
    const current = submissionFiles(record(record(await this.eduFetch("submission", assignmentId))["lastattempt"]));
    const files: [string, Uint8Array][] = [];
    for (const name of keep) {
      const file = current?.find((f) => f["filename"] === name);
      if (!file || typeof file["fileurl"] !== "string") throw new SchoolRequestError("permission");
      files.push([name, await this.downloadSubmissionFile(file["fileurl"], token, integer(file["filesize"]))]);
    }
    for (const f of added) files.push([f.name, new Uint8Array(f.bytes)]);
    if (files.some(([, b]) => b.length > limits.bytes)) throw new SchoolRequestError("input");
    const itemId = await this.uploadDraft(token, files);
    const fresh = await this.eduWriteContext(courseId, assignmentId);
    if (this.eduToken !== token || !fileSetAllowed(fresh.assignment, fresh.last) || !sameFiles(submissionFiles(fresh.last), current))
      throw new SchoolRequestError("permission");
    await this.eduWrite("mod_assign_save_submission", { assignmentid: assignmentId, "plugindata[files_filemanager]": itemId });
    try {
      if (this.eduToken !== token) throw new Error("account");
      const status = record(await this.eduDetail("submission", assignmentId));
      if (this.eduToken !== token) throw new Error("account");
      const result = submissionFiles(record(status["lastattempt"]));
      const want = files.map(([name, bytes]) => `${name}\n${bytes.length}`).sort();
      const got = (result ?? []).map((f) => `${f["filename"]}\n${integer(f["filesize"])}`).sort();
      if (!result || want.length !== got.length || want.some((x, i) => x !== got[i])) throw new Error("unconfirmed");
    } catch { throw new Error("uncertain"); }
  }
  private async downloadSubmissionFile(url: string, token: string, size: number): Promise<Uint8Array> {
    const response = await this.send(tokenFileUrl(url, token), { method: "GET" }, this.operations.signal);
    if (/json|html/i.test(response.headers.get("content-type") ?? "")) throw new SchoolRequestError("response");
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (!bytes.length || bytes.length > MAX_FILE_BYTES || bytes.length !== size) throw new SchoolRequestError("response");
    return bytes;
  }
  private async saveEduDraft(
    courseId: number,
    assignmentId: number,
    text: string,
  ): Promise<void> {
    const { assignment, last } = await this.eduWriteContext(
      courseId,
      assignmentId,
    );
    const textEnabled = records(assignment["configs"]).some(
      (c) =>
        c["subtype"] === "assignsubmission" &&
        c["plugin"] === "onlinetext" &&
        c["name"] === "enabled" &&
        String(c["value"]) === "1",
    );
    if (
      integer(assignment["submissiondrafts"]) !== 1 ||
      last["canedit"] !== true ||
      !textEnabled
    )
      throw new SchoolRequestError("permission");
    await this.eduWrite("mod_assign_save_submission", {
      assignmentid: assignmentId,
      "plugindata[onlinetext_editor][text]": moodleHtml(text),
      "plugindata[onlinetext_editor][format]": 1,
      "plugindata[onlinetext_editor][itemid]": 0,
    });
  }
  async eduSubmit(
    courseId: number,
    assignmentId: number,
    expectedStatement: string | null,
  ): Promise<void> {
    return this.eduExclusive(() =>
      this.submitEduDraft(courseId, assignmentId, expectedStatement),
    );
  }
  private async submitEduDraft(
    courseId: number,
    assignmentId: number,
    expectedStatement: string | null,
  ): Promise<void> {
    const { assignment, last } = await this.eduWriteContext(
      courseId,
      assignmentId,
    );
    const requirement = assignment["requiresubmissionstatement"];
    const requiresStatement = requirement === 1 || requirement === "1";
    const currentStatement = assignment["submissionstatement"];
    const statementMatches = requiresStatement
      ? typeof currentStatement === "string" &&
        currentStatement.trim() !== "" &&
        currentStatement === expectedStatement
      : (requirement === 0 || requirement === "0") && expectedStatement === null;
    if (
      integer(assignment["submissiondrafts"]) !== 1 ||
      last["cansubmit"] !== true ||
      !statementMatches
    )
      throw new SchoolRequestError("permission");
    await this.eduWrite("mod_assign_submit_for_grading", {
      assignmentid: assignmentId,
      acceptsubmissionstatement: requiresStatement ? 1 : 0,
    });
    try {
      const status = record(await this.eduDetail("submission", assignmentId));
      const attempt = record(status["lastattempt"]);
      if (
        record(attempt["submission"] ?? attempt["teamsubmission"])["status"] !==
        "submitted"
      )
        throw new Error("unconfirmed");
    } catch {
      throw new Error("uncertain");
    }
  }
  private async eduExclusive(work: () => Promise<void>): Promise<void> {
    if (this.eduWriting) throw new SchoolRequestError("permission");
    this.eduWriting = true;
    try {
      await work();
    } finally {
      this.eduWriting = false;
    }
  }
  private async eduWrite(
    fn: string,
    params: Record<string, string | number>,
  ): Promise<void> {
    if (!this.eduToken) throw new SchoolRequestError("auth");
    try {
      const result = await this.moodle(
        this.eduToken,
        fn,
        params,
        this.operations.signal,
      );
      const warnings = Array.isArray(result)
        ? result
        : record(result)["warnings"];
      if (!Array.isArray(warnings) || warnings.length)
        throw new Error("unconfirmed");
    } catch {
      throw new Error("uncertain");
    }
  }

  private clear(): void {
    this.clearEdu();
    this.renewOperations();
    this.session = undefined;
  }

  private clearEdu(): void {
    this.eduToken = this.eduProfile = undefined;
    this.eduUserId = 0;
    this.eduFunctions = [];
    this.eduRaw.clear();
  }

  private renewOperations(): void {
    this.operations.abort();
    this.operations = new AbortController();
  }

  private active(): Session {
    if (!this.session) throw new SchoolRequestError("auth");
    return this.session;
  }

  private rpcBody(method: string, params: Fields): Fields {
    return { jsonrpc: "2.0", id: String(++this.requestId), method, params };
  }

  private sessionHeaders(session: Session): Record<string, string> {
    return {
      "X-Untis-Cookie": session.cookie,
      ...(session.bearer ? { Authorization: `Bearer ${session.bearer}` } : {}),
    };
  }

  private async rpcResult(response: Response): Promise<unknown> {
    const body = record(await this.json(response));
    if (body["error"] != null) {
      const code = integer(record(body["error"])["code"]);
      throw new SchoolRequestError(
        code === -8509
          ? "permission"
          : code === -8520 || code === -8504
            ? "auth"
            : "response",
      );
    }
    return body["result"];
  }

  private async rpc(
    session: Session,
    method: string,
    params: Fields,
  ): Promise<unknown> {
    const response = await this.send(
      `${session.base}/jsonrpc.do?${new URLSearchParams({ school: session.school })}`,
      {
        method: "POST",
        headers: {
          ...this.sessionHeaders(session),
          "Content-Type": "application/json",
        },
        body: JSON.stringify(this.rpcBody(method, params)),
      },
    );
    return this.rpcResult(response);
  }

  private async rest(session: Session, path: string, query: CallParams = {}): Promise<unknown> {
    return this.json(await this.restResponse(session, path, query));
  }

  private async restResponse(session: Session, path: string, query: CallParams, options: RequestInit = {}): Promise<Response> {
    const params = new URLSearchParams(
      Object.entries(query).map(([key, value]) => [key, String(value)]),
    );
    const url = `${session.base}/api/${path}${params.size ? `?${params}` : ""}`;
    const load = () => this.send(url, { ...options, headers: { ...this.sessionHeaders(session), ...(options.headers as Record<string, string>) } });
    const used = session.bearer;
    let response: Response;
    try {
      response = await load();
    } catch (error) {
      if (!isAuth(error) || this.session !== session) throw error;
      await this.renewBearer(session, used);
      response = await load().catch((again) => {
        // Mit frischem Token abgelehnt: dieser Bereich ist gesperrt, die Sitzung lebt.
        throw isAuth(again) && this.session === session ? new SchoolRequestError("permission") : again;
      });
    }
    return response;
  }

  /** Der Token läuft nach einigen Minuten ab, das Cookie lebt länger: einmal für alle wartenden Anfragen erneuern. */
  private renewBearer(session: Session, used: string | undefined): Promise<void> {
    if (session.bearer !== used) return Promise.resolve();
    return (session.renewal ??= (async () => {
      const token = await this.send(`${session.base}/api/token/new`, { headers: { "X-Untis-Cookie": session.cookie } })
        .then((response) => response.text())
        .then(readToken)
        .catch((error) => {
          if (isAuth(error) || (error as SchoolRequestError).kind === "permission") return undefined;
          throw error;
        });
      // Ohne Token entscheidet JSON-RPC, ob die Sitzung noch gilt.
      if (token) session.bearer = token;
      else await this.rpc(session, "getCurrentSchoolyear", {});
    })().finally(() => (session.renewal = undefined)));
  }

  private async moodle(
    token: string,
    functionName: string,
    params: Record<string, string | number>,
    signal: AbortSignal,
  ): Promise<unknown> {
    const body = new URLSearchParams({
      wstoken: token,
      wsfunction: functionName,
      moodlewsrestformat: "json",
    });
    for (const [key, value] of Object.entries(params))
      body.set(key, String(value));
    const response = await this.send(
      `${EDUVIDUAL}/webservice/rest/server.php`,
      { method: "POST", body },
      signal,
    );
    const result = await this.json(response);
    const error = record(result)["errorcode"];
    if (error || record(result)["exception"])
      throw new SchoolRequestError(
        error === "invalidtoken" ? "auth" : "response",
        string(error) || "exception",
        string(record(result)["message"]),
      );
    return result;
  }

  private async json(response: Response): Promise<unknown> {
    try {
      return await response.json();
    } catch {
      throw new SchoolRequestError("response", "json");
    }
  }

  private async send(
    url: string,
    options: RequestInit,
    signal = this.operations.signal,
    allow405AsPermission = false,
  ): Promise<Response> {
    let response: Response;
    try {
      const headers = new Headers(options.headers);
      headers.set("Accept", "application/json");
      response = await this.limit(() =>
        this.request(url, {
          ...options,
          headers,
          cache: "no-store",
          credentials: "omit",
          redirect: "error",
          referrerPolicy: "no-referrer",
          signal: AbortSignal.any([signal, AbortSignal.timeout(27_000)]),
        }),
      );
    } catch {
      throw new SchoolRequestError(signal.aborted ? "auth" : "network");
    }
    if (response.status === 401) throw new SchoolRequestError("auth");
    if (
      response.status === 403 ||
      response.status === 404 ||
      (allow405AsPermission && response.status === 405)
    )
      throw new SchoolRequestError("permission");
    if (!response.ok)
      throw new SchoolRequestError(
        response.status >= 500 ? "network" : "response",
        "http",
      );
    return response;
  }
}

/** Schreiben ohne klare Antwort: Es kann angekommen sein, deshalb nie still wiederholen. */
const lostAnswer = <T>(work: Promise<T>): Promise<T> =>
  work.catch((error) => {
    const lost = !(error instanceof SchoolRequestError) || error.kind === "network" || (error.kind === "response" && error.code !== "http");
    throw lost ? new SchoolRequestError("uncertain") : error.kind === "response" ? new SchoolRequestError("moodle", error.code) : error;
  });
const isAuth = (error: unknown): boolean => error instanceof SchoolRequestError && error.kind === "auth";

const senderName = (value: unknown): string => {
  const sender = record(value);
  return string(typeof value === "string" ? value : (sender["displayName"] ?? sender["name"])).trim();
};
/** Posteingang samt der Nachrichten, die eine Lesebestätigung verlangen; diese stehen in einem eigenen Feld. */
export function messageItems(result: unknown): SchoolItem[] {
  const confirm = records(record(record(result)["data"] ?? result)["readConfirmationMessages"]);
  const all = new Map<number, SchoolItem>();
  for (const item of [...records(result, "incomingMessages", "messages", "items", "rows"), ...confirm]) {
    const id = integer(item["id"]), sender = senderName(item["sender"]);
    if (all.has(id)) continue;
    all.set(id, {
      id,
      title: string(item["subject"]),
      date: string(item["sentDateTime"]),
      description: string(item["content"] ?? item["body"] ?? item["contentPreview"]),
      ...(sender && { sender }),
      ...readFlag(item["isMessageRead"] ?? item["isRead"]),
    });
  }
  const items = [...all.values()];
  return confirm.length ? items.sort((a, b) => String(b.date).localeCompare(String(a.date))) : items;
}

const MAX_FILE_BYTES = 5 * 1024 * 1024;
const MAX_SUBMISSION_FILES = 20;
function validFileName(name: unknown): name is string {
  return typeof name === "string" && !!name && name !== "." && name !== ".." && new TextEncoder().encode(name).length <= 255 && !/[\x00-\x1f\x7f/\\]/.test(name);
}
function validFileBytes(bytes: unknown): boolean {
  return Array.isArray(bytes) && bytes.length > 0 && bytes.length <= MAX_FILE_BYTES && bytes.every((b) => Number.isInteger(b) && b >= 0 && b <= 255);
}
/** Limits from the assignment's file plugin config; Moodle allows 20 files by default. */
export function fileLimits(assignment: Fields): { count: number; bytes: number } {
  const value = (name: string) =>
    integer(records(assignment["configs"]).find((c) => c["subtype"] === "assignsubmission" && c["plugin"] === "file" && c["name"] === name)?.["value"]);
  const count = value("maxfilesubmissions"), bytes = value("maxsubmissionsizebytes");
  return {
    count: count > 0 ? Math.min(count, MAX_SUBMISSION_FILES) : MAX_SUBMISSION_FILES,
    bytes: bytes > 0 ? Math.min(bytes, MAX_FILE_BYTES) : MAX_FILE_BYTES,
  };
}
function fileSetAllowed(assignment: Fields, last: Fields): boolean {
  const enabled = records(assignment["configs"]).some((c) => c["subtype"] === "assignsubmission" && c["plugin"] === "file" && c["name"] === "enabled" && String(c["value"]) === "1");
  return integer(assignment["submissiondrafts"]) === 1 && enabled && last["canedit"] === true && submissionFiles(last) !== null;
}
function sameFiles(a: Fields[] | null, b: Fields[] | null): boolean {
  const key = (files: Fields[] | null) => (files ?? []).map((f) => `${f["filename"]}\n${integer(f["filesize"])}`).sort().join("\0");
  return a !== null && b !== null && key(a) === key(b);
}
function moduleFiles(data: unknown, moduleId?: number): { moduleId: number; files: Fields[] }[] {
  const out: { moduleId: number; files: Fields[] }[] = [];
  for (const section of records(data))
    for (const module of records(section["modules"])) {
      const id = integer(module["id"]);
      if (moduleId !== undefined && id !== moduleId) continue;
      const files = records(module["contents"]).filter((c) => c["type"] === "file" && string(c["filename"]) && typeof c["fileurl"] === "string");
      if (files.length) out.push({ moduleId: id, files });
    }
  return out;
}
/** File entries of all modules; only display metadata, never URLs. */
export function courseFileList(data: unknown): EduMaterial[] {
  return moduleFiles(data).flatMap(({ moduleId, files }) =>
    files.map((f, index) => ({ moduleId, index, name: string(f["filename"]), size: integer(f["filesize"]), mime: string(f["mimetype"]) })),
  );
}
export function courseFileUrl(data: unknown, moduleId: number, index: number): { url: string; size: number } | undefined {
  const f = moduleFiles(data, moduleId)[0]?.files[index];
  return f ? { url: String(f["fileurl"]), size: integer(f["filesize"]) } : undefined;
}
/** The Moodle token may only travel to the Eduvidual host over HTTPS. */
export function tokenFileUrl(input: string, token: string): string {
  let url: URL;
  try { url = new URL(input); } catch { throw new SchoolRequestError("permission"); }
  const bare = (host: string) => host.toLowerCase().replace(/^www\./, "");
  if (url.protocol !== "https:" || bare(url.hostname) !== bare(new URL(EDUVIDUAL).hostname) || url.username || url.password || url.port || !url.pathname.includes("/pluginfile.php"))
    throw new SchoolRequestError("permission");
  if (!url.pathname.includes("/webservice/pluginfile.php")) url.pathname = url.pathname.replace("/pluginfile.php", "/webservice/pluginfile.php");
  url.searchParams.delete("token");
  url.searchParams.append("token", token);
  url.hash = "";
  return url.toString();
}
function submissionFiles(last: Fields): Fields[] | null {
  const submission = record(last["submission"] ?? last["teamsubmission"]);
  const plugin = records(submission["plugins"]).find((p) => p["type"] === "file");
  const area = records(plugin?.["fileareas"]).find((a) => a["area"] === "submission_files");
  return Array.isArray(area?.["files"]) ? records(area["files"]) : null;
}
function fileEditAllowed(assignment: Fields, last: Fields): boolean {
  const enabled = records(assignment["configs"]).some((c) => c["subtype"] === "assignsubmission" && c["plugin"] === "file" && c["name"] === "enabled" && String(c["value"]) === "1");
  const files = submissionFiles(last);
  return integer(assignment["submissiondrafts"]) === 1 && enabled && last["canedit"] === true && files !== null && files.length === 0;
}
/** Items of the news answer; entries without subject and text are dropped. */
export function newsItems(value: unknown): SchoolItem[] {
  return records(value, "messagesOfDay", "messages", "items").flatMap((item, index) => {
    const title = string(item["subject"]).trim(), description = string(item["text"]).trim();
    return title || description ? [{ id: index, title, description }] : [];
  });
}
function progressField(value: unknown): { progress?: number } {
  const progress = courseProgress(value);
  return progress === undefined ? {} : { progress };
}
function redactFileUrls(value: unknown): void {
  if (Array.isArray(value)) { value.forEach(redactFileUrls); return; }
  if (value && typeof value === "object") {
    const object = value as Fields;
    delete object["fileurl"];
    Object.values(object).forEach(redactFileUrls);
  }
}
function moodleHtml(text: string): string {
  return text
    .trim()
    .split(/\r?\n/)
    .map((line) =>
      line
        .replaceAll("&", "&amp;")
        .replaceAll("<", "&lt;")
        .replaceAll(">", "&gt;"),
    )
    .join("<br>");
}

function schoolHost(server: string): string {
  const host = server
    .trim()
    .toLowerCase()
    .replace(/^https:\/\//, "")
    .replace(/\/$/, "");
  if (!/^[a-z0-9-]+\.webuntis\.com$/.test(host))
    throw new SchoolRequestError("input");
  return host;
}

function readCookies(header: string | null): Map<string, string> {
  const cookies = new Map<string, string>();
  for (const cookie of header?.split(/,\s*(?=[^;,=\s]+=)/) ?? []) {
    const [pair] = cookie.split(";", 1);
    const equals = pair.indexOf("=");
    if (equals > 0)
      cookies.set(pair.slice(0, equals).trim(), pair.slice(equals + 1).trim());
  }
  return cookies;
}

function readToken(body: string): string | undefined {
  const text = body.trim();
  try {
    const value: unknown = JSON.parse(text);
    return (
      string(typeof value === "string" ? value : record(value)["token"]) ||
      undefined
    );
  } catch {
    return /^[\w.-]+$/.test(text) ? text : undefined;
  }
}

function record(value: unknown): Fields {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? (value as Fields)
    : {};
}

function integer(value: unknown): number {
  const number =
    typeof value === "string" && value.trim() ? Number(value) : value;
  return typeof number === "number" && Number.isFinite(number)
    ? Math.trunc(number)
    : 0;
}

/** `{ isRead }` only when the source says so, never a guess. */
function readFlag(value: unknown): { isRead?: boolean } {
  return typeof value === "boolean" ? { isRead: value } : {};
}

function string(value: unknown): string {
  return typeof value === "string"
    ? value
    : typeof value === "number"
      ? String(value)
      : "";
}

function records(value: unknown, ...keys: string[]): Fields[] {
  const nested = record(value)["data"] ?? value;
  const values = Array.isArray(nested)
    ? nested
    : (keys.map((key) => record(nested)[key]).find(Array.isArray) ?? []);
  return values
    .filter(
      (item) =>
        item !== null && typeof item === "object" && !Array.isArray(item),
    )
    .map(record);
}

function entityNames(value: unknown): LessonEntity[] {
  return records(value).map((entity) => {
    const result: LessonEntity = {
      name: string(entity["name"] ?? entity["longName"] ?? entity["longname"]),
    };
    const long = string(entity["longName"] ?? entity["longname"]);
    const original = string(entity["orgName"] ?? entity["orgname"]);
    if (long) result.longName = long;
    if (original) result.orgName = original;
    return result;
  });
}

export function timetable(value: unknown): Lesson[] {
  return records(value).map((lesson) => {
    const result: Lesson = {
      id: integer(lesson["id"]),
      date: integer(lesson["date"]),
      startTime: integer(lesson["startTime"]),
      endTime: integer(lesson["endTime"]),
      subjects: entityNames(lesson["su"] ?? lesson["subjects"]),
      teachers: entityNames(lesson["te"] ?? lesson["teachers"]),
      rooms: entityNames(lesson["ro"] ?? lesson["rooms"]),
      code: string(lesson["code"]) || null,
    };
    const classes = entityNames(lesson["kl"] ?? lesson["classes"]);
    if (classes.length) result.classes = classes;
    for (const [target, keys] of [
      ["lstype", ["lstype"]],
      ["substText", ["substText"]],
      ["lessonText", ["lessonText", "lstext"]],
      ["info", ["info"]],
      ["studentGroup", ["sg", "studentGroup"]],
    ] as const) {
      const text = string(keys.map((key) => lesson[key]).find((v) => string(v)));
      if (text) result[target] = text;
    }
    return result;
  });
}

function exams(value: unknown): SchoolItem[] {
  return records(value, "exams", "items", "rows").map((exam) => {
    const subject = record(exam["subject"]);
    return {
      id: integer(exam["id"]),
      title:
        string(exam["name"]) ||
        string(subject["name"] ?? subject["longName"] ?? exam["subject"]),
      date: integer(exam["date"] ?? exam["examDate"]),
      description: string(exam["text"]),
    };
  });
}

export function homeworks(value: unknown): SchoolItem[] {
  const nested = record(record(value)["data"] ?? value);
  const subjects = new Map(
    records(nested["lessons"]).map((lesson) => [
      integer(lesson["id"]),
      string(lesson["subject"]),
    ]),
  );
  return records(value, "homeworks", "items", "rows").map((item) => ({
    id: integer(item["id"]),
    title:
      string(item["subject"]) || subjects.get(integer(item["lessonId"])) || "",
    date: integer(item["dueDate"]) || integer(item["date"]),
    description: string(item["text"]),
  }));
}

function absenceBoolean(value: unknown): boolean | null {
  if (typeof value === "boolean") return value;
  if (typeof value === "number") return value !== 0;
  if (typeof value === "string") {
    const v = value.toLowerCase();
    if (v === "true" || v === "1") return true;
    if (v === "false" || v === "0") return false;
  }
  return null;
}

export function masterEntities(value: unknown, type: 1 | 2 | 3 | 4): MasterEntity[] {
  return records(value)
    .flatMap((item): MasterEntity[] => {
      const id = integer(item["id"]);
      const name = string(item["name"] ?? item["longName"] ?? item["longname"]).trim();
      if (!id || !name) return [];
      const longName = string(item["longName"] ?? item["longname"]).trim();
      const color = /^#?([0-9a-f]{6})$/i.exec(string(item["backColor"]).trim())?.[1] ?? "";
      return [{ id, name, type, ...(longName && longName !== name ? { longName } : {}), ...(type === 3 ? { color } : {}) }];
    })
    .sort((a, b) => a.name.toLowerCase().localeCompare(b.name.toLowerCase()));
}

export function timegridSlots(value: unknown): TimegridSlot[] {
  const seen = new Set<string>();
  const out: TimegridSlot[] = [];
  for (const entry of records(value)) {
    const units = Array.isArray(entry["timeUnits"]) ? records(entry["timeUnits"]) : [entry];
    for (const unit of units) {
      const startTime = integer(unit["startTime"]);
      const endTime = integer(unit["endTime"]);
      const key = `${startTime}|${endTime}`;
      if (endTime > startTime && !seen.has(key)) {
        seen.add(key);
        const name = string(unit["name"]).trim();
        out.push({ startTime, endTime, ...(name ? { name } : {}) });
      }
    }
  }
  return out.sort((a, b) => a.startTime - b.startTime);
}
