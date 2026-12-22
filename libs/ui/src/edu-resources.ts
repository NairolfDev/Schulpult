import type { Resource } from "./cached-gateway.ts";
import { calendarEvents, postFiles, quizAttempts, quizzes, submissionFeedback, type EduEvent } from "./edu-extras.ts";
import type { EduDetailRow, EduGroupRow, EduNotification, EduvidualCache } from "./eduvidual-cache.ts";
import { courseItems, type CourseSectionItems } from "./edu-course.ts";
import type { CourseSection, EduDetail, EduMaterial, SchoolGateway, SchoolItem } from "./gateway";
import type { SchoolCache } from "./school-cache.ts";

export interface EduCourses {
  account: string;
  courses: SchoolItem[];
}
export interface EduCourse {
  sections: CourseSection[];
  files: EduMaterial[];
  /** Alle Aktivitäten; fehlt bei einem Stand aus einer älteren Version. */
  items?: CourseSectionItems[];
}
export interface EduNotifications {
  rows: EduNotification[];
  unread: number;
}
export type EduGroupKind = "assignments" | "forums" | "quizzes" | "grades";

/** So viele Themen liefert eine Abfrage. */
export const FORUM_PAGE = 50;

type Line = (value: any) => string;
/** Kurze Zeilen in der Sprache der Oberfläche. */
export type EduWords = Record<
  | "eduQuizOpens" | "eduQuizCloses" | "eduQuizLimit" | "eduQuizAllowed" | "eduQuizMaxGrade" | "eduQuizPoints"
  | "eduFeedbackGrade" | "eduFeedbackComment" | "eduAttemptNo" | "eduSubmittedAt",
  Line
>;

const record = (value: unknown): Record<string, unknown> =>
  value !== null && typeof value === "object" && !Array.isArray(value) ? (value as Record<string, unknown>) : {};
const list = (value: unknown): Record<string, unknown>[] => (Array.isArray(value) ? value.map(record) : []);
/** Fehlt die erwartete Liste, ist die Antwort ein Fehler und nicht „leer“. */
const required = (value: unknown): Record<string, unknown>[] => {
  if (!Array.isArray(value)) throw new Error("response");
  return list(value);
};

/** Alle Eduvidual-Datensätze eines Kontos; `text` macht aus Moodle-HTML reinen Text. */
export function eduResources(
  gateway: SchoolGateway,
  text: (value: unknown) => string,
  words: () => EduWords,
  date: (ms: number) => string,
) {
  const state = (prefix: string, name: string) => {
    const label = (words() as Record<string, unknown>)[prefix + name.charAt(0).toUpperCase() + name.slice(1)];
    return typeof label === "string" ? label : undefined;
  };

  const groupRows = (kind: EduGroupKind, data: unknown): EduGroupRow[] => {
    const t = words();
    if (kind === "quizzes") {
      required(record(data)["quizzes"]);
      return quizzes(data).map((q) => ({
        id: q.id,
        title: text(q.title),
        detail: text(q.intro),
        lines: [
          ...(q.opens !== undefined ? [t.eduQuizOpens(date(q.opens))] : []),
          ...(q.closes !== undefined ? [t.eduQuizCloses(date(q.closes))] : []),
          ...(q.timeLimitMinutes ? [t.eduQuizLimit(q.timeLimitMinutes)] : []),
          t.eduQuizAllowed(q.maxAttempts),
          ...(q.maxGrade ? [t.eduQuizMaxGrade(q.maxGrade)] : []),
        ],
      }));
    }
    const rows =
      kind === "forums"
        ? required(data)
        : kind === "assignments"
          ? required(record(data)["courses"]).flatMap((course) => list(course["assignments"]))
          : list(required(record(data)["usergrades"])[0]?.["gradeitems"]);
    return rows.map((row) => ({
      id: Number(row["id"]) || 0,
      title: text(row["name"] ?? row["itemname"]),
      detail: text(row["intro"] ?? row["gradeformatted"]),
      canStart: row["cancreatediscussions"] === true,
    }));
  };

  const detailRows = (kind: EduDetail, data: unknown): EduDetailRow[] => {
    const t = words();
    const plain = { pinned: false, canReply: false, detail: "" };
    if (kind === "submission") {
      if (data === null || typeof data !== "object" || Array.isArray(data)) throw new Error("response");
      const f = submissionFeedback(data);
      return [{
        ...plain,
        id: 0,
        title: state("eduState", f.state) ?? "-",
        lines: [
          ...(f.grade ? [t.eduFeedbackGrade(f.grade)] : []),
          ...(f.comment ? [t.eduFeedbackComment(f.comment)] : []),
          ...(f.attempt !== undefined && f.attempt > 0 ? [t.eduAttemptNo(f.attempt + 1)] : []),
          ...(f.submittedAt !== undefined ? [t.eduSubmittedAt(date(f.submittedAt))] : []),
        ].map(text),
      }];
    }
    let rows = required(record(data)[kind]);
    if (kind === "attempts")
      return quizAttempts(data).map((a) => ({
        ...plain,
        id: a.number,
        title: t.eduAttemptNo(a.number),
        lines: [
          state("eduAttempt", a.state),
          a.started === undefined ? undefined : date(a.started),
          a.finished === undefined ? undefined : date(a.finished),
          a.points === undefined ? undefined : t.eduQuizPoints(a.points),
        ].filter((line) => line !== undefined),
      }));
    rows =
      kind === "posts"
        ? rows
            .filter((post) => post["isdeleted"] !== true)
            .sort((a, b) => (Number(a["timecreated"]) || 0) - (Number(b["timecreated"]) || 0))
        : rows.sort((a, b) => Number(b["pinned"] === true) - Number(a["pinned"] === true));
    return rows.map((row) => {
      const files = kind === "posts" ? postFiles(row) : [];
      return {
        id: Number(kind === "posts" ? row["id"] : row["discussion"]) || 0,
        pinned: row["pinned"] === true,
        canReply: kind === "posts" && record(row["capabilities"])["reply"] === true,
        title: text(row["subject"] ?? row["name"]),
        detail: [text(record(row["author"])["fullname"] ?? row["userfullname"]), text(row["message"])].filter(Boolean).join(" · "),
        ...(files.length && { files }),
      };
    });
  };

  return {
    /** Nur Aufbereitung; geladen werden die Kurse beim Verbinden. */
    courses: (account: string, courses: SchoolItem[]): EduCourses => ({
      account,
      courses: courses.map((course) => ({
        id: course.id,
        title: text(course.title),
        description: text(course.description),
        ...(course.progress !== undefined && { progress: course.progress }),
      })),
    }),
    /** Fristen aller Kurse in einem Aufruf. */
    calendar: (): Resource<EduEvent[]> => ({
      key: "calendar",
      policy: "eduvidual",
      load: async () => {
        const data = await gateway.eduDetail("calendar", 1);
        required(record(data)["events"]);
        return calendarEvents(data).map((event) => ({ ...event, title: text(event.title), course: text(event.course) }));
      },
    }),
    notifications: (): Resource<EduNotifications> => ({
      key: "notifications",
      policy: "eduvidual",
      load: async () => {
        const data = record(await gateway.eduNotifications());
        const rows = required(data["notifications"]).flatMap((raw) => {
          const id = Number(raw["id"]);
          if (!Number.isSafeInteger(id) || id <= 0) return [];
          const seconds = Number(raw["timecreated"]);
          return [{
            id,
            title: text(raw["subject"]),
            text: text(raw["smallmessage"] || raw["fullmessage"]),
            read: raw["read"] === true,
            date: Number.isSafeInteger(seconds) && seconds > 0 && seconds <= 8_640_000_000_000 ? seconds * 1000 : undefined,
          }];
        });
        const unread = Number(data["unreadcount"]);
        return {
          rows,
          unread:
            data["unreadcount"] != null && Number.isSafeInteger(unread) && unread >= 0
              ? unread
              : rows.filter((row) => !row.read).length,
        };
      },
    }),
    /** Abschnitte und Dateien aus einem einzigen Aufruf. */
    course: (id: number): Resource<EduCourse> => ({
      key: `course:${id}`,
      policy: "eduvidual",
      keep: 80,
      incomplete: (course) => !course.items && !!gateway.eduCourse,
      load: async () => {
        const { sections, files, raw } = gateway.eduCourse
          ? await gateway.eduCourse(id)
          : { sections: await gateway.courseContents(id), files: [], raw: undefined };
        return {
          ...(raw !== undefined && { items: courseItems(raw) }),
          sections: sections.map((section) => ({
            id: section.id,
            title: text(section.title),
            description: text(section.description),
            modules: section.modules.map((module) => ({
              id: module.id,
              title: text(module.title),
              description: text(module.description),
              type: module.type,
            })),
          })),
          files: files.map((file) => ({ ...file, name: text(file.name) })),
        };
      },
    }),
    /** Ältere Themen eines Forums, seitenweise wie die erste Abfrage. */
    olderDiscussions: async (id: number, page: number): Promise<EduDetailRow[]> =>
      detailRows("discussions", await gateway.eduRead!("mod_forum_get_forum_discussions", { forumid: id, sortorder: -1, page, perpage: FORUM_PAGE })),
    group: (kind: EduGroupKind, id: number): Resource<EduGroupRow[]> => ({
      key: `group:${kind}:${id}`,
      policy: "eduvidual",
      keep: 200,
      load: async () => groupRows(kind, await gateway.eduDetail(kind, id)),
    }),
    detail: (kind: EduDetail, id: number): Resource<EduDetailRow[]> => ({
      key: `detail:${kind}:${id}`,
      policy: "eduvidual",
      keep: 200,
      load: async () => detailRows(kind, await gateway.eduDetail(kind, id)),
    }),
  };
}

/** Übernimmt den gespeicherten Stand aus 5.0.1 (localStorage), solange es noch keinen neuen gibt. */
export async function migrateEdu(cache: SchoolCache, scope: string, old: EduvidualCache): Promise<void> {
  const data = old.all();
  if (!data || (await cache.peek(scope, "courses"))) return;
  const { snapshots } = data;
  const files = (id: string) => (snapshots[`files:${id}`]?.value as EduMaterial[] | undefined) ?? [];
  for (const [key, { savedAt, value }] of Object.entries(snapshots)) {
    const id = key.startsWith("contents:") ? key.slice("contents:".length) : "";
    if (key === "courses") cache.put<EduCourses>(scope, key, { account: data.account, courses: value as SchoolItem[] }, savedAt);
    else if (id) cache.put<EduCourse>(scope, `course:${id}`, { sections: value as CourseSection[], files: files(id) }, savedAt);
    else if (!key.startsWith("files:")) cache.put(scope, key, value, savedAt);
  }
}
