import type { Lesson, SchoolItem } from "./gateway";
import { entityLabel } from "./lesson-info.ts";

export type SearchKind =
  | "page"
  | "todo"
  | "exam"
  | "homework"
  | "eduvidual"
  | "subject"
  | "teacher"
  | "room"
  | "klasse"
  | "message"
  | "note"
  | "grade";

/** Where a hit leads; the shell turns it into a navigation. */
export interface SearchTarget {
  view: string;
  /** Timetable: week of this `yyyymmdd`. */
  date?: number;
  /** Eduvidual: open this course. */
  courseId?: number;
}

export interface SearchHit {
  kind: SearchKind;
  title: string;
  subtitle: string;
  score: number;
  target: SearchTarget;
  id?: string;
}

export interface SearchSources {
  pages: { title: string; keywords: string; view: string }[];
  lessons: Lesson[];
  exams: SchoolItem[];
  homeworks: SchoolItem[];
  messages: SchoolItem[];
  todos: { id: string; title: string; subject?: string; note?: string; done: boolean }[];
  /** Notes by profile key, e.g. `L:20261125:DBI:800` or `S:DBI`. */
  notes: ReadonlyMap<string, string>;
  grades: { id: string; subject: string; subjectLongName: string; title: string }[];
  courses: SchoolItem[];
  /** Cached Eduvidual assignments (only courses that were opened). */
  assignments: { courseId: number; courseTitle: string; id: number; title: string; detail: string }[];
  /** Cached Eduvidual files of opened courses; a hit opens the course. */
  files: { courseId: number; courseTitle: string; moduleId: number; name: string }[];
}

export const emptySources: SearchSources = {
  pages: [], lessons: [], exams: [], homeworks: [], messages: [], todos: [],
  notes: new Map(), grades: [], courses: [], assignments: [], files: [],
};

const fold: Record<string, string> = { ß: "ss" };
for (const [plain, accented] of [["a", "äáàâ"], ["o", "öóòô"], ["u", "üúùû"], ["e", "éèêë"], ["i", "íìîï"]])
  for (const c of accented) fold[c] = plain;

/** Lower case without umlauts and accents, like Flutter's `SearchIndex.normalize`. */
export function normalize(text: string): string {
  return [...text.toLowerCase()].map((c) => fold[c] ?? c).join("");
}

const escape = (word: string) => word.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

/** Every word must match some field; earlier fields weigh more. 0 means no hit. */
export function score(query: string, fields: string[]): number {
  const words = normalize(query).split(/\s+/).filter(Boolean);
  if (!words.length) return 0;
  const folded = fields.map(normalize);
  let total = 0;
  for (const word of words) {
    let best = 0;
    folded.forEach((field, i) => {
      if (!field) return;
      const weight = i === 0 ? 3 : i === 1 ? 2 : 1;
      const points =
        field === word ? 100
        : field.startsWith(word) ? 60
        : new RegExp(`(^|[^a-z0-9])${escape(word)}`).test(field) ? 40
        : word.length >= 2 && field.includes(word) ? 20
        : 0;
      best = Math.max(best, points * weight);
    });
    if (!best) return 0;
    total += best;
  }
  return total;
}

const stripTags = (text: string) => text.replace(/<[^>]+>/g, " ");
const itemDate = (item: SchoolItem): number => {
  const n = Number(item.date);
  return Number.isInteger(n) ? n : 0;
};

/** Best hits first, at most `perKind` per group (like Flutter). */
export function search(query: string, sources: SearchSources, today = 0, perKind = 6): SearchHit[] {
  if (!query.trim()) return [];
  const hits: SearchHit[] = [];
  const add = (hit: Omit<SearchHit, "score" | "subtitle"> & { subtitle?: string }, fields: string[], bonus = 0) => {
    const s = score(query, fields);
    if (s > 0) hits.push({ subtitle: "", ...hit, score: s + bonus });
  };

  for (const p of sources.pages)
    add({ kind: "page", title: p.title, target: { view: p.view } }, [p.title, p.keywords]);
  for (const t of sources.todos)
    add({ kind: "todo", title: t.title, subtitle: t.subject ?? "", target: { view: "planner" }, id: t.id },
      [t.title, t.subject ?? "", t.note ?? ""], t.done ? 0 : 5);
  for (const e of sources.exams)
    add({ kind: "exam", title: e.title, subtitle: e.description ?? "", target: { view: "exams" }, id: String(e.id) },
      [e.title, e.description ?? ""], itemDate(e) >= today ? 10 : 0);
  for (const h of sources.homeworks)
    add({ kind: "homework", title: h.description || h.title, subtitle: h.title, target: { view: "homeworks" }, id: String(h.id) },
      [h.description ?? "", h.title], itemDate(h) >= today ? 5 : 0);
  for (const a of sources.assignments)
    add({ kind: "eduvidual", title: a.title, subtitle: a.courseTitle, target: { view: "eduvidual", courseId: a.courseId }, id: `${a.courseId}:${a.id}` },
      [a.title, a.courseTitle, a.detail]);
  for (const f of sources.files)
    add({ kind: "eduvidual", title: f.name, subtitle: f.courseTitle, target: { view: "eduvidual", courseId: f.courseId }, id: `file:${f.courseId}:${f.moduleId}:${f.name}` },
      [f.name, f.courseTitle]);
  for (const c of sources.courses)
    add({ kind: "eduvidual", title: c.title, target: { view: "eduvidual", courseId: Number(c.id) }, id: `course:${c.id}` }, [c.title]);

  // Subjects, teachers, rooms and classes come from the loaded lessons.
  const seen = new Set<string>();
  const entities = (kind: SearchKind, list: { name: string; longName?: string }[], date: number) => {
    for (const e of list) {
      const key = `${kind}:${e.name}`;
      if (!e.name || seen.has(key)) continue;
      seen.add(key);
      add({ kind, title: entityLabel(e, true), target: { view: "timetable", date } }, [e.name, e.longName ?? ""]);
    }
  };
  for (const l of sources.lessons) {
    entities("subject", l.subjects, l.date);
    entities("teacher", l.teachers, l.date);
    entities("room", l.rooms, l.date);
    entities("klasse", l.classes ?? [], l.date);
  }
  for (const m of sources.messages)
    add({ kind: "message", title: m.title, target: { view: "messages" }, id: String(m.id) },
      [m.title, stripTags(m.description ?? "")]);
  for (const [key, text] of sources.notes) {
    const lesson = /^L:(\d{8}):([^:]*):/.exec(key);
    const subject = lesson?.[2] ?? (key.startsWith("S:") ? key.slice(2) : "");
    add({ kind: "note", title: text.split("\n")[0], subtitle: lesson ? `${subject} · ${lesson[1]}` : subject,
      target: lesson ? { view: "timetable", date: Number(lesson[1]) } : { view: "timetable" }, id: key },
    [text, subject]);
  }
  for (const g of sources.grades)
    add({ kind: "grade", title: [g.subject, g.title].filter(Boolean).join(" · "), target: { view: "planner" }, id: g.id },
      [g.title, g.subject, g.subjectLongName]);

  hits.sort((a, b) => b.score - a.score);
  const count = new Map<SearchKind, number>();
  return hits.filter((hit) => {
    const n = count.get(hit.kind) ?? 0;
    count.set(hit.kind, n + 1);
    return n < perKind;
  });
}

/** Groups in order of their best hit. */
export function grouped(hits: SearchHit[]): { kind: SearchKind; hits: SearchHit[] }[] {
  const groups = new Map<SearchKind, SearchHit[]>();
  for (const hit of hits) groups.set(hit.kind, [...(groups.get(hit.kind) ?? []), hit]);
  return [...groups].map(([kind, list]) => ({ kind, hits: list })).sort((a, b) => b.hits[0].score - a.hits[0].score);
}
