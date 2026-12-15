// Pure readers for Moodle answers: calendar, completion progress, full
// submission feedback, quiz details and forum attachments. They only keep
// display fields; file URLs never leave the gateways.
type Fields = Record<string, unknown>;

const record = (v: unknown): Fields =>
  v !== null && typeof v === "object" && !Array.isArray(v) ? (v as Fields) : {};
const list = (v: unknown): Fields[] => (Array.isArray(v) ? v.map(record) : []);
const text = (v: unknown): string => (typeof v === "string" ? v : typeof v === "number" ? String(v) : "");
const int = (v: unknown): number => {
  const n = typeof v === "string" && v.trim() ? Number(v) : v;
  return typeof n === "number" && Number.isFinite(n) ? Math.trunc(n) : 0;
};
/** Unix seconds as milliseconds; 0 and nonsense mean "not set". */
const ms = (v: unknown): number | undefined => {
  const s = int(v);
  return s > 0 && s <= 8_640_000_000_000 ? s * 1000 : undefined;
};

export interface EduEvent {
  id: number;
  title: string;
  module: string;
  at: number;
  course: string;
}

/** `core_calendar_get_calendar_upcoming_view`, oldest first. */
export function calendarEvents(body: unknown): EduEvent[] {
  return list(record(body)["events"])
    .flatMap((e) => {
      const id = int(e["id"]);
      const at = ms(e["timesort"] ?? e["timestart"]);
      if (id <= 0 || at === undefined) return [];
      return [{
        id,
        title: text(e["activityname"]) || text(e["name"]),
        module: text(e["modulename"]),
        at,
        course: text(record(e["course"])["fullname"]),
      }];
    })
    .sort((a, b) => a.at - b.at);
}

/** Completion progress 0 to 100, or undefined when the course does not track it. */
export function courseProgress(value: unknown): number | undefined {
  if (value === null || value === undefined || value === "") return undefined;
  const n = Number(value);
  return Number.isFinite(n) ? Math.min(100, Math.max(0, Math.round(n))) : undefined;
}

export interface EduFeedback {
  /** open, draft, submitted or reopened */
  state: string;
  attempt?: number;
  graded: boolean;
  grade?: string;
  /** Teacher comment as plain text. */
  comment?: string;
  submittedAt?: number;
}

function plain(html: string): string {
  return html
    .replace(/<\s*(script|style)[^>]*>[\s\S]*?<\s*\/\s*\1\s*>/gi, "")
    .replace(/<\s*(br|\/p|\/div|\/li)\s*\/?>/gi, " ")
    .replace(/<[^>]*>/g, "")
    .replace(/&nbsp;/g, " ")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#0?39;/g, "'")
    .replace(/&amp;/g, "&")
    .replace(/\s+/g, " ")
    .trim();
}
export { plain as htmlToPlain };

/** `mod_assign_get_submission_status`: state, grade and the full teacher comment. */
export function submissionFeedback(body: unknown): EduFeedback {
  const data = record(body);
  const last = record(data["lastattempt"]);
  const sub = record(last["submission"] ?? last["teamsubmission"]);
  const status = text(sub["status"]);
  const state = ["submitted", "draft", "reopened"].includes(status) ? status : "open";
  const feedback = record(data["feedback"]);
  const grade = plain(text(feedback["gradefordisplay"]));
  const comments: string[] = [];
  for (const plugin of list(feedback["plugins"]))
    if (plugin["type"] === "comments")
      for (const field of list(plugin["editorfields"])) {
        const comment = plain(text(field["text"]));
        if (comment) comments.push(comment);
      }
  const attempt = sub["attemptnumber"] === undefined ? undefined : int(sub["attemptnumber"]);
  const submittedAt = state === "submitted" ? ms(sub["timemodified"]) : undefined;
  return {
    state,
    graded: last["gradingstatus"] === "graded" || !!grade,
    ...(attempt !== undefined && { attempt }),
    ...(grade && { grade }),
    ...(comments.length && { comment: comments.join("\n") }),
    ...(submittedAt !== undefined && { submittedAt }),
  };
}

export interface EduQuiz {
  id: number;
  title: string;
  intro: string;
  opens?: number;
  closes?: number;
  timeLimitMinutes?: number;
  /** 0 means unlimited. */
  maxAttempts: number;
  maxGrade?: number;
}

/** `mod_quiz_get_quizzes_by_courses` */
export function quizzes(body: unknown): EduQuiz[] {
  return list(record(body)["quizzes"]).flatMap((q) => {
    const id = int(q["id"]);
    if (id <= 0) return [];
    const limit = int(q["timelimit"]);
    const grade = Number(q["grade"]);
    const opens = ms(q["timeopen"]), closes = ms(q["timeclose"]);
    return [{
      id,
      title: text(q["name"]),
      intro: plain(text(q["intro"])),
      maxAttempts: Math.max(0, int(q["attempts"])),
      ...(opens !== undefined && { opens }),
      ...(closes !== undefined && { closes }),
      ...(limit > 0 && { timeLimitMinutes: Math.max(1, Math.round(limit / 60)) }),
      ...(q["grade"] != null && Number.isFinite(grade) && { maxGrade: grade }),
    }];
  });
}

export interface EduAttempt {
  number: number;
  /** inprogress, overdue, finished or abandoned */
  state: string;
  started?: number;
  finished?: number;
  points?: number;
}

/** `mod_quiz_get_user_attempts`, in attempt order. */
export function quizAttempts(body: unknown): EduAttempt[] {
  return list(record(body)["attempts"])
    .map((a) => {
      const started = ms(a["timestart"]), finished = ms(a["timefinish"]);
      const points = Number(a["sumgrades"]);
      return {
        number: int(a["attempt"]),
        state: text(a["state"]),
        ...(started !== undefined && { started }),
        ...(finished !== undefined && { finished }),
        ...(a["sumgrades"] != null && Number.isFinite(points) && { points }),
      };
    })
    .sort((a, b) => a.number - b.number);
}

export interface EduPostFile {
  /** Position among the attachments of its post, used to download it. */
  index: number;
  name: string;
  size: number;
}

/** Attachments of a post. The URLs are removed by the gateways. */
export function postFiles(post: unknown): EduPostFile[] {
  return list(record(post)["attachments"])
    .map((a, index) => ({ index, name: text(a["filename"]), size: Math.max(0, int(a["filesize"])) }))
    .filter((f) => f.name);
}

/** Attachment of one post of a `mod_forum_get_discussion_posts` answer, URL included. */
export function postAttachment(body: unknown, postId: number, index: number): { url: string; size: number } | undefined {
  const post = list(record(body)["posts"]).find((p) => int(p["id"]) === postId && p["isdeleted"] !== true);
  const file = list(post?.["attachments"])[index];
  const url = text(file?.["url"]);
  return file && url ? { url, size: Math.max(0, int(file["filesize"])) } : undefined;
}

/** Removes attachment URLs before an answer is handed to the interface. */
export function stripPostUrls(body: unknown): void {
  for (const post of list(record(body)["posts"]))
    for (const file of list(post["attachments"])) delete file["url"];
}
