import { htmlToPlain } from "./edu-extras.ts";
import type { MessageDetail, SchoolItem } from "./gateway";

/** Leser für Nachrichten, Sprechstunden und Dienste von WebUntis. Unbekanntes wird übersprungen, HTML statt JSON ist ein Fehler. */
type Fields = Record<string, unknown>;
const record = (v: unknown): Fields => (v !== null && typeof v === "object" && !Array.isArray(v) ? (v as Fields) : {});
const text = (v: unknown): string => (typeof v === "string" ? v.trim() : typeof v === "number" ? String(v) : "");
const int = (v: unknown): number => {
  const n = typeof v === "string" && v.trim() ? Number(v) : v;
  return typeof n === "number" && Number.isSafeInteger(n) ? n : 0;
};
/** Liste unter einem der Namen, auch in `data`. Weder Liste noch Objekt: keine Antwort dieser Schnittstelle. */
function rows(value: unknown, ...keys: string[]): Fields[] {
  if (value === null || typeof value !== "object") throw new Error("response");
  const data = Array.isArray(value) ? value : ((value as Fields)["data"] ?? value);
  const found = Array.isArray(data) ? data : keys.map((key) => record(data)[key]).find(Array.isArray);
  return ((found as unknown[] | undefined) ?? []).filter((v) => v !== null && typeof v === "object" && !Array.isArray(v)) as Fields[];
}
const person = (v: unknown): string => text(typeof v === "object" ? (record(v)["displayName"] ?? record(v)["name"]) : v);

export interface UntisMessage extends SchoolItem {
  needsConfirmation?: boolean;
  canReply?: boolean;
  hasFiles?: boolean;
}

function message(item: Fields, sender: string, needsConfirmation: boolean): UntisMessage[] {
  const id = int(item["id"]);
  const read = item["isMessageRead"] ?? item["isRead"];
  if (id <= 0) return [];
  return [{
    id,
    title: text(item["subject"]),
    date: text(item["sentDateTime"]),
    description: text(item["contentPreview"] ?? item["content"] ?? item["body"]),
    ...(sender && { sender }),
    ...(typeof read === "boolean" && { isRead: read }),
    needsConfirmation,
    canReply: item["isReplyAllowed"] === true,
    hasFiles: item["hasAttachments"] === true,
  }];
}
const newestFirst = (items: UntisMessage[]) => items.sort((a, b) => String(b.date).localeCompare(String(a.date)));

/** Posteingang samt Nachrichten, die eine Lesebestätigung verlangen. */
export function untisMessages(value: unknown): UntisMessage[] {
  const confirm = rows(value, "readConfirmationMessages").filter(() => !Array.isArray(value) && !Array.isArray(record(value)["data"]));
  const all = new Map<SchoolItem["id"], UntisMessage>();
  for (const item of confirm) for (const m of message(item, person(item["sender"]), true)) all.set(m.id, m);
  for (const item of rows(value, "incomingMessages", "messages", "items", "rows"))
    for (const m of message(item, person(item["sender"]), false)) if (!all.has(m.id)) all.set(m.id, m);
  return newestFirst([...all.values()]);
}

/** Gesendete Nachrichten; `sender` nennt die Empfänger. */
export function sentMessages(value: unknown): UntisMessage[] {
  return newestFirst(
    rows(value, "sentMessages", "messages", "items").flatMap((item) => {
      const to = [item["recipientPersons"], item["recipients"], item["recipientGroups"]].flatMap((v) => (Array.isArray(v) ? v.map(person) : [person(v)]));
      return message(item, [...new Set(to.filter(Boolean))].join(", "), false).map((m) => ({ ...m, isRead: true }));
    }),
  );
}

export interface UntisMessageDetail extends MessageDetail {
  /** Ohne `id` lässt sich die Datei nur in WebUntis öffnen. */
  files?: { id?: string; name: string }[];
  replies?: { sender: string; date: string; text: string }[];
  canReply?: boolean;
}

export const ATTACHMENT_ID = /^[\w-]{1,80}$/;

export function untisMessage(value: unknown): UntisMessageDetail {
  if (value === null || typeof value !== "object") throw new Error("response");
  const item = record(record(value)["data"] ?? value);
  const names = (v: unknown, stored: boolean) =>
    (Array.isArray(v) ? v.map(record) : []).flatMap((file) => {
      const name = text(file["name"] ?? file["fileName"] ?? file["displayName"]), id = text(file["id"]);
      return name ? [{ ...(stored && ATTACHMENT_ID.test(id) && { id }), name }] : [];
    });
  const files = [...names(item["attachments"], false), ...names(item["storageAttachments"], true)];
  return {
    text: text(item["content"] ?? item["body"]),
    sender: person(item["sender"]),
    attachments: files.map((file) => file.name),
    files,
    replies: (Array.isArray(item["replyHistory"]) ? item["replyHistory"].map(record) : []).map((reply) => ({
      sender: person(reply["sender"]),
      date: text(reply["sentDateTime"]),
      text: text(reply["content"] ?? reply["body"]),
    })),
    canReply: item["isReplyAllowed"] === true,
  };
}

export interface UntisPermissions {
  canWrite: boolean;
  showSent: boolean;
  showDrafts: boolean;
  /** Bytes; 0: keine Anhänge. */
  maxFileSize: number;
  maxFileCount: number;
}
export function untisPermissions(value: unknown): UntisPermissions {
  if (value === null || typeof value !== "object") throw new Error("response");
  const p = record(record(value)["data"] ?? value);
  return {
    canWrite: Array.isArray(p["recipientOptions"]) && p["recipientOptions"].length > 0,
    showSent: p["showSentTab"] === true,
    showDrafts: p["showDraftsTab"] === true,
    maxFileSize: Math.max(0, int(p["maxFileSize"])),
    maxFileCount: Math.max(0, int(p["maxFileCount"])),
  };
}

export interface UntisRecipient {
  type: string;
  userId: number;
  name: string;
  detail: string;
}
export function untisRecipients(value: unknown): UntisRecipient[] {
  return rows(value, "recipients", "persons").flatMap((group) =>
    (Array.isArray(group["persons"]) ? group["persons"].map(record) : []).flatMap((p) => {
      const userId = int(p["userId"]), name = person(p);
      const tags = Array.isArray(p["tags"]) ? p["tags"].map(text) : [];
      return userId > 0 && name
        ? [{ type: text(group["type"]), userId, name, detail: [text(p["className"]), ...tags].filter(Boolean).join(", ") }]
        : [];
    }),
  );
}

export const SEND_PATH = "rest/view/v2/messages/users";
export const REPLY_PATH = (id: number) => `rest/view/v2/messages/${id}/reply`;
export const CONFIRM_PATH = (id: number) => `rest/view/v1/messages/${id}/read-confirmation`;

export const sendBody = (subject: string, content: string, recipientUserIds: number[]) => ({
  subject, content, requestConfirmation: false, recipientUserIds, oneDriveAttachments: [], forbidReply: false,
});
export const replyBody = (subject: string, content: string) => ({
  subject: /^re:/i.test(subject) ? subject : `Re: ${subject}`, content, oneDriveAttachments: [],
});

/** Ziel eines Anhangs: nur https, ohne Kopfzeilen, die zur Sitzung gehören. */
export function attachmentTarget(value: unknown): { url: string; headers: Record<string, string> } | null {
  const answer = record(record(value)["data"] ?? value);
  let url: URL;
  try {
    url = new URL(text(answer["downloadUrl"]));
  } catch {
    return null;
  }
  if (url.protocol !== "https:" || url.username || url.password) return null;
  const extra = answer["additionalHeaders"];
  const pairs = Array.isArray(extra)
    ? extra.map(record).map((h) => [text(h["key"] ?? h["name"]), text(h["value"])])
    : Object.entries(record(extra)).map(([key, value]) => [key, text(value)]);
  return {
    url: url.toString(),
    headers: Object.fromEntries(pairs.filter(([key]) => /^[\w-]+$/.test(key) && !/cookie|^host$|untis/i.test(key))),
  };
}

export const unreadMessagesCount = (value: unknown): number => Math.max(0, int(record(record(value)["data"] ?? value)["unreadMessagesCount"]));

export interface OfficeHour {
  teacher: string;
  when: string;
  start: string;
  end: string;
  room: string;
  email?: string;
}
export function officeHourClasses(value: unknown): { id: number; name: string }[] {
  return rows(value, "classes", "klassen").flatMap((row) => {
    const id = int(row["id"]), name = text(row["label"] ?? row["name"] ?? row["displayName"]);
    return id > 0 && name ? [{ id, name }] : [];
  });
}
/** `955` und `2026-12-16T09:55` werden `09:55`. */
const clock = (v: unknown): string => {
  const iso = /T(\d{2}:\d{2})/.exec(text(v));
  if (iso) return iso[1];
  const n = int(v);
  return n > 0 && n < 2400 && n % 100 < 60 ? `${String(Math.floor(n / 100)).padStart(2, "0")}:${String(n % 100).padStart(2, "0")}` : "";
};
export function officeHours(value: unknown): OfficeHour[] {
  return rows(value, "hours", "officeHours", "rows").flatMap((row) => {
    const teacher = person(row["teacherName"] ?? row["displayNameTeacher"]);
    const from = row["startDateTime"] ?? row["startTime"], to = row["endDateTime"] ?? row["endTime"];
    const start = clock(from), email = text(row["email"]);
    if (!teacher || !start) return [];
    return [{
      teacher,
      when: text(row["dayName"]) || (/^\d{4}-\d{2}-\d{2}/.exec(text(from))?.[0] ?? ""),
      start,
      end: clock(to),
      room: text(row["room"] ?? row["displayNameRooms"]),
      ...(email && { email }),
    }];
  });
}

export interface DateRow {
  title: string;
  /** yyyymmdd */
  from: number;
  to?: number;
  text?: string;
}
const day = (v: unknown): number => {
  const n = Number(text(v).slice(0, 10).replaceAll("-", ""));
  return n >= 20000101 && n <= 29991231 ? n : 0;
};
/** Klassendienste und Befreiungen: das Format ist unbestätigt, deshalb zählt nur, was sicher erkannt wird. */
export function dateRows(value: unknown): DateRow[] {
  return rows(value, "classServices", "services", "exemptions", "rows", "items").flatMap((row) => {
    const label = (v: unknown) => htmlToPlain(person(v));
    const from = day(row["startDate"] ?? row["dateFrom"] ?? row["date"]), to = day(row["endDate"] ?? row["dateTo"]);
    const title = label(row["name"] ?? row["serviceName"] ?? row["studentName"] ?? row["student"]);
    const more = label(row["text"] ?? row["note"]) || label(row["reason"] ?? row["reasonName"]);
    if (!from || !(title || more)) return [];
    return [{ title: title || more, from, ...(to && to !== from && { to }), ...(title && more && { text: more }) }];
  });
}
/** Klassenbucheinträge, wenn die gewohnte Abfrage gesperrt ist. */
export function classRows(value: unknown): DateRow[] {
  return rows(value, "classRegEvents", "classregevents", "events", "rows").flatMap((row) => {
    const from = day(row["date"] ?? row["startDate"]), more = htmlToPlain(text(row["text"] ?? row["reason"]));
    const title = person(row["subject"]) || person(row["categoryName"] ?? row["category"]);
    return from && (title || more) ? [{ title: title || more, from, ...(title && more && { text: more }) }] : [];
  });
}
