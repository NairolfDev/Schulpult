import { failureOf, type PolicyName } from "./cache-policy.ts";
import type { Resource } from "./cached-gateway.ts";
import { choiceOptions, choiceResults, conversationMessages, conversations, deadlines, gradeOverview, timelineCourses, type ChoiceOption, type CourseItem } from "./edu-course.ts";
import { htmlToPlain, type EduEvent } from "./edu-extras.ts";
import type { EduSite, SchoolGateway } from "./gateway";
import { dateRows, officeHourClasses, officeHours, sentMessages, unreadMessagesCount, untisPermissions, untisRecipients } from "./untis-extras.ts";

/**
 * Bereich, den die Schule freigibt oder nicht. „Nicht freigegeben“ wird mitgespeichert, damit der Einstieg auch ohne
 * Netz verborgen bleibt; ein Netzfehler ändert daran nie etwas.
 */
export interface Area<T> {
  released: boolean;
  data?: T;
}
function area<T>(key: string, policy: PolicyName, load: () => Promise<T>, keep?: number): Resource<Area<T>> {
  return {
    key,
    policy,
    keep,
    load: async () => {
      try {
        return { released: true, data: await load() };
      } catch (error) {
        if (failureOf(error) === "forbidden") return { released: false };
        throw error;
      }
    },
    incomplete: (value) => !value.released,
  };
}
type Row = Record<string, unknown>;
const record = (v: unknown): Row => (v !== null && typeof v === "object" && !Array.isArray(v) ? (v as Row) : {});
const list = (v: unknown): Row[] => (Array.isArray(v) ? v.map(record) : []);
const text = (v: unknown): string => (typeof v === "string" ? v : typeof v === "number" ? String(v) : "");
const escaped = (v: string) => v.replaceAll("&", "&amp;").replaceAll("<", "&lt;");

/** WebUntis: Nachrichten, Sprechstunden und Dienste. */
export const untisExtras = (gateway: SchoolGateway) => {
  const read = (path: string, query?: Record<string, string | number>) => gateway.untisRead!(path, query);
  return {
    permissions: () => area("message-permissions", "school", async () => untisPermissions(await read("rest/view/v1/messages/permissions"))),
    unread: () => area("message-status", "school", async () => unreadMessagesCount(await read("rest/view/v1/messages/status"))),
    sent: () => area("messages-sent", "school", async () => sentMessages(await read("rest/view/v1/messages/sent"))),
    recipients: () => area("message-recipients", "school", async () => untisRecipients(await read("rest/view/v1/messages/recipients/static/persons"))),
    /** Klassen und die eigene, damit sie vorausgewählt ist. */
    officeClasses: () =>
      area("office-classes", "master", async () => {
        const classes = officeHourClasses(await read("public/officehours/classes"));
        return { classes, own: (await gateway.untisSelf?.())?.classId ?? 0 };
      }),
    officeHours: (classId: number, monday: number) =>
      area(`office-hours:${classId}:${monday}`, "foreign", async () => officeHours(await read("public/officehours/hours", { date: monday, klasseId: classId })), 20),
    services: (startDate: number, endDate: number) =>
      area("class-services", "school", async () => dateRows(await read("classreg/classservices", { startDate, endDate, elementId: (await gateway.untisSelf!()).personId }))),
    exemptions: (startDate: number, endDate: number) =>
      area("class-exemptions", "school", async () => dateRows(await read("classreg/exemptions", { startDate, endDate, studentId: (await gateway.untisSelf!()).personId }))),
  };
};
export type UntisExtras = ReturnType<typeof untisExtras>;

/** Inhalt einer Aktivität als eine Seite HTML. */
export interface ActivityPage {
  html: string;
}
export interface ChoiceState {
  options: ChoiceOption[];
  results: { text: string; count: number }[];
  multiple: boolean;
  /** Eine abgegebene Stimme lässt sich noch ändern. */
  changeable: boolean;
}
/** Funktionen, ohne die eine Aktivität nur im Browser geht. */
export const ACTIVITY_CALLS: Partial<Record<CourseItem["opens"], string[]>> = {
  page: ["mod_page_get_pages_by_courses"],
  glossary: ["mod_glossary_get_entries_by_letter"],
  wiki: ["mod_wiki_get_subwiki_pages"],
  choice: ["mod_choice_get_choice_options", "mod_choice_submit_choice_response"],
  feedback: ["mod_feedback_get_feedback_access_information", "mod_feedback_get_page_items"],
  quiz: [
    "mod_quiz_get_quizzes_by_courses", "mod_quiz_get_quiz_access_information", "mod_quiz_get_quiz_required_qtypes", "mod_quiz_get_user_attempts",
    "mod_quiz_get_attempt_access_information", "mod_quiz_start_attempt", "mod_quiz_get_attempt_data", "mod_quiz_save_attempt",
    "mod_quiz_process_attempt", "mod_quiz_get_attempt_summary",
  ],
};
/** Wohin ein Tipp führt: fehlt eine Funktion in `functions`, geht es nur im Browser. */
export const opensHere = (item: CourseItem, functions: string[] | undefined): CourseItem["opens"] =>
  functions && ACTIVITY_CALLS[item.opens]?.some((fn) => !functions.includes(fn)) ? "web" : item.opens;

const GLOSSARY_STEP = 100;
// ponytail: so viele Einträge zeigt die App, der Rest steht im Browser
const GLOSSARY_MAX = 1000;

/** Eduvidual: Freigaben, Fristen, Kursfilter, Aktivitäten und Direktnachrichten. */
export const eduExtras = (gateway: SchoolGateway) => {
  const read = (fn: string, params: Record<string, string | number>) => gateway.eduRead!(fn, params);
  return {
    site: (): Resource<EduSite> => ({ key: "site", policy: "eduvidual", load: () => gateway.eduSite!() }),
    /** Offene Fristen aller Kurse in einem Aufruf, die nächsten 180 Tage. */
    deadlines: (now: number): Resource<EduEvent[]> => ({
      key: "deadlines",
      policy: "eduvidual",
      load: async () => {
        const from = Math.floor(now / 1000);
        return deadlines(await read("core_calendar_get_action_events_by_timesort", { timesortfrom: from, timesortto: from + 180 * 86_400, limitnum: 50 }));
      },
    }),
    grades: (): Resource<{ courseId: number; grade: string }[]> => ({
      key: "grade-overview",
      policy: "eduvidual",
      load: async () => gradeOverview(await read("gradereport_overview_get_course_grades", { userid: (await gateway.eduSite!()).userId })),
    }),
    courses: (classification: "past" | "future") => ({
      key: `courses:${classification}`,
      policy: "eduvidual" as const,
      load: async () => {
        const all = [];
        for (let offset = 0; ; offset += 50) {
          const page = timelineCourses(await read("core_course_get_enrolled_courses_by_timeline_classification", { classification, limit: 50, offset, sort: "fullname" }));
          all.push(...page);
          // Moodle zählt vor dem Filtern; eine leere Seite ist das sichere Ende.
          if (page.length < 50 || offset >= 950) return all;
        }
      },
    }),
    activity: (courseId: number, item: CourseItem): Resource<ActivityPage> => ({
      key: `activity:${item.id}`,
      policy: "eduvidual",
      keep: 100,
      load: async () => {
        switch (item.opens) {
          case "page": {
            const page = list(record(await read("mod_page_get_pages_by_courses", { "courseids[0]": courseId }))["pages"]).find((p) => Number(p["coursemodule"]) === item.id);
            if (!page) throw new Error("permission");
            return { html: text(page["content"]) };
          }
          case "glossary": {
            const entries: Row[] = [];
            for (let from = 0; from < GLOSSARY_MAX; from += GLOSSARY_STEP) {
              const part = record(await read("mod_glossary_get_entries_by_letter", { id: item.instance, letter: "ALL", from, limit: GLOSSARY_STEP }));
              if (!Array.isArray(part["entries"])) throw new Error("response");
              entries.push(...list(part["entries"]));
              if (!list(part["entries"]).length || entries.length >= Number(part["count"])) break;
            }
            return { html: entries.map((e) => `<h3>${escaped(htmlToPlain(text(e["concept"])))}</h3>${text(e["definition"])}`).join("") };
          }
          case "wiki": {
            const pages = record(await read("mod_wiki_get_subwiki_pages", { wikiid: item.instance }))["pages"];
            if (!Array.isArray(pages)) throw new Error("response");
            const first = list(pages).sort((a, b) => Number(b["firstpage"] === true) - Number(a["firstpage"] === true));
            return { html: first.map((p) => `<h2>${escaped(htmlToPlain(text(p["title"])))}</h2>${text(p["cachedcontent"])}`).join("") };
          }
          case "feedback": {
            const names: string[] = [];
            const access = record(await read("mod_feedback_get_feedback_access_information", { feedbackid: item.instance }));
            if (access["isopen"] !== false)
              for (let page = 0; page < 50; page++) {
                const part = record(await read("mod_feedback_get_page_items", { feedbackid: item.instance, page }));
                names.push(...list(part["items"]).map((i) => htmlToPlain(text(i["name"]))).filter(Boolean));
                if (part["hasnextpage"] !== true) break;
              }
            return { html: names.length ? `<ol>${names.map((n) => `<li>${escaped(n)}</li>`).join("")}</ol>` : "" };
          }
          default:
            throw new Error("input");
        }
      },
    }),
    /** Ein Kapitel eines Buchs aus den Dateien des Moduls. */
    chapter: (courseId: number, moduleId: number, index: number): Resource<ActivityPage> => ({
      key: `chapter:${moduleId}:${index}`,
      policy: "eduvidual",
      keep: 100,
      load: async () => ({ html: new TextDecoder().decode(await gateway.eduFile!(courseId, moduleId, index)) }),
    }),
    choice: (courseId: number, item: CourseItem): Resource<ChoiceState> => ({
      key: `choice:${item.id}`,
      policy: "eduvidual",
      keep: 100,
      load: async () => {
        const options = choiceOptions(await read("mod_choice_get_choice_options", { choiceid: item.instance }));
        // Ergebnisse gibt es je nach Einstellung erst nach der Abstimmung oder gar nicht.
        const results = await read("mod_choice_get_choice_results", { choiceid: item.instance }).then(choiceResults).catch(() => []);
        // Fehlt diese Auskunft, gilt der vorsichtige Fall: eine Stimme, nicht mehr änderbar.
        const info = await read("mod_choice_get_choices_by_courses", { "courseids[0]": courseId })
          .then((v) => list(record(v)["choices"]).find((c) => Number(c["id"]) === item.instance))
          .catch(() => undefined);
        return { options, results, multiple: info?.["allowmultiple"] === true, changeable: info?.["allowupdate"] === true };
      },
    }),
    conversations: () => area("conversations", "eduvidual", async () => conversations(await read("core_message_get_conversations", { userid: (await gateway.eduSite!()).userId, limitnum: 50 }))),
    unread: () => area("conversations-unread", "eduvidual", async () => Math.max(0, Number(await read("core_message_get_unread_conversations_count", { useridto: (await gateway.eduSite!()).userId })) || 0)),
    conversation: (id: number) => ({
      key: `conversation:${id}`,
      policy: "eduvidual" as const,
      keep: 30,
      load: async () => {
        const { userId } = await gateway.eduSite!();
        return conversationMessages(await read("core_message_get_conversation_messages", { currentuserid: userId, convid: id, newest: 1, limitnum: 50 }), userId);
      },
    }),
  };
};
export type EduExtras = ReturnType<typeof eduExtras>;
