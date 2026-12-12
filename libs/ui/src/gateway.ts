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

export interface SchoolGateway {
  connect(login: UntisLogin): Promise<void>;
  disconnect(): Promise<void>;
  week(start: number, end: number): Promise<SchoolSummary>;
  absences(start: number, end: number): Promise<SchoolItem[]>;
  messages(): Promise<SchoolItem[]>;
  connectEduvidual(username: string, password: string): Promise<SchoolItem[]>;
  getAutoStart?(): Promise<boolean>;
  setAutoStart?(value: boolean): Promise<void>;
}

export const SCHOOL_GATEWAY = new InjectionToken<SchoolGateway>(
  "Schulpult school gateway",
);
