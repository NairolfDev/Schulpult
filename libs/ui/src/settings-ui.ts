import { rangeSettings } from "./settings-sync-client.ts";

/** Flutter's defaults of the flags the web app shows or carries for other devices. */
export const FLAG_DEFAULTS = {
  mergeDoubleLessons: true,
  showLegend: true,
  preferLongTeacherNames: false,
  gradePromptsEnabled: true,
  haptics: true,
  notifyCancellations: true,
  notifySubstitutions: true,
  notifyRoomChanges: true,
  notifyNewExams: true,
  remindBriefing: false,
  remindNextLesson: false,
  remindExams: true,
  remindHomework: true,
  remindTodos: true,
  remindExcuse: true,
  liveLesson: false,
} as const;
export type FlagKey = keyof typeof FLAG_DEFAULTS;

/** Settings that change the web app itself. */
export const LOCAL_FLAGS = ["mergeDoubleLessons", "showLegend", "preferLongTeacherNames"] as const;
/** Synced for the phone and watch apps; the browser has no effect. */
export const DEVICE_FLAGS = [
  "gradePromptsEnabled", "haptics", "notifyCancellations", "notifySubstitutions", "notifyRoomChanges", "notifyNewExams",
  "remindBriefing", "remindNextLesson", "remindExams", "remindHomework", "remindTodos", "remindExcuse", "liveLesson",
] as const;
export const DEVICE_NUMBERS = ["remindNextLessonLead", "remindExamDays"] as const;
export const DEVICE_TIMES = ["remindBriefingMinutes", "remindEveningMinutes"] as const;
export type NumberKey = (typeof DEVICE_NUMBERS)[number] | (typeof DEVICE_TIMES)[number];

export function flagValue(settings: Partial<Record<FlagKey, unknown>>, key: FlagKey): boolean {
  const value = settings[key];
  return typeof value === "boolean" ? value : FLAG_DEFAULTS[key];
}

/** Always an integer inside Flutter's range, as the sync document stores it. */
export function numberValue(settings: Partial<Record<NumberKey, unknown>>, key: NumberKey): number {
  const range = rangeSettings[key];
  const value = settings[key];
  const number = typeof value === "number" && Number.isFinite(value) ? Math.trunc(value) : range.fallback;
  return Math.min(range.max, Math.max(range.min, number));
}

/** Parses a number or `HH:MM` field; null when it is not a valid value. */
export function parseNumberSetting(key: NumberKey, raw: unknown): number | null {
  const range = rangeSettings[key];
  const time = /^(\d{1,2}):(\d{2})$/.exec(String(raw).trim());
  const value = time ? Number(time[1]) * 60 + Number(time[2]) : String(raw).trim() === "" ? NaN : Number(raw);
  if (!Number.isInteger(value) || (time && Number(time[2]) > 59)) return null;
  return value >= range.min && value <= range.max ? value : null;
}

export function minutesToTime(minutes: number): string {
  return `${String(Math.floor(minutes / 60)).padStart(2, "0")}:${String(minutes % 60).padStart(2, "0")}`;
}
