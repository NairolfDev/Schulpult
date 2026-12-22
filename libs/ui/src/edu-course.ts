import { calendarEvents, courseProgress, htmlToPlain, type EduEvent } from "./edu-extras.ts";
import type { CourseSection, EduMaterial, SchoolItem } from "./gateway";

/** Leser und Entscheidungen für Eduvidual-Kurse, Tests, Umfragen, Direktnachrichten und die Anmeldung im Browser. */
type Fields = Record<string, unknown>;
const record = (v: unknown): Fields => (v !== null && typeof v === "object" && !Array.isArray(v) ? (v as Fields) : {});
const list = (v: unknown): Fields[] => (Array.isArray(v) ? v.map(record) : []);
const text = (v: unknown): string => (typeof v === "string" ? v : typeof v === "number" ? String(v) : "");
const int = (v: unknown): number => {
  const n = typeof v === "string" && v.trim() ? Number(v) : v;
  return typeof n === "number" && Number.isFinite(n) ? Math.trunc(n) : 0;
};
const needed = (v: unknown): Fields[] => {
  if (!Array.isArray(v)) throw new Error("response");
  return list(v);
};

export const EDU_SITE = "https://www.eduvidual.at";

export type Opens = "assign" | "forum" | "quiz" | "page" | "book" | "glossary" | "wiki" | "choice" | "feedback" | "files" | "link" | "text" | "web" | "locked";
export interface CourseItem {
  /** Kursmodul */
  id: number;
  /** Nummer der Aktivität selbst */
  instance: number;
  title: string;
  type: string;
  opens: Opens;
  tick: "manual" | "auto" | "none";
  done?: boolean;
  hint?: string;
  html?: string;
  /** Adresse für den Browser, nie mit Token. */
  link?: string;
  /** Kapitel eines Buchs: Nummer der Datei im Modul. */
  chapters?: { title: string; index: number }[];
}
export interface CourseSectionItems {
  id: number;
  title: string;
  html: string;
  hint?: string;
  items: CourseItem[];
}

const IN_APP = new Set(["assign", "forum", "quiz", "page", "book", "glossary", "wiki", "choice", "feedback"]);

/** Nur http(s) ohne Zugangsdaten, sonst nichts. */
export function webLink(value: unknown): string | undefined {
  try {
    const url = new URL(text(value));
    if ((url.protocol !== "https:" && url.protocol !== "http:") || url.username || url.password) return undefined;
    for (const key of [...url.searchParams.keys()]) if (/token/i.test(key)) url.searchParams.delete(key);
    return url.toString();
  } catch {
    return undefined;
  }
}
/** Seite der Aktivität auf Eduvidual; eine fremde Adresse im Feld `url` zählt nicht. */
const activityLink = (type: string, id: number) =>
  /^[a-z0-9_]+$/.test(type) ? `${EDU_SITE}/mod/${type}/view.php?id=${id}` : `${EDU_SITE}/course/view.php`;

function chaptersOf(contents: Fields[]): { title: string; index: number }[] {
  const files = contents.filter((c) => c["type"] === "file" && text(c["filename"]) && typeof c["fileurl"] === "string");
  let toc: unknown;
  try {
    toc = JSON.parse(text(contents.find((c) => c["type"] === "content")?.["content"]));
  } catch {
    toc = [];
  }
  const names = new Map<string, string>();
  const walk = (entries: unknown): void =>
    list(entries).forEach((entry) => {
      names.set(text(entry["href"]).split("/")[0], text(entry["title"]));
      walk(entry["subitems"]);
    });
  walk(toc);
  const order = [...names.keys()];
  return files
    .flatMap((file, index) => {
      if (text(file["filename"]) !== "index.html") return [];
      const chapter = text(file["filepath"]).replaceAll("/", "");
      return [{ title: htmlToPlain(names.get(chapter) ?? "") || chapter, index, at: order.indexOf(chapter) }];
    })
    .sort((a, b) => a.at - b.at)
    .map(({ title, index }) => ({ title, index }));
}

/** `core_course_get_contents`: alle Abschnitte und Aktivitäten, auch gesperrte und unbekannte. */
export function courseItems(value: unknown): CourseSectionItems[] {
  return needed(value).map((section) => ({
    id: int(section["id"]),
    title: htmlToPlain(text(section["name"])),
    html: text(section["summary"]),
    ...(section["uservisible"] === false && { hint: htmlToPlain(text(section["availabilityinfo"])) || "-" }),
    items: list(section["modules"]).map((module): CourseItem => {
      const type = text(module["modname"]), id = int(module["id"]), contents = list(module["contents"]);
      const state = int(record(module["completiondata"])["state"]);
      const hint = htmlToPlain(text(module["availabilityinfo"]));
      const html = text(module["description"]);
      const base = { id, instance: int(module["instance"]), title: htmlToPlain(text(module["name"])), type };
      if (module["uservisible"] === false) return { ...base, opens: "locked", tick: "none", ...(hint && { hint }) };
      const tick = module["completion"] === 1 ? "manual" : module["completion"] === 2 ? "auto" : "none";
      const opens: Opens =
        type === "label" ? "text" : type === "resource" || type === "folder" ? "files" : type === "url" ? "link" : IN_APP.has(type) ? (type as Opens) : "web";
      return {
        ...base,
        opens,
        tick,
        ...(tick !== "none" && { done: state === 1 || state === 2 }),
        ...(hint && { hint }),
        ...(html && { html }),
        ...(opens !== "text" && opens !== "files" && {
          link: (opens === "link" ? webLink(contents.find((c) => c["type"] === "url")?.["fileurl"]) : undefined) ?? activityLink(type, id),
        }),
        ...(opens === "book" && { chapters: chaptersOf(contents) }),
      };
    }),
  }));
}

export const NATIVE_QUIZ_TYPES = ["multichoice", "truefalse", "shortanswer", "numerical", "calculated", "calculatedsimple", "calculatedmulti", "match", "randomsamatch", "essay", "gapselect", "multianswer", "description"];
export const NATIVE_QUIZ_RULES = ["quizaccess_numattempts", "quizaccess_openclosedate", "quizaccess_timelimit", "quizaccess_delaybetweenattempts", "quizaccess_password", "quizaccess_ipaddress", "quizaccess_offlineattempts"];
/** Wo der Test geht: in der App, nur im Browser oder gerade gar nicht. */
export function quizGate(qtypes: string[], rules: string[], can: boolean, prevent: string[]): "app" | "browser" | "blocked" {
  if (!can || prevent.length) return "blocked";
  const native = qtypes.length > 0 && qtypes.every((t) => NATIVE_QUIZ_TYPES.includes(t)) && rules.every((r) => NATIVE_QUIZ_RULES.includes(r));
  return native ? "app" : "browser";
}

export interface ChoiceOption {
  id: number;
  text: string;
  open: boolean;
  checked: boolean;
  count: number;
}
export function choiceOptions(value: unknown): ChoiceOption[] {
  return needed(record(value)["options"]).map((o) => ({
    id: int(o["id"]), text: htmlToPlain(text(o["text"])), open: o["disabled"] !== true, checked: o["checked"] === true, count: Math.max(0, int(o["countanswers"])),
  }));
}
export function choiceResults(value: unknown): { text: string; count: number }[] {
  return needed(record(value)["options"]).map((o) => ({ text: htmlToPlain(text(o["text"])), count: Math.max(0, int(o["numberofuser"])) }));
}

/** Vergangene und künftige Kurse, Form wie die laufenden. */
export function timelineCourses(value: unknown): SchoolItem[] {
  return needed(record(value)["courses"]).flatMap((c) => {
    const id = int(c["id"]), progress = courseProgress(c["progress"]);
    return id > 0 ? [{ id, title: htmlToPlain(text(c["fullname"])), date: "", description: htmlToPlain(text(c["summary"])), ...(progress !== undefined && { progress }) }] : [];
  });
}

/** Stand aus einer älteren Version ohne `items`: Abschnitte und Dateien reichen für die Ansicht, Öffnen lernt sie beim nächsten Laden. */
export const oldItems = (sections: CourseSection[], files: EduMaterial[]): CourseSectionItems[] =>
  sections.map((section) => ({
    id: section.id,
    title: section.title,
    html: section.description,
    items: section.modules.map((module) => ({
      id: module.id, instance: 0, title: module.title, type: module.type, tick: "none" as const,
      opens: files.some((file) => file.moduleId === module.id) ? ("files" as const) : ("text" as const),
      ...(module.description && { html: module.description }),
    })),
  }));

/** Offene Fristen aller Kurse (`core_calendar_get_action_events_by_timesort`), Form wie der Kalender. */
export function deadlines(value: unknown): EduEvent[] {
  needed(record(value)["events"]);
  return calendarEvents(value);
}

/** Notenübersicht aller Kurse; Kurse ohne Note fehlen. */
export function gradeOverview(value: unknown): { courseId: number; grade: string }[] {
  return needed(record(value)["grades"]).flatMap((g) => {
    const grade = htmlToPlain(text(g["grade"])), courseId = int(g["courseid"]);
    return courseId > 0 && grade && grade !== "-" ? [{ courseId, grade }] : [];
  });
}

export interface Conversation {
  id: number;
  name: string;
  unread: number;
  last: string;
  at: number;
}
export function conversations(value: unknown): Conversation[] {
  return needed(record(value)["conversations"])
    .flatMap((c) => {
      const id = int(c["id"]), last = list(c["messages"])[0] ?? {};
      if (id <= 0) return [];
      return [{
        id,
        name: htmlToPlain(text(c["name"])) || list(c["members"]).map((m) => text(m["fullname"])).filter(Boolean).join(", "),
        unread: Math.max(0, int(c["unreadcount"])),
        last: htmlToPlain(text(last["text"])),
        at: int(last["timecreated"]) * 1000,
      }];
    })
    .sort((a, b) => b.at - a.at);
}
export interface ConversationMessage {
  id: number;
  mine: boolean;
  sender: string;
  text: string;
  at: number;
}
export function conversationMessages(value: unknown, me: number): ConversationMessage[] {
  const names = new Map(list(record(value)["members"]).map((m) => [int(m["id"]), text(m["fullname"])]));
  return needed(record(value)["messages"])
    .map((m) => {
      const from = int(m["useridfrom"]), mine = from === me;
      return { id: int(m["id"]), mine, sender: mine ? "" : (names.get(from) ?? ""), text: htmlToPlain(text(m["text"])), at: int(m["timecreated"]) * 1000 };
    })
    .sort((a, b) => a.at - b.at || a.id - b.id);
}

/** Ältere Beiträge anhängen, ohne Doppelte (inzwischen kann ein neuer dazugekommen sein). */
export function forumPage<T extends { id: number }>(shown: T[], older: T[]): T[] {
  const known = new Set(shown.map((row) => row.id));
  return [...shown, ...older.filter((row) => !known.has(row.id))];
}

// Anmeldung im Browser wie die Moodle-App: Eduvidual schickt `moodlemobile://token=…` mit einer Unterschrift über den eigenen `passport`.
export const newPassport = (): string => Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, "0")).join("");
export const ssoLaunchUrl = (passport: string): string =>
  `${EDU_SITE}/admin/tool/mobile/launch.php?${new URLSearchParams({ service: "moodle_mobile_app", passport, urlscheme: "moodlemobile" })}`;

/** Der Zugang aus dem Link, oder null, wenn er nicht zu dieser Anmeldung gehört. */
export function ssoToken(link: string, passport: string): string | null {
  const code = /token=([A-Za-z0-9+/=_-]+)/.exec(link)?.[1];
  if (!code || !passport) return null;
  let parts: string[];
  try {
    parts = atob(code.replaceAll("-", "+").replaceAll("_", "/").replace(/=+$/, "")).split(":::");
  } catch {
    return null;
  }
  const signed = [EDU_SITE, EDU_SITE.replace("www.", "")].some((site) => md5(site + passport) === parts[0]);
  return signed && /^\w+$/.test(parts[1] ?? "") ? parts[1] : null;
}

/** MD5 nur für die Unterschrift von Moodle; WebCrypto kennt es nicht. */
export function md5(input: string): string {
  const bytes = new TextEncoder().encode(input);
  const words = new Uint32Array((((bytes.length + 8) >> 6) + 1) * 16);
  bytes.forEach((b, i) => (words[i >> 2] |= b << ((i % 4) * 8)));
  words[bytes.length >> 2] |= 0x80 << ((bytes.length % 4) * 8);
  words[words.length - 2] = bytes.length * 8;
  const shifts = [[7, 12, 17, 22], [5, 9, 14, 20], [4, 11, 16, 23], [6, 10, 15, 21]];
  let [a0, b0, c0, d0] = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476];
  for (let block = 0; block < words.length; block += 16) {
    let [a, b, c, d] = [a0, b0, c0, d0];
    for (let i = 0; i < 64; i++) {
      const round = i >> 4;
      const [f, g] = [
        [(b & c) | (~b & d), i], [(d & b) | (~d & c), 5 * i + 1], [b ^ c ^ d, 3 * i + 5], [c ^ (b | ~d), 7 * i],
      ][round];
      const sum = (a + f + Math.floor(Math.abs(Math.sin(i + 1)) * 2 ** 32) + words[block + (g % 16)]) | 0;
      const s = shifts[round][i % 4];
      [a, d, c, b] = [d, c, b, (b + ((sum << s) | (sum >>> (32 - s)))) | 0];
    }
    [a0, b0, c0, d0] = [(a0 + a) | 0, (b0 + b) | 0, (c0 + c) | 0, (d0 + d) | 0];
  }
  return [a0, b0, c0, d0].map((w) => [0, 8, 16, 24].map((s) => ((w >>> s) & 255).toString(16).padStart(2, "0")).join("")).join("");
}
