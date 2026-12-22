import { InjectionToken } from "@angular/core";
import type { CallParams } from "./calls";
import type { CacheStore } from "./school-cache";

export interface UntisLogin {
  server: string;
  school: string;
  username: string;
  password: string;
}

export interface SchoolItem {
  id: string | number;
  title: string;
  date?: number | string | null;
  description?: string;
  endDate?: number | null;
  startTime?: number | null;
  endTime?: number | null;
  isExcused?: boolean | null;
  excuseStatus?: string;
  deadline?: string | number | null;
  /** Messages: false while unread. Missing when the source does not tell. */
  isRead?: boolean;
  /** Eduvidual courses: completion progress 0 to 100, when tracked. */
  progress?: number;
  /** Messages: who sent it. */
  sender?: string;
}

/** Teacher, room or class of a lesson; `orgName` is the planned entry that was replaced. */
export interface LessonEntity {
  name: string;
  longName?: string;
  orgName?: string;
}

export interface CourseSection {
  id: number;
  title: string;
  description: string;
  modules: { id: number; title: string; description: string; type: string }[];
}

export interface Lesson {
  id: number;
  date: number;
  startTime: number;
  endTime: number;
  subjects: LessonEntity[];
  rooms: LessonEntity[];
  teachers: LessonEntity[];
  classes?: LessonEntity[];
  code?: string | null;
  /** WebUntis lesson type, e.g. `ex` for an exam. */
  lstype?: string | null;
  substText?: string | null;
  /** Topic of the lesson (Lehrstoff). */
  lessonText?: string | null;
  info?: string | null;
  studentGroup?: string | null;
}

export interface SchoolSummary {
  lessons: Lesson[];
  exams: SchoolItem[];
  homeworks: SchoolItem[];
  /** The school does not allow these parts. */
  unavailable?: ("exams" | "homeworks")[];
  /** These parts could not be loaded this time (network, server); never "empty". */
  failed?: ("exams" | "homeworks")[];
  /** Set by the cache: load time of parts kept from an earlier answer. */
  savedAt?: { exams?: number; homeworks?: number };
}

/** Full text of one message; opening it marks it as read at the school. */
export interface MessageDetail {
  text: string;
  sender: string;
  attachments: string[];
}

/** Saved login without its password (desktop). */
export interface SavedLogin {
  id: string;
  server: string;
  school: string;
  username: string;
}

/** Raw WebUntis answers for the planner; a part is `null` when the school does not allow it. */
export interface PlannerData {
  exams: unknown;
  grades: unknown;
  classbook: unknown;
}

export interface DocumentSyncReport {
  downloaded: number;
  notes: number;
  unchanged: number;
  skipped: number;
  failed: number;
}

/** Desktop: saved choices of the documents folder. */
export interface DocumentSettings {
  folder: string | null;
  limitMb: number;
  limits: number[];
  /** Seconds since 1970 of the last finished sync. */
  lastSync: number | null;
  /** The platform can set up `<Documents>/Schulpult` without asking. */
  hasDefault: boolean;
}

export interface AbsenceContext {
  schoolYear: unknown;
  timegrid: unknown;
  holidays: unknown;
}

export interface AbsenceReport {
  startDate: number;
  endDate: number;
  startTime: number;
  endTime: number;
  reason: "Krankheit" | "Arzttermin" | "Privater Grund";
  note: string;
}

export type EduDetail =
  | "assignments"
  | "submission"
  | "forums"
  | "discussions"
  | "posts"
  | "quizzes"
  | "attempts"
  | "grades"
  /** Upcoming events of all courses; the id is ignored (pass 1). */
  | "calendar";

export interface EduFileAdd {
  name: string;
  bytes: number[];
}

/** One downloadable file of a course module. The URL stays inside the gateway. */
export interface EduMaterial {
  moduleId: number;
  /** Position among the file entries of the module. */
  index: number;
  name: string;
  size: number;
  mime: string;
}

export interface EduForumPost {
  kind: "topic" | "reply";
  scopeId: number;
  id: number;
  subject: string;
  text: string;
}

/** Topic, homework and attachments of one lesson (WebUntis calendar entry). */
export interface LessonInfo {
  topic: string;
  homework: string[];
  notes: string;
  attachments: { name: string; url: string }[];
}

/** One result of the public WebUntis school search. */
export interface SchoolHit {
  server: string;
  loginName: string;
  displayName: string;
  address: string;
}

/** Master data entity (teacher=2, class=1, room=4, subject=3). */
export interface MasterEntity {
  id: number;
  name: string;
  longName?: string;
  type: 1 | 2 | 3 | 4;
  /** Nur Fächer: Farbe der Schule als `RRGGBB`, leer wenn sie keine hat. */
  color?: string;
}

export interface TimegridSlot {
  name?: string;
  startTime: number;
  endTime: number;
}

export interface MasterData {
  rooms: MasterEntity[];
  teachers: MasterEntity[];
  classes: MasterEntity[];
  subjects: MasterEntity[];
  timegrid: TimegridSlot[];
}

/** Schalter und Nummern aus der Site-Info von Eduvidual. */
export interface EduSite {
  userId: number;
  functions: string[];
}

/**
 * Etappe 3: `eduRead`, `eduSend`, `untisRead` und `untisSend` nehmen nur Aufrufe aus calls.json an. Fehler haben die
 * Form von `CallFailure`; ein Schreibaufruf wird nie wiederholt, eine verlorene Antwort heißt `uncertain`.
 */
export interface SchoolGateway {
  eduRead?(fn: string, params: CallParams): Promise<unknown>;
  eduSend?(fn: string, params: CallParams): Promise<unknown>;
  eduSite?(): Promise<EduSite>;
  /** Bild aus Eduvidual-HTML, höchstens 5 MB. */
  eduImage?(url: string): Promise<Uint8Array>;
  /** Mit dem Zugang aus der Anmeldung im Browser verbinden. */
  connectEduvidualToken?(token: string, remember?: boolean): Promise<{ username: string; courses: SchoolItem[] }>;
  untisRead?(path: string, query?: CallParams): Promise<unknown>;
  /** Mit `files` als multipart, sonst als JSON. */
  untisSend?(path: string, body: unknown, files?: EduFileAdd[]): Promise<unknown>;
  /** Anhang einer Nachricht, höchstens 25 MiB; ohne Sitzungsdaten vom Speicherdienst geladen. */
  untisAttachment?(id: string): Promise<Uint8Array>;
  untisSelf?(): Promise<{ personId: number; classId: number }>;
  /** Public WebUntis school search; missing where the platform cannot reach it. */
  searchSchools?(query: string): Promise<SchoolHit[]>;
  connect(login: UntisLogin, remember?: boolean): Promise<void>;
  connectSaved?(): Promise<boolean>;
  /** Desktop: who signs in automatically; known before the school server answers. */
  savedLogin?(): Promise<SavedLogin | null>;
  /** Where saved school data lives; the browser uses IndexedDB when missing. */
  readonly cacheStore?: CacheStore;
  profileId(): Promise<string | null>;
  /** `keepSaved` (desktop): keeps the saved logins of the profiles for a later switch. */
  disconnect(keepSaved?: boolean): Promise<void>;
  /** Desktop: signs in with the login saved in the system keychain for this profile; false when none. */
  connectProfile?(id: string): Promise<boolean>;
  /** Desktop: removes the saved logins of one profile from the system keychain. */
  forgetProfile?(id: string): Promise<void>;
  week(start: number, end: number): Promise<SchoolSummary>;
  /** Optional master data (rooms, teachers, classes, subjects, timegrid). */
  masterData?(): Promise<MasterData>;
  /** Optional timetable for another element (class=1, teacher=2, subject=3, room=4). */
  timetableFor?(elementType: number, elementId: number, start: number, end: number): Promise<Lesson[]>;
  /** Exams with grades, grade list and class book between two `yyyymmdd` days. */
  plannerData?(start: number, end: number): Promise<PlannerData>;
  absences(start: number, end: number): Promise<SchoolItem[]>;
  absenceContext(): Promise<AbsenceContext>;
  reportAbsence(report: AbsenceReport): Promise<void>;
  messages(): Promise<SchoolItem[]>;
  messageDetail?(id: number): Promise<MessageDetail>;
  /** "News of the day" of the school for a `yyyymmdd` day: title is the subject, description the text (may hold HTML). */
  news?(date: number): Promise<SchoolItem[]>;
  /** Topic, homework and attachments of a lesson; null when the school does not offer them. */
  lessonInfo?(lesson: Lesson): Promise<LessonInfo | null>;
  connectEduvidual(
    username: string,
    password: string,
    remember?: boolean,
  ): Promise<SchoolItem[]>;
  restoreEduvidual?(): Promise<{
    username: string;
    courses: SchoolItem[];
  } | null>;
  disconnectEduvidual?(): Promise<void>;
  /** Browser: the token was rejected; drop it from memory (nothing else is removed). */
  eduSessionEnded?(): Promise<void>;
  courseContents(id: number): Promise<CourseSection[]>;
  /** Sections and files of a course from one single request; `raw` is that answer for `courseItems`, never saved. */
  eduCourse?(id: number): Promise<{ sections: CourseSection[]; files: EduMaterial[]; raw?: unknown }>;
  eduDetail(kind: EduDetail, id: number): Promise<unknown>;
  eduCourseFiles?(courseId: number): Promise<EduMaterial[]>;
  /** Raw file content, at most 25 MiB. */
  eduFile?(courseId: number, moduleId: number, index: number): Promise<Uint8Array>;
  /** Attachment of a forum post, at most 25 MiB. */
  eduPostFile?(discussionId: number, postId: number, index: number): Promise<Uint8Array>;
  eduPostForum(post: EduForumPost): Promise<void>;
  eduNotifications(): Promise<unknown>;
  eduMarkRead(id: number): Promise<void>;
  eduSaveDraft(
    courseId: number,
    assignmentId: number,
    text: string,
  ): Promise<void>;
  eduAddFirstFile?(courseId: number, assignmentId: number, name: string, bytes: number[]): Promise<void>;
  /** Final file list: kept existing names plus new files. Never submits. */
  eduSetFiles?(courseId: number, assignmentId: number, keep: string[], added: EduFileAdd[]): Promise<void>;
  /** Removes all files of the draft, including the last one. Never submits. */
  eduClearFiles?(courseId: number, assignmentId: number): Promise<void>;
  eduSubmit(
    courseId: number,
    assignmentId: number,
    expectedStatement: string | null,
  ): Promise<void>;
  /** Desktop only: version of the running app, for the update notice. */
  appVersion?(): Promise<string>;
  /** Desktop only: opens a release page or another http(s) link in the system browser. */
  openExternal?(url: string): Promise<void>;
  /** Desktop only: system notification (the browser uses the Notification API). */
  notify?(title: string, body: string): Promise<void>;
  /** Desktop only: language of the native menu. */
  setLanguage?(code: "de" | "en"): Promise<void>;
  getAutoStart?(): Promise<boolean>;
  setAutoStart?(value: boolean): Promise<void>;
  /** `onlyIfDue`: the timer; never asks for a folder and waits for the interval. */
  syncDocuments?(onlyIfDue?: boolean): Promise<DocumentSyncReport | null>;
  documentsSettings?(): Promise<DocumentSettings>;
  setDocumentsFolder?(mode: "choose" | "default" | "none"): Promise<DocumentSettings>;
  setDocumentsLimit?(mb: number): Promise<DocumentSettings>;
}

export const SCHOOL_GATEWAY = new InjectionToken<SchoolGateway>(
  "Schulpult school gateway",
);
