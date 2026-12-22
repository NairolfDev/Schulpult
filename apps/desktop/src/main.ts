import { bootstrapApplication } from "@angular/platform-browser";
import { getVersion } from "@tauri-apps/api/app";
import { invoke } from "@tauri-apps/api/core";
import { listen } from "@tauri-apps/api/event";
import { SCHOOL_GATEWAY, SchoolShell, lessonRange, parseSchools } from "@schulpult/ui";
import type {
  AbsenceReport,
  AbsenceContext,
  CacheStore,
  SchoolGateway,
  UntisLogin,
  SchoolSummary,
  SchoolItem,
  DocumentSyncReport,
  DocumentSettings,
  CourseSection,
  EduDetail,
  EduMaterial,
  EduSite,
  Lesson,
  MasterData,
  PlannerData,
  LessonInfo,
  MessageDetail,
  Saved,
  SavedLogin,
} from "@schulpult/ui";

/** Lokaler Speicher als Dateien im App-Ordner; Passwörter bleiben im Schlüsselspeicher. */
const cacheStore: CacheStore = {
  get: (scope, key) => invoke<Saved | null>("cache_get", { scope, key }),
  set: (scope, key, entry) => invoke<void>("cache_set", { scope, key, entry }),
  delete: (scope, key) => invoke<void>("cache_delete", { scope, key }),
  clear: (scope) => invoke<void>("cache_clear", { scope }),
  size: () => invoke<number>("cache_size"),
};
const eduCourse = (id: number) =>
  invoke<{ sections: CourseSection[]; files: EduMaterial[]; raw?: unknown }>("edu_course", { id });

const gateway: SchoolGateway = {
  cacheStore,
  savedLogin: () => invoke<SavedLogin | null>("saved_login"),
  searchSchools: async (query: string) => parseSchools(await invoke<unknown>("search_schools", { query })),
  connect: (login: UntisLogin, remember = false) =>
    invoke<void>("connect", { login, remember }),
  connectSaved: () => invoke<boolean>("connect_saved"),
  profileId: () => invoke<string | null>("profile_id"),
  disconnect: (keepSaved = false) => invoke<void>("disconnect", { keepSaved }),
  connectProfile: (id: string) => invoke<boolean>("connect_profile", { id }),
  forgetProfile: (id: string) => invoke<void>("forget_profile", { id }),
  week: (start: number, end: number) =>
    invoke<SchoolSummary>("week", { start, end }),
  masterData: () => invoke<MasterData>("master_data"),
  timetableFor: (elementType: number, elementId: number, start: number, end: number) =>
    invoke<Lesson[]>("timetable_for", { elementType, elementId, start, end }),
  absenceContext: () => invoke<AbsenceContext>("absence_context"),
  plannerData: (start: number, end: number) =>
    invoke<PlannerData>("planner_data", { start, end }),
  absences: (start: number, end: number) =>
    invoke<SchoolItem[]>("absences", { start, end }),
  reportAbsence: (report: AbsenceReport) =>
    invoke<void>("report_absence", { report }),
  messages: () => invoke<SchoolItem[]>("messages"),
  messageDetail: (id: number) => invoke<MessageDetail>("message_detail", { id }),
  news: (date: number) => invoke<SchoolItem[]>("news", { date }),
  lessonInfo: (lesson) => {
    const { start, end } = lessonRange(lesson);
    return invoke<LessonInfo | null>("lesson_info", { start, end });
  },
  appVersion: () => getVersion(),
  openExternal: (url: string) => invoke<void>("open_external", { url }),
  notify: (title: string, body: string) => invoke<void>("notify", { title, body }),
  setLanguage: (code) => invoke<void>("set_menu_language", { code }),
  getAutoStart: () => invoke<boolean>("autostart_enabled"),
  setAutoStart: (value: boolean) =>
    invoke<void>("set_autostart", { enabled: value }),
  connectEduvidual: (username: string, password: string, remember = false) =>
    invoke<SchoolItem[]>("connect_eduvidual", { username, password, remember }),
  restoreEduvidual: () =>
    invoke<{ username: string; courses: SchoolItem[] } | null>(
      "restore_eduvidual",
    ),
  disconnectEduvidual: () => invoke<void>("disconnect_eduvidual"),
  courseContents: async (id: number) => (await eduCourse(id)).sections,
  eduCourseFiles: async (id: number) => (await eduCourse(id)).files,
  eduCourse,
  eduFile: async (courseId, moduleId, index) =>
    new Uint8Array(
      await invoke<ArrayBuffer>("edu_file", { courseId, moduleId, index }),
    ),
  eduDetail: (kind: EduDetail, id: number) =>
    invoke<unknown>("edu_detail", { kind, id }),
  eduPostFile: async (discussionId, postId, index) =>
    new Uint8Array(
      await invoke<ArrayBuffer>("edu_post_file", { discussionId, postId, index }),
    ),
  eduPostForum: (post) => invoke<void>("edu_post_forum", { post }),
  eduNotifications: () => invoke<unknown>("edu_notifications"),
  eduMarkRead: (id) => invoke<void>("edu_mark_read", { id }),
  eduSaveDraft: (courseId, assignmentId, text) =>
    invoke<void>("edu_save_draft", { courseId, assignmentId, text }),
  eduAddFirstFile: (courseId, assignmentId, name, bytes) =>
    invoke<void>("edu_add_first_file", { courseId, assignmentId, name, bytes }),
  eduSetFiles: (courseId, assignmentId, keep, added) =>
    invoke<void>("edu_set_files", {
      courseId,
      assignmentId,
      keep,
      added: added.map((file) => [file.name, file.bytes]),
    }),
  eduClearFiles: (courseId, assignmentId) =>
    invoke<void>("edu_clear_files", { courseId, assignmentId }),
  eduSubmit: (courseId, assignmentId, expectedStatement) =>
    invoke<void>("edu_submit", { courseId, assignmentId, expectedStatement }),
  eduRead: (fn, params) => invoke<unknown>("edu_read", { function: fn, params }),
  eduSend: (fn, params) => invoke<unknown>("edu_send", { function: fn, params }),
  eduSite: () => invoke<EduSite>("edu_site"),
  eduImage: async (url) => new Uint8Array(await invoke<ArrayBuffer>("edu_image", { url })),
  connectEduvidualToken: (token, remember = false) =>
    invoke<{ username: string; courses: SchoolItem[] }>("connect_eduvidual_token", { token, remember }),
  untisSelf: () => invoke<{ personId: number; classId: number }>("untis_self"),
  untisRead: (path, query = {}) => invoke<unknown>("untis_read", { path, query }),
  untisSend: (path, body, files) =>
    invoke<unknown>("untis_send", { path, body, files: files?.map((file) => [file.name, file.bytes]) ?? null }),
  untisAttachment: async (id) => new Uint8Array(await invoke<ArrayBuffer>("untis_attachment", { id })),
  syncDocuments: (onlyIfDue = false) =>
    invoke<DocumentSyncReport | null>("sync_documents", { onlyIfDue }),
  documentsSettings: () => invoke<DocumentSettings>("documents_settings"),
  setDocumentsFolder: (mode) => invoke<DocumentSettings>("set_documents_folder", { mode }),
  setDocumentsLimit: (mb) => invoke<DocumentSettings>("set_documents_limit", { mb }),
};

// The native menu sends its commands to the shared shell.
void listen<string>("schulpult-command", (event) =>
  window.dispatchEvent(
    new CustomEvent("schulpult-command", { detail: event.payload }),
  ),
);

// The Rust backend keeps ticking in the tray while the window is hidden.
void listen("schulpult-remind", () =>
  window.dispatchEvent(new CustomEvent("schulpult-remind")),
);

bootstrapApplication(SchoolShell, {
  providers: [{ provide: SCHOOL_GATEWAY, useValue: gateway }],
}).catch((error: unknown) =>
  console.error("Desktop-Oberfläche konnte nicht starten:", error),
);
