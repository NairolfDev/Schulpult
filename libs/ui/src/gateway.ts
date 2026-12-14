import { InjectionToken } from "@angular/core";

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
  subjects: { name: string }[];
  rooms: { name: string }[];
  teachers: { name: string }[];
  code?: string | null;
}

export interface SchoolSummary {
  lessons: Lesson[];
  exams: SchoolItem[];
  homeworks: SchoolItem[];
  unavailable?: ("exams" | "homeworks")[];
}

export interface DocumentSyncReport {
  downloaded: number;
  notes: number;
  unchanged: number;
  skipped: number;
  failed: number;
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
  | "grades";

export interface EduFileAdd {
  name: string;
  bytes: number[];
}

export interface EduForumPost {
  kind: "topic" | "reply";
  scopeId: number;
  id: number;
  subject: string;
  text: string;
}

export interface SchoolGateway {
  connect(login: UntisLogin, remember?: boolean): Promise<void>;
  connectSaved?(): Promise<boolean>;
  profileId(): Promise<string | null>;
  disconnect(): Promise<void>;
  week(start: number, end: number): Promise<SchoolSummary>;
  absences(start: number, end: number): Promise<SchoolItem[]>;
  absenceContext(): Promise<AbsenceContext>;
  reportAbsence(report: AbsenceReport): Promise<void>;
  messages(): Promise<SchoolItem[]>;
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
  courseContents(id: number): Promise<CourseSection[]>;
  eduDetail(kind: EduDetail, id: number): Promise<unknown>;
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
  eduSubmit(
    courseId: number,
    assignmentId: number,
    expectedStatement: string | null,
  ): Promise<void>;
  getAutoStart?(): Promise<boolean>;
  setAutoStart?(value: boolean): Promise<void>;
  syncDocuments?(): Promise<DocumentSyncReport | null>;
}

export const SCHOOL_GATEWAY = new InjectionToken<SchoolGateway>(
  "Schulpult school gateway",
);
