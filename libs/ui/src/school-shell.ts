import {
  absenceCalendar,
  absenceStamp,
  absenceLevel,
  absenceUnits,
  absenceMinutes,
  gaugeDash,
  GAUGE_COLORS,
  type AbsenceCalendar,
} from "./absence-calendar";
import { ActivityView } from "./activity-view";
import { CourseView } from "./course-view";
import { forumPage, type CourseItem } from "./edu-course";
import { EduDraftStore } from "./edu-drafts";
import { EduSsoView } from "./edu-sso-view";
import { LocalDrafts } from "./local-drafts";
import { MessagesView } from "./messages-view";
import { openLink, saveFile } from "./open-link";
import { QuizView } from "./quiz-view";
import { SchoolExtrasView } from "./school-extras-view";
import { eduExtras, opensHere, untisExtras, type Area } from "./super-resources";
import type { UntisMessage } from "./untis-extras";
import type { EduEvent, EduPostFile } from "./edu-extras";
import {
  FORUM_PAGE,
  eduResources,
  migrateEdu,
  type EduCourse,
  type EduCourses,
  type EduGroupKind,
  type EduNotifications,
} from "./edu-resources";
import { LiveData, schoolResources, shiftDay, weeksAround, type Live } from "./cached-gateway";
import { failureOf, filePrefetchAllowed, FILE_PREFETCH_DEFAULT, type Failure, type FilePrefetch, type LoadState } from "./cache-policy";
import { SchoolCache, browserStore, type RefreshOptions } from "./school-cache";
import { buildIcs } from "./ics";
import { eduErrorCode, browserStorageInfo, effectiveLimit, requestPersistence } from "./edu-session";
import { EduvidualCache, type EduDetailRow, type EduGroupRow, type EduNotification } from "./eduvidual-cache";
import { EduSubmissionEditor } from "./edu-submission-editor";
import { PersonalPanel } from "./personal-panel";
import { shellWords } from "./shell-words";
import { DayList } from "./day-list";
import { LookPicker } from "./look-picker";
import { LOOK_KEYS, lookColors, lookOf, lookVars, subjectPair, subjectVars, type Look, type LookMode } from "./looks";
import { NowBlock } from "./now-block";
import { nowState } from "./now-state";
import { WeekGrid, weekFits } from "./week-grid";
import {
  greetingKey,
  initials,
  isoWeek,
  layoutWeek,
  type GridLayout,
} from "./shell-model";
import { ExamPlanner } from "./exam-planner";
import { GradesView } from "./grades-view";
import { SearchRoomsView } from "./search-rooms-view";
import { importChanges, pendingPrompts } from "./grade-import";
import type { PromptLesson } from "./grade-import";
import { PersonalWorkspace } from "./personal-workspace";
import { ProfileRegistry, type KnownProfile } from "./profile-registry";
import {
  EduFileStore,
  MAX_MATERIAL_BYTES,
  MAX_TOTAL_BYTES,
  indexedDbKv,
  type FileKv,
} from "./edu-files";
import { menuCommand, shortcutFor, type ShortcutCommand } from "./shortcuts";
import {
  entityLabel,
  lessonKind,
  mergeDoubles,
  nextHoliday,
  replaced,
  unreadCount,
  upcomingChanges,
  type HolidayInfo,
  type LessonKind,
} from "./lesson-info";
import { emptySources, grouped, search, type SearchHit, type SearchSources } from "./search";
import {
  DEVICE_FLAGS,
  DEVICE_NUMBERS,
  DEVICE_TIMES,
  LOCAL_FLAGS,
  flagValue,
  minutesToTime,
  numberValue,
  parseNumberSetting,
  type FlagKey,
  type NumberKey,
} from "./settings-ui";
import { LOOKAHEAD_DAYS, REMIND_INTERVAL_MS, dueDeadlines, dueReminders, mergeSummaries, unseen, type Reminder } from "./reminders";
import { NATIVE_RELEASES_API, newerNativeRelease, type ReleaseNotice } from "./update-check";
import { validAbsenceReport } from "./absence-validation";
import {
  buildExcuseHtml,
  excuseFileName,
  type ExcuseLang,
  type ExcuseProfile,
} from "./excuse-document";
import { CommonModule, DOCUMENT } from "@angular/common";
import {
  ChangeDetectorRef,
  Component,
  DestroyRef,
  type DoCheck,
  inject,
} from "@angular/core";
import { FormsModule } from "@angular/forms";
import {
  SCHOOL_GATEWAY,
  AbsenceContext,
  AbsenceReport,
  EduMaterial,
  EduSite,
  MessageDetail,
  SavedLogin,
  SchoolGateway,
  SchoolItem,
  CourseSection,
  EduDetail,
  EduForumPost,
  DocumentSyncReport,
  SchoolSummary,
  Lesson,
  LessonInfo,
  MasterData,
  UntisLogin,
  PlannerData,
  DocumentSettings,
  SchoolHit,
} from "./gateway";
import {
  ABSENCE_THRESHOLD,
  EXCUSE_DEADLINE,
  START_TABS,
  homeCardOrder,
  homeHiddenCards,
  SETTINGS_SYNC,
  clampSetting,
  type StartTab,
  type SyncSettings,
} from "./settings-sync";

type View =
  | "home"
  | "timetable"
  | "exams"
  | "homeworks"
  | "grades"
  | "planner"
  | "search"
  | "absences"
  | "messages"
  | "eduvidual"
  | "officehours"
  | "services"
  | "settings";
type Lang = "de" | "en";
type ObStep = "welcome" | "look" | "school" | "login" | "edu" | "account" | "done";
const noSummary: SchoolSummary = { lessons: [], exams: [], homeworks: [] };
const noItems: SchoolItem[] = [];
const noRows: never[] = [];
const onlyEdu: View[] = ["eduvidual"];
/** Zuletzt benutztes Profil dieses Geräts; „Abmelden“ löscht den Eintrag. */
const openProfileKey = "schulpult.open.v1";

/** Was eine Seite oder Karte über ihre Daten sagt. */
interface Shown {
  state: LoadState;
  at?: number;
  failure: Failure | null;
  retry: () => void;
}
const preferencesKey = "schulpult-native.settings.v1";
const words = {
  de: {
    home: "Startseite",
    timetable: "Stundenplan",
    exams: "Prüfungen",
    homeworks: "Hausübungen",
    grades: "Noten",
    planner: "Planer",
    plannerHint:
      "Eigene Aufgaben, Lernplan und private Notizen für dieses Schulprofil.",
    plannerUnavailable:
      "Die lokalen Profildaten konnten nicht geöffnet werden.",
    completedHomework: "Hausübung erledigt",
    lessonNote: "Stundennotiz",
    subjectNote: "Fachnotiz",
    saveLessonNote: "Notiz speichern",
    closeLessonNote: "Schließen",
    absences: "Fehlzeiten",
    messages: "Nachrichten",
    officehours: "Sprechstunden",
    services: "Dienste",
    eduvidual: "Eduvidual",
    settings: "Einstellungen",
    welcome: "Willkommen bei Schulpult",
    rememberLogin: "Auf diesem Gerät angemeldet bleiben",
    vaultError:
      "Der System-Schlüsselbund ist nicht verfügbar. Bitte prüfe ihn und versuche es erneut.",
    loginTitle: "Bei WebUntis anmelden",
    loginIntro:
      "Verbinde deinen Schulaccount, um deinen Stundenplan und aktuelle Einträge zu sehen.",
    server: "Server",
    school: "Schule",
    username: "Benutzername",
    password: "Passwort",
    connect: "Verbinden",
    connecting: "Verbindung wird hergestellt …",
    serverHint: "Zum Beispiel: server.webuntis.com",
    schoolHint: "Schulname in WebUntis",
    logout: "Abmelden",
    refresh: "Aktualisieren",
    refreshing: "Wird geladen …",
    retry: "Erneut versuchen",
    week: "Schulwoche",
    previous: "Vorherige Woche",
    next: "Nächste Woche",
    today: "Heute",
    thisWeek: "Diese Woche",
    weekOverview: "Deine Woche",
    weekHint: "Dein Stundenplan für die ausgewählte Woche.",
    lessons: "Stunden",
    noLessons: "Für diese Woche sind keine Stunden vorhanden.",
    noDayLessons: "Keine Stunden",
    noItems: "Hier gibt es gerade keine Einträge.",
    noDescription: "Keine weiteren Angaben",
    upcomingExams: "Prüfungen",
    upcomingTasks: "Hausübungen",
    viewAll: "Ansehen",
    overviewHint: "Ein Überblick über die ausgewählte Woche.",
    examsHint: "Prüfungen in der ausgewählten Woche.",
    homeworksHint: "Hausübungen in der ausgewählten Woche.",
    absencesHint: "Fehlzeiten im aktuellen Schuljahr.",
    absenceYearFallback: "Geschätztes Schuljahr: 1. September bis 15. Juli",
    absenceGridFallback: "Ersatzberechnung: 08:00–17:00, 50 Minuten je Stunde",
    absenceHolidaysUnavailable:
      "Ferientermine nicht verfügbar; Stunden können zu hoch sein.",
    absenceUnitsLabel: "Fehlstunden",
    absenceThreshold: "Warngrenze (Standard)",
    absenceMinutes: "Unentschuldigte Minuten",
    absenceFilter: "Status",
    absenceAll: "Alle",
    absenceOpen: "Offen",
    absenceExcused: "Entschuldigt",
    absenceUnknown: "Unbekannt",
    absenceExport: "CSV exportieren",
    excuseTitle: "Entschuldigung drucken",
    excuseScope: "Inhalt",
    excuseScopeAll: "Alle Abwesenheiten",
    excuseScopeOpen: "Nur offene",
    excuseScopeBlank: "Leeres Formular",
    excuseName: "Name",
    excuseClass: "Klasse",
    excuseTeacher: "Klassenlehrkraft",
    excuseSchool: "Schule",
    excuseAddress: "Adresse der Schule",
    excuseSelf: "Eigenberechtigt (volljährig)",
    excuseReason: "Grund (leer = Grund aus WebUntis)",
    excuseLang: "Sprache des Formulars",
    excusePrint: "Drucken / als PDF speichern",
    excuseDay: "Für diesen Tag drucken",
    excuseFailed: "Das Formular konnte nicht geöffnet werden.",
    absenceDeadline: "Frist",
    absenceOverdue: "Überfällig",
    absenceDefaultDeadline: "Geschätzte Frist",
    reportTitle: "Fehlzeit melden",
    from: "Von",
    until: "Bis",
    wholeDay: "Ganzt\u00e4gig",
    reason: "Grund",
    note: "Notiz (optional)",
    illness: "Krankheit",
    doctor: "Arzttermin",
    privateReason: "Privater Grund",
    submitReport: "Fehlzeit melden",
    reportSuccess: "Die Fehlzeit wurde gemeldet.",
    reportPermission: "Die Schule erlaubt diese Meldung nicht.",
    reportFailure:
      "Die Meldung konnte nicht best\u00e4tigt werden. Bitte vor erneutem Senden in WebUntis pr\u00fcfen.",
    reportInvalid: "Bitte Zeitraum und Angaben pr\u00fcfen.",
    messagesHint: "Deine Nachrichten aus WebUntis.",
    eduHint:
      "Verbinde deinen Eduvidual-Account, um verfügbare Einträge abzurufen.",
    eduRemember: "Auf diesem Gerät angemeldet bleiben",
    eduConnectionStatus: "Verbunden",
    eduOffline: "Lokal gespeicherte Kurse",
    eduSaved: "Lokal gespeichert",
    eduReconnect: "Zum Aktualisieren erneut anmelden.",
    eduSessionExpired: "Die Eduvidual-Sitzung ist abgelaufen oder wurde widerrufen. Gespeicherte Inhalte bleiben lesbar; bitte erneut anmelden.",
    eduOpenSaved: "Gespeicherte Eduvidual-Übersicht öffnen",
    eduSavedHint: "Ohne WebUntis, nur lesend und mit dem Stand der letzten Anmeldung.",
    eduBackToLogin: "Mit WebUntis anmelden",
    eduLastSync: "Letzter Abgleich",
    eduDisconnect: "Verbindung trennen",
    eduDisconnectConfirm:
      "Eduvidual-Verbindung sowie gespeicherte Daten und Zugangsdaten für dieses Schulprofil entfernen?",
    eduAuthError: "Anmeldung fehlgeschlagen. Bitte Zugangsdaten prüfen.",
    eduNetworkError: "Eduvidual ist nicht erreichbar. Bitte Verbindung prüfen.",
    eduMaintenanceError: "Eduvidual ist derzeit nicht verfügbar.",
    eduDeniedError: "Eduvidual verweigert den Zugriff.",
    eduTitle: "Eduvidual verbinden",
    eduConnected: "Eduvidual-Einträge",
    eduDetails: "Kursaktivitäten",
    eduAssignments: "Aufgaben",
    eduForums: "Foren",
    eduQuizzes: "Tests",
    eduGrades: "Bewertungen",
    eduUnavailable:
      "Dieser Bereich konnte nicht geladen werden oder ist nicht freigegeben.",
    eduShow: "Anzeigen",
    eduStatus: "Abgabestatus",
    eduPosts: "Beiträge",
    eduDiscussions: "Diskussionen",
    eduPinned: "Angeheftet",
    eduNewTopic: "Neues Thema",
    eduReply: "Antworten",
    eduForumSubject: "Betreff",
    eduForumText: "Beitrag",
    eduForumSend: "Beitrag senden",
    eduCancel: "Abbrechen",
    eduPostSent: "Beitrag gesendet.",
    eduWritePermission: "Eduvidual erlaubt diese Aktion derzeit nicht.",
    eduPostUnconfirmed:
      "Eduvidual hat das Senden nicht bestätigt. Prüfe das Forum vor einem erneuten Versuch.",
    eduNotifications: "Eduvidual-Mitteilungen",
    eduUnread: "Ungelesen",
    eduMarkRead: "Als gelesen markieren",
    eduReadUnconfirmed:
      "Eduvidual hat die Änderung nicht bestätigt. Aktualisiere die Mitteilungen.",
    eduAttempts: "Versuche",
    eduCalendar: "Kalender",
    eduProgress: (n: number) => `Fortschritt ${n} %`,
    eduFeedbackGrade: (g: string) => `Bewertung: ${g}`,
    eduFeedbackComment: (c: string) => `Kommentar der Lehrkraft: ${c}`,
    eduSubmittedAt: (d: string) => `Abgegeben am ${d}`,
    eduAttemptNo: (n: number) => `Versuch ${n}`,
    eduStateOpen: "Noch nichts abgegeben",
    eduStateDraft: "Entwurf gespeichert, noch nicht abgegeben",
    eduStateSubmitted: "Abgegeben",
    eduStateReopened: "Zur Überarbeitung geöffnet",
    eduAttemptInprogress: "Läuft",
    eduAttemptOverdue: "Überfällig",
    eduAttemptFinished: "Beendet",
    eduAttemptAbandoned: "Abgebrochen",
    eduQuizOpens: (d: string) => `Öffnet ${d}`,
    eduQuizCloses: (d: string) => `Schließt ${d}`,
    eduQuizLimit: (m: number) => `Zeitlimit ${m} Min.`,
    eduQuizAllowed: (n: number) => (n === 0 ? "Beliebig viele Versuche" : n === 1 ? "1 Versuch erlaubt" : `${n} Versuche erlaubt`),
    eduQuizMaxGrade: (n: number) => `Höchstnote ${n}`,
    eduQuizPoints: (n: number) => `${n} Punkte`,
    eduAttachments: "Anhänge",
    eduAttachmentFailed: "Der Anhang konnte nicht geladen werden.",
    eduEmpty: "Keine Einträge vorhanden.",
    courseBack: "Zurück zu den Kursen",
    courseContents: "Kursinhalte",
    courseEmpty: "Keine Kursinhalte vorhanden.",
    courseError: "Kursinhalte konnten nicht geladen werden.",
    courseRetry: "Erneut versuchen",
    materialsTitle: "Dateien",
    materialOpen: "Öffnen",
    materialSave: "Offline speichern",
    materialSaved: "Offline gespeichert",
    materialRemove: "Offline-Kopie entfernen",
    materialFailed: "Die Datei konnte nicht geladen werden.",
    materialNeedsOnline: "Zum Laden ist eine Verbindung nötig.",
    eduButton: "Eduvidual verbinden",
    preferences: "Darstellung und Sprache",
    compactDensity: "Kompakte Darstellung",
    reduceMotion: "Bewegungen reduzieren",
    amoledDark: "AMOLED-Schwarz",
    dimPastLessons: "Vergangene Stunden abdunkeln",
    absenceLimitSetting: "Fehlstunden-Grenze (Einheiten)",
    excuseDeadlineSetting: "Entschuldigungsfrist (Tage)",
    defaultTimetableView: "Standardansicht des Stundenplans",
    startTab: "Startseite der App",
    shortcutsTitle: "Tastenkürzel",
    shortcutList: [
      ["1 – 9", "Bereiche wechseln"],
      ["R", "Aktualisieren"],
      ["T", "Zu heute springen"],
      ["[  ]", "Woche zurück / vor"],
      ["/  Strg+K", "Suche"],
      ["P", "Entschuldigung drucken"],
      ["?", "Diese Übersicht"],
    ] as string[][],
    notifyReminders: "Erinnerungen als Benachrichtigung (Prüfungen, Hausübungen)",
    notifyDenied: "Benachrichtigungen sind nicht erlaubt.",
    reminderExam: (title: string, days: number) =>
      `Prüfung ${title} ${days === 0 ? "heute" : days === 1 ? "morgen" : `in ${days} Tagen`}`,
    reminderHomework: (title: string, days: number) =>
      `Hausübung ${title} fällig ${days === 0 ? "heute" : "morgen"}`,
    icsExport: "Kalender exportieren (.ics)",
    icsHint: "Prüfungen, Hausübungen und Eduvidual-Termine der nächsten vier Monate für deine Kalender-App.",
    icsBusy: "Kalender wird erstellt …",
    icsDone: (n: number) => `${n} Termine exportiert.`,
    icsEmpty: "Keine Termine zum Exportieren.",
    icsFailed: "Der Kalender konnte nicht erstellt werden.",
    storageTitle: "Offline-Speicher",
    storageUsed: (files: number, size: string, limit: string) =>
      `${files} Dateien, ${size} von höchstens ${limit}. Älteste Dateien werden zuerst entfernt.`,
    storageBrowser: (usage: string, quota: string, persisted: boolean | undefined) =>
      `Browser-Speicher: ${usage} von ${quota} belegt${persisted === undefined ? "" : persisted ? ", dauerhaft gesichert" : ", kann vom Browser bei Platzmangel geleert werden"}.`,
    storageClear: "Offline-Speicher leeren",
    storageConfirm: "Wirklich leeren? Gespeicherte Dateien und Übersichten werden gelöscht, Entwürfe bleiben.",
    storageDone: "Der Offline-Speicher wurde geleert.",
    updateAuto: "Beim Start nach Updates suchen",
    updateCheck: "Jetzt nach Updates suchen",
    updateChecking: "Suche nach Updates …",
    updateNone: "Die App ist aktuell.",
    updateFailed: "Die Updateprüfung ist fehlgeschlagen.",
    updateAvailable: "Neue Version verfügbar",
    updateOpen: "Release-Seite öffnen",
    updateNote: "Es wird nichts automatisch installiert.",
    startTabs: {
      "/home": "Startseite",
      "/timetable": "Stundenplan",
      "/grades": "Noten",
      "/absences": "Fehlzeiten",
      "/tasks": "Aufgaben",
      "/messages": "Mitteilungen",
      "/filter": "Filter",
    } as Record<string, string>,
    homeCardsTitle: "Startseite anpassen",
    homeCardNames: {
      now: "Jetzt",
      day: "Tagesübersicht",
      exams: "Prüfungen",
      homework: "Hausübungen",
      news: "Heute an der Schule",
      absences: "Fehlstunden",
      changes: "Änderungen",
      eduvidual: "Eduvidual",
      holidays: "Ferien",
      messages: "Nachrichten",
    } as Record<string, string>,
    homeUp: "Nach oben",
    homeDown: "Nach unten",
    profilesTitle: "Profile",
    profilesHint:
      "Jede Schule und jedes Konto hat eigene Noten, Notizen und Entwürfe. Das Passwort wird nie gespeichert.",
    profilesNone: "Noch kein Profil gespeichert.",
    profileActive: "Aktiv",
    profileSwitch: "Wechseln",
    profileAdd: "Profil hinzufügen",
    profileRemove: "Entfernen",
    profileRemoveAsk: "Alle lokalen Daten dieses Profils auf diesem Gerät löschen? Daten im Geräte-Sync bleiben erhalten.",
    profileRemoveDo: "Ja, löschen",
    profilePick: "Bekannte Profile",
    homeShow: "Anzeigen",
    homeChanges: "Änderungen",
    homeChangesEmpty: "Keine Änderungen in den nächsten Tagen",
    homeChangesCount: (n: number) => (n === 1 ? "1 Änderung" : `${n} Änderungen`),
    homeAbsences: "Unentschuldigte Fehlstunden",
    homeAbsenceUnits: (open: number, limit: number) => `${open} von ${limit} Einheiten offen`,
    absenceLevelText: (level: string, open: number, limit: number) =>
      level === "none" ? "Alles entschuldigt – super!"
      : level === "low" ? "Noch im grünen Bereich."
      : level === "elevated" ? "Behalte das im Auge und entschuldige bald."
      : level === "high" ? `Achtung: nur noch ${Math.max(0, limit - open)} Stunden bis zur Grenze! Bitte jetzt entschuldigen.`
      : `${limit} unentschuldigte Stunden erreicht! Entschuldige SOFORT – sonst droht die Abmeldung vom Schulbesuch.`,
    homeAbsenceExcused: (n: number) => `${n} entschuldigt`,
    homeHolidays: "Ferien",
    homeNews: "Heute an der Schule",
    holidayNow: (date: string) => `Bis ${date}`,
    holidayCountdown: (n: number) => (n === 0 ? "Ab morgen frei" : n === 1 ? "Noch 1 Schultag" : `Noch ${n} Schultage`),
    homeUnread: (n: number) => (n === 1 ? "1 ungelesene Nachricht" : `${n} ungelesene Nachrichten`),
    homeEduHint: "Verbinde Eduvidual, um Kurse und Abgaben zu sehen.",
    homeEduCourses: (n: number) => (n === 1 ? "1 Kurs" : `${n} Kurse`),
    homeEduUnread: (n: number) => (n === 1 ? "1 ungelesene Benachrichtigung" : `${n} ungelesene Benachrichtigungen`),
    homeOpen: "Öffnen",
    lessonKinds: {
      cancelled: "Entfall",
      exam: "Prüfung",
      substitution: "Vertretung",
      roomChange: "Raumänderung",
      additional: "Zusatzstunde",
      special: "Sonderstunde",
      regular: "Regulär",
    } as Record<string, string>,
    legendTitle: "Legende",
    details: "Details",
    detailsTeacher: "Lehrkraft",
    detailsRoom: "Raum",
    detailsClass: "Klasse",
    detailsGroup: "Gruppe",
    detailsSubstText: "Vertretungstext",
    detailsInfo: "Info",
    detailsLessonText: "Lehrstoff",
    detailsExams: "Prüfungen an diesem Tag",
    detailsInstead: (name: string) => `statt ${name}`,
    detailsEditNote: "Notiz bearbeiten",
    detailsLoadingTopic: "Lehrstoff wird geladen…",
    detailsHomework: "Hausübung",
    detailsLessonNotes: "Stundennotizen",
    detailsAttachments: "Anhänge",
    detailsClose: "Schließen",
    search: "Suche",
    searchOpen: "Suche öffnen (/ oder Strg+K)",
    searchPlaceholder: "Stundenplan, Hausübungen, Noten, Eduvidual …",
    searchEmpty: "Keine Treffer.",
    searchHint: "Enter öffnet den ersten Treffer, Esc schließt.",
    searchKinds: {
      page: "Seiten",
      todo: "Meine Aufgaben",
      exam: "Prüfungen",
      homework: "Hausübungen",
      eduvidual: "Eduvidual",
      subject: "Fächer",
      teacher: "Lehrkräfte",
      room: "Räume",
      klasse: "Klassen",
      message: "Nachrichten",
      note: "Notizen",
      grade: "Noten",
    } as Record<string, string>,
    searchKeywords: {
      planner: "Noten Aufgaben Notizen Zeugnis",
      absences: "Entschuldigung Fehlstunden Krankheit",
      messages: "Direktnachrichten Post schreiben",
      officehours: "Lehrkräfte Termine Elternsprechtag",
      services: "Klassendienste Befreiungen Tafeldienst",
      settings: "Einstellungen Darstellung Sprache Erinnerungen",
    } as Record<string, string>,
    timetableSettings: "Stundenplan",
    mergeDoubleLessons: "Doppelstunden zusammenfassen",
    showLegend: "Legende unter dem Stundenplan",
    preferLongTeacherNames: "Lehrkräfte mit vollem Namen",
    subjectColorSource: "Fächerfarben",
    subjectColorUnits: "Schulpult",
    subjectColorWebuntis: "WebUntis",
    timeAxisMode: "Zeitachse",
    timeAxisTime: "Uhrzeit",
    timeAxisPeriods: "Unterrichtsstunden",
    deviceSettingsTitle: "Für Handy, Uhr und andere Geräte",
    deviceSettingsHint:
      "Diese Einstellungen werden mit deinen Geräten synchronisiert. Im Browser lösen sie keine Meldungen aus.",
    deviceFlagNames: {
      gradePromptsEnabled: "Nach Noten fragen",
      haptics: "Haptisches Feedback",
      notifyCancellations: "Meldung bei Entfall",
      notifySubstitutions: "Meldung bei Vertretung",
      notifyRoomChanges: "Meldung bei Raumänderung",
      notifyNewExams: "Meldung bei neuer Prüfung",
      remindBriefing: "Morgendliche Übersicht",
      remindNextLesson: "Erinnerung vor der nächsten Stunde",
      remindExams: "Erinnerung an Prüfungen",
      remindHomework: "Erinnerung an Hausübungen",
      remindTodos: "Erinnerung an Aufgaben",
      remindExcuse: "Erinnerung an Entschuldigungen",
      liveLesson: "Laufende Stunde anzeigen",
    } as Record<string, string>,
    deviceNumberNames: {
      remindNextLessonLead: "Minuten vor der Stunde",
      remindExamDays: "Tage vor einer Prüfung",
      remindBriefingMinutes: "Uhrzeit der Übersicht",
      remindEveningMinutes: "Uhrzeit der Abenderinnerung",
    } as Record<string, string>,
    dayView: "Tag",
    weekView: "Woche",
    language: "Sprache",
    system: "System",
    deviceSync: "Gerätesynchronisierung",
    deviceSyncHint:
      "Sprache und Darstellung mit Schulpult auf deinen Geräten abgleichen.",
    syncEmail: "E-Mail des Sync-Kontos",
    syncConnect: "Sync-Konto verbinden",
    syncDisconnect: "Sync-Konto abmelden",
    syncNow: "Jetzt synchronisieren",
    syncRunning: "Einstellungen werden synchronisiert …",
    syncSuccess: "Einstellungen synchronisiert.",
    syncFailed: "Einstellungen konnten nicht synchronisiert werden.",
    syncDocuments: "Unterlagen in einen Ordner laden",
    documentsRunning: "Unterlagen werden geladen …",
    documentsResult: (result: DocumentSyncReport) =>
      `${result.downloaded} Dateien geladen · ${result.notes} Notizen · ${result.unchanged} vorhanden · ${result.skipped} zu groß · ${result.failed} fehlgeschlagen`,
    documentsFailed: "Unterlagen konnten nicht geladen werden.",
    documentsFolder: (folder: string) => `Ordner: ${folder}`,
    documentsNoFolder: "Noch kein Ordner gewählt; beim ersten Laden wirst du gefragt.",
    documentsLast: (when: string) => `Zuletzt geladen: ${when}. Danach alle 3 Stunden, solange die App läuft.`,
    documentsChoose: "Ordner wählen",
    documentsDefault: "Standardordner einrichten",
    documentsRemove: "Ordner vergessen",
    documentsLimit: "Größte Datei",
    documentsLimitLabel: (mb: number) => (mb >= 1000 ? `${mb / 1000} GB` : `${mb} MB`),
    appearance: "Darstellung",
    light: "Hell",
    dark: "Dunkel",
    account: "Verbundener Account",
    accountHint: "Deine WebUntis-Sitzung auf diesem Gerät beenden.",
    unavailable: "Für deinen Account nicht verfügbar:",
    loginError:
      "Anmeldung fehlgeschlagen. Bitte überprüfe deine Angaben und versuche es erneut.",
    loadError:
      "Die Daten konnten nicht geladen werden. Bitte versuche es erneut.",
    autoStart: "Beim Systemstart öffnen",
    cancel: "Entfallen",
    signIn: "Anmelden",
    navigation: "Navigation",
    menu: "Menü",
    close: "Schließen",
    noTitle: "Ohne Titel",
    period: "Zeitraum",
    unknownDate: "Ohne Datum",
    room: "Raum",
    teacher: "Lehrkraft",
    loading: "Daten werden geladen …",
  },
  en: {
    home: "Home",
    timetable: "Timetable",
    exams: "Exams",
    homeworks: "Homework",
    grades: "Grades",
    planner: "Planner",
    plannerHint:
      "Personal tasks, study plan and private notes for this school profile.",
    plannerUnavailable: "Could not open this school's local profile data.",
    completedHomework: "Homework completed",
    lessonNote: "Lesson note",
    subjectNote: "Subject note",
    saveLessonNote: "Save note",
    closeLessonNote: "Close",
    absences: "Absences",
    messages: "Messages",
    officehours: "Office hours",
    services: "Duties",
    eduvidual: "Eduvidual",
    settings: "Settings",
    welcome: "Welcome to Schulpult",
    rememberLogin: "Stay signed in on this device",
    vaultError:
      "The system credential vault is unavailable. Check it and try again.",
    loginTitle: "Sign in to WebUntis",
    loginIntro:
      "Connect your school account to see your timetable and current items.",
    server: "Server",
    school: "School",
    username: "Username",
    password: "Password",
    connect: "Connect",
    connecting: "Connecting …",
    serverHint: "For example: server.webuntis.com",
    schoolHint: "School name in WebUntis",
    logout: "Sign out",
    refresh: "Refresh",
    refreshing: "Loading …",
    retry: "Try again",
    week: "School week",
    previous: "Previous week",
    next: "Next week",
    today: "Today",
    thisWeek: "This week",
    weekOverview: "Your week",
    weekHint: "Your timetable for the selected week.",
    lessons: "Lessons",
    noLessons: "There are no lessons for this week.",
    noDayLessons: "No lessons",
    noItems: "There are no items here right now.",
    noDescription: "No further details",
    upcomingExams: "Exams",
    upcomingTasks: "Homework",
    viewAll: "View",
    overviewHint: "An overview of the selected week.",
    examsHint: "Exams in the selected week.",
    homeworksHint: "Homework in the selected week.",
    absencesHint: "Absences in the current school year.",
    absenceYearFallback: "Estimated school year: 1 September to 15 July",
    absenceGridFallback:
      "Fallback calculation: 08:00–17:00, 50 minutes per period",
    absenceHolidaysUnavailable:
      "Holiday dates unavailable; period totals may be too high.",
    absenceUnitsLabel: "Missed periods",
    absenceThreshold: "Warning threshold (default)",
    absenceMinutes: "Unexcused minutes",
    absenceFilter: "Status",
    absenceAll: "All",
    absenceOpen: "Open",
    absenceExcused: "Excused",
    absenceUnknown: "Unknown",
    absenceExport: "Export CSV",
    excuseTitle: "Print excuse note",
    excuseScope: "Content",
    excuseScopeAll: "All absences",
    excuseScopeOpen: "Open only",
    excuseScopeBlank: "Blank form",
    excuseName: "Name",
    excuseClass: "Class",
    excuseTeacher: "Class teacher",
    excuseSchool: "School",
    excuseAddress: "School address",
    excuseSelf: "Of legal age (signs themselves)",
    excuseReason: "Reason (empty = reason from WebUntis)",
    excuseLang: "Form language",
    excusePrint: "Print / save as PDF",
    excuseDay: "Print for this day",
    excuseFailed: "The form could not be opened.",
    absenceDeadline: "Deadline",
    absenceOverdue: "Overdue",
    absenceDefaultDeadline: "Estimated deadline",
    reportTitle: "Report absence",
    from: "From",
    until: "Until",
    wholeDay: "All day",
    reason: "Reason",
    note: "Note (optional)",
    illness: "Illness",
    doctor: "Doctor appointment",
    privateReason: "Private reason",
    submitReport: "Report absence",
    reportSuccess: "The absence was reported.",
    reportPermission: "Your school does not allow this report.",
    reportFailure:
      "The report could not be confirmed. Check WebUntis before sending again.",
    reportInvalid: "Please check the range and details.",
    messagesHint: "Your messages from WebUntis.",
    eduHint: "Connect your Eduvidual account to retrieve your courses.",
    eduRemember: "Stay signed in on this device",
    eduConnectionStatus: "Connected",
    eduOffline: "Saved courses",
    eduSaved: "Saved on this device",
    eduReconnect: "Sign in again to refresh.",
    eduSessionExpired: "The Eduvidual session has expired or was revoked. Saved content stays readable; please sign in again.",
    eduOpenSaved: "Open saved Eduvidual overview",
    eduSavedHint: "Without WebUntis, read-only and as of your last sign-in.",
    eduBackToLogin: "Sign in with WebUntis",
    eduLastSync: "Last sync",
    eduDisconnect: "Disconnect",
    eduDisconnectConfirm:
      "Remove the Eduvidual connection, saved data and credentials for this school profile?",
    eduAuthError: "Sign-in failed. Check your credentials.",
    eduNetworkError: "Cannot reach Eduvidual. Check your connection.",
    eduMaintenanceError: "Eduvidual is currently unavailable.",
    eduDeniedError: "Eduvidual denied access.",
    eduTitle: "Connect Eduvidual",
    eduConnected: "Eduvidual courses",
    eduDetails: "Course activities",
    eduAssignments: "Assignments",
    eduForums: "Forums",
    eduQuizzes: "Quizzes",
    eduGrades: "Grades",
    eduUnavailable:
      "This section could not be loaded or is not available to you.",
    eduShow: "Show",
    eduStatus: "Submission status",
    eduPosts: "Posts",
    eduDiscussions: "Discussions",
    eduPinned: "Pinned",
    eduNewTopic: "New topic",
    eduReply: "Reply",
    eduForumSubject: "Subject",
    eduForumText: "Post",
    eduForumSend: "Send post",
    eduCancel: "Cancel",
    eduPostSent: "Post sent.",
    eduWritePermission: "Eduvidual currently disallows this action.",
    eduPostUnconfirmed:
      "Eduvidual did not confirm delivery. Check the forum before trying again.",
    eduNotifications: "Eduvidual notifications",
    eduUnread: "Unread",
    eduMarkRead: "Mark as read",
    eduReadUnconfirmed:
      "Eduvidual did not confirm the change. Refresh your notifications.",
    eduAttempts: "Attempts",
    eduCalendar: "Calendar",
    eduProgress: (n: number) => `Progress ${n}%`,
    eduFeedbackGrade: (g: string) => `Grade: ${g}`,
    eduFeedbackComment: (c: string) => `Teacher comment: ${c}`,
    eduSubmittedAt: (d: string) => `Submitted ${d}`,
    eduAttemptNo: (n: number) => `Attempt ${n}`,
    eduStateOpen: "Nothing submitted yet",
    eduStateDraft: "Draft saved, not submitted",
    eduStateSubmitted: "Submitted",
    eduStateReopened: "Reopened for revision",
    eduAttemptInprogress: "In progress",
    eduAttemptOverdue: "Overdue",
    eduAttemptFinished: "Finished",
    eduAttemptAbandoned: "Abandoned",
    eduQuizOpens: (d: string) => `Opens ${d}`,
    eduQuizCloses: (d: string) => `Closes ${d}`,
    eduQuizLimit: (m: number) => `Time limit ${m} min`,
    eduQuizAllowed: (n: number) => (n === 0 ? "Unlimited attempts" : n === 1 ? "1 attempt allowed" : `${n} attempts allowed`),
    eduQuizMaxGrade: (n: number) => `Maximum grade ${n}`,
    eduQuizPoints: (n: number) => `${n} points`,
    eduAttachments: "Attachments",
    eduAttachmentFailed: "The attachment could not be loaded.",
    eduEmpty: "No entries available.",
    courseBack: "Back to courses",
    courseContents: "Course contents",
    courseEmpty: "No course contents available.",
    courseError: "Could not load course contents.",
    courseRetry: "Try again",
    materialsTitle: "Files",
    materialOpen: "Open",
    materialSave: "Save offline",
    materialSaved: "Saved offline",
    materialRemove: "Remove offline copy",
    materialFailed: "The file could not be loaded.",
    materialNeedsOnline: "A connection is needed to download it.",
    eduButton: "Connect Eduvidual",
    preferences: "Appearance and language",
    compactDensity: "Compact layout",
    reduceMotion: "Reduce motion",
    amoledDark: "AMOLED black",
    dimPastLessons: "Dim past lessons",
    absenceLimitSetting: "Absence limit (units)",
    excuseDeadlineSetting: "Excuse deadline (days)",
    defaultTimetableView: "Default timetable view",
    startTab: "Start page of the app",
    shortcutsTitle: "Keyboard shortcuts",
    shortcutList: [
      ["1 – 9", "Switch sections"],
      ["R", "Refresh"],
      ["T", "Jump to today"],
      ["[  ]", "Previous / next week"],
      ["/  Ctrl+K", "Search"],
      ["P", "Print excuse note"],
      ["?", "This overview"],
    ] as string[][],
    notifyReminders: "Reminders as notifications (exams, homework)",
    notifyDenied: "Notifications are not allowed.",
    reminderExam: (title: string, days: number) =>
      `Exam ${title} ${days === 0 ? "today" : days === 1 ? "tomorrow" : `in ${days} days`}`,
    reminderHomework: (title: string, days: number) =>
      `Homework ${title} due ${days === 0 ? "today" : "tomorrow"}`,
    icsExport: "Export calendar (.ics)",
    icsHint: "Exams, homework and Eduvidual events of the next four months for your calendar app.",
    icsBusy: "Building the calendar …",
    icsDone: (n: number) => `${n} events exported.`,
    icsEmpty: "No events to export.",
    icsFailed: "The calendar could not be created.",
    storageTitle: "Offline storage",
    storageUsed: (files: number, size: string, limit: string) =>
      `${files} files, ${size} of at most ${limit}. The oldest files are removed first.`,
    storageBrowser: (usage: string, quota: string, persisted: boolean | undefined) =>
      `Browser storage: ${usage} of ${quota} used${persisted === undefined ? "" : persisted ? ", kept permanently" : ", the browser may clear it when space runs low"}.`,
    storageClear: "Clear offline storage",
    storageConfirm: "Really clear? Saved files and overviews are deleted, drafts stay.",
    storageDone: "Offline storage was cleared.",
    updateAuto: "Check for updates at startup",
    updateCheck: "Check for updates now",
    updateChecking: "Checking for updates …",
    updateNone: "The app is up to date.",
    updateFailed: "The update check failed.",
    updateAvailable: "New version available",
    updateOpen: "Open release page",
    updateNote: "Nothing is installed automatically.",
    startTabs: {
      "/home": "Home",
      "/timetable": "Timetable",
      "/grades": "Grades",
      "/absences": "Absences",
      "/tasks": "Tasks",
      "/messages": "Messages",
      "/filter": "Filter",
    } as Record<string, string>,
    homeCardsTitle: "Customize home",
    homeCardNames: {
      now: "Now",
      day: "Day overview",
      exams: "Exams",
      homework: "Homework",
      news: "News of the day",
      absences: "Absences",
      changes: "Changes",
      eduvidual: "Eduvidual",
      holidays: "Holidays",
      messages: "Messages",
    } as Record<string, string>,
    homeUp: "Move up",
    homeDown: "Move down",
    profilesTitle: "Profiles",
    profilesHint:
      "Each school and account has its own grades, notes and drafts. The password is never stored.",
    profilesNone: "No profile saved yet.",
    profileActive: "Active",
    profileSwitch: "Switch",
    profileAdd: "Add profile",
    profileRemove: "Remove",
    profileRemoveAsk: "Delete all local data of this profile on this device? Data in the device sync is kept.",
    profileRemoveDo: "Yes, delete",
    profilePick: "Known profiles",
    homeShow: "Show",
    homeChanges: "Changes",
    homeChangesEmpty: "No changes in the next days",
    homeChangesCount: (n: number) => (n === 1 ? "1 change" : `${n} changes`),
    homeAbsences: "Unexcused absences",
    homeAbsenceUnits: (open: number, limit: number) => `${open} of ${limit} units open`,
    absenceLevelText: (level: string, open: number, limit: number) =>
      level === "none" ? "Everything excused – great!"
      : level === "low" ? "Still in the green."
      : level === "elevated" ? "Keep an eye on it and excuse soon."
      : level === "high" ? `Warning: only ${Math.max(0, limit - open)} hours left until the limit! Please excuse now.`
      : `${limit} unexcused hours reached! Excuse IMMEDIATELY – otherwise you risk being deregistered from school.`,
    homeAbsenceExcused: (n: number) => `${n} excused`,
    homeHolidays: "Holidays",
    homeNews: "News of the day",
    holidayNow: (date: string) => `Until ${date}`,
    holidayCountdown: (n: number) => (n === 0 ? "Free from tomorrow" : n === 1 ? "1 school day left" : `${n} school days left`),
    homeUnread: (n: number) => (n === 1 ? "1 unread message" : `${n} unread messages`),
    homeEduHint: "Connect Eduvidual to see courses and assignments.",
    homeEduCourses: (n: number) => (n === 1 ? "1 course" : `${n} courses`),
    homeEduUnread: (n: number) => (n === 1 ? "1 unread notification" : `${n} unread notifications`),
    homeOpen: "Open",
    lessonKinds: {
      cancelled: "Cancelled",
      exam: "Exam",
      substitution: "Substitution",
      roomChange: "Room change",
      additional: "Extra lesson",
      special: "Special lesson",
      regular: "Regular",
    } as Record<string, string>,
    legendTitle: "Legend",
    details: "Details",
    detailsTeacher: "Teacher",
    detailsRoom: "Room",
    detailsClass: "Class",
    detailsGroup: "Group",
    detailsSubstText: "Substitution note",
    detailsInfo: "Info",
    detailsLessonText: "Lesson topic",
    detailsExams: "Exams on this day",
    detailsInstead: (name: string) => `instead of ${name}`,
    detailsEditNote: "Edit note",
    detailsLoadingTopic: "Loading lesson topic…",
    detailsHomework: "Homework",
    detailsLessonNotes: "Lesson notes",
    detailsAttachments: "Attachments",
    detailsClose: "Close",
    search: "Search",
    searchOpen: "Open search (/ or Ctrl+K)",
    searchPlaceholder: "Timetable, homework, grades, Eduvidual …",
    searchEmpty: "No results.",
    searchHint: "Enter opens the first result, Esc closes.",
    searchKinds: {
      page: "Pages",
      todo: "My tasks",
      exam: "Exams",
      homework: "Homework",
      eduvidual: "Eduvidual",
      subject: "Subjects",
      teacher: "Teachers",
      room: "Rooms",
      klasse: "Classes",
      message: "Messages",
      note: "Notes",
      grade: "Grades",
    } as Record<string, string>,
    searchKeywords: {
      planner: "grades tasks notes report card",
      absences: "excuse absences sick leave",
      messages: "direct messages mail write",
      officehours: "teachers appointments",
      services: "class duties exemptions",
      settings: "settings appearance language reminders",
    } as Record<string, string>,
    timetableSettings: "Timetable",
    mergeDoubleLessons: "Merge double lessons",
    showLegend: "Legend below the timetable",
    preferLongTeacherNames: "Teachers with full names",
    subjectColorSource: "Subject colours",
    subjectColorUnits: "Schulpult",
    subjectColorWebuntis: "WebUntis",
    timeAxisMode: "Time axis",
    timeAxisTime: "Clock time",
    timeAxisPeriods: "Periods",
    deviceSettingsTitle: "For phone, watch and other devices",
    deviceSettingsHint:
      "These settings sync with your devices. The browser does not show notifications for them.",
    deviceFlagNames: {
      gradePromptsEnabled: "Ask for grades",
      haptics: "Haptic feedback",
      notifyCancellations: "Notify on cancellations",
      notifySubstitutions: "Notify on substitutions",
      notifyRoomChanges: "Notify on room changes",
      notifyNewExams: "Notify on new exams",
      remindBriefing: "Morning overview",
      remindNextLesson: "Reminder before the next lesson",
      remindExams: "Exam reminders",
      remindHomework: "Homework reminders",
      remindTodos: "Task reminders",
      remindExcuse: "Excuse reminders",
      liveLesson: "Show the running lesson",
    } as Record<string, string>,
    deviceNumberNames: {
      remindNextLessonLead: "Minutes before the lesson",
      remindExamDays: "Days before an exam",
      remindBriefingMinutes: "Time of the overview",
      remindEveningMinutes: "Time of the evening reminder",
    } as Record<string, string>,
    dayView: "Day",
    weekView: "Week",
    language: "Language",
    system: "System",
    deviceSync: "Device sync",
    deviceSyncHint:
      "Sync language and appearance with Schulpult on your devices.",
    syncEmail: "Sync account email",
    syncConnect: "Connect sync account",
    syncDisconnect: "Sign out of sync account",
    syncNow: "Sync now",
    syncRunning: "Syncing settings …",
    syncSuccess: "Settings synced.",
    syncFailed: "Could not sync settings.",
    syncDocuments: "Download course materials to a folder",
    documentsRunning: "Downloading course materials …",
    documentsResult: (result: DocumentSyncReport) =>
      `${result.downloaded} files downloaded · ${result.notes} notes · ${result.unchanged} already present · ${result.skipped} too large · ${result.failed} failed`,
    documentsFailed: "Could not download course materials.",
    documentsFolder: (folder: string) => `Folder: ${folder}`,
    documentsNoFolder: "No folder chosen yet; you are asked at the first download.",
    documentsLast: (when: string) => `Last loaded: ${when}. Then every 3 hours while the app runs.`,
    documentsChoose: "Choose folder",
    documentsDefault: "Set up default folder",
    documentsRemove: "Forget folder",
    documentsLimit: "Largest file",
    documentsLimitLabel: (mb: number) => (mb >= 1000 ? `${mb / 1000} GB` : `${mb} MB`),
    appearance: "Appearance",
    light: "Light",
    dark: "Dark",
    account: "Connected account",
    accountHint: "End your WebUntis session on this device.",
    unavailable: "Unavailable for your account:",
    loginError: "Sign-in failed. Check your details and try again.",
    loadError: "Could not load the data. Please try again.",
    autoStart: "Open at system startup",
    cancel: "Cancelled",
    signIn: "Sign in",
    navigation: "Navigation",
    menu: "Menu",
    close: "Close",
    noTitle: "Untitled",
    period: "Date range",
    unknownDate: "No date",
    room: "Room",
    teacher: "Teacher",
    loading: "Loading data …",
  },
} as const;

@Component({
  selector: "school-shell",
  standalone: true,
  imports: [CommonModule, FormsModule, ActivityView, CourseView, EduSsoView, MessagesView, QuizView, SchoolExtrasView, EduSubmissionEditor, PersonalPanel, ExamPlanner, GradesView, SearchRoomsView, NowBlock, DayList, WeekGrid, LookPicker],
  host: {
    "(document:keydown)": "onKey($event)",
    "(window:schulpult-command)": "onCommand($any($event).detail)",
    "(window:schulpult-remind)": "remindTick()",
    "(window:focus)": "wake()",
    "(window:online)": "wake()",
    "(document:visibilitychange)": "wake()",
    // Der Plan rechnet mit der Fensterbreite.
    "(window:resize)": "0",
  },
  templateUrl: "./school-shell.html",
  styleUrls: ["./parts.css", "./school-shell.css"],
})
export class SchoolShell implements DoCheck {
  readonly gateway: SchoolGateway = inject(SCHOOL_GATEWAY);
  private readonly changeDetector = inject(ChangeDetectorRef);
  private readonly document = inject(DOCUMENT);
  private readonly syncClient = inject(SETTINGS_SYNC);
  private readonly destroy = inject(DestroyRef);
  private readonly cache = new SchoolCache(this.gateway.cacheStore ?? browserStore(this.document.defaultView));
  /** WebUntis und Eduvidual des offenen Profils: Gespeichertes zuerst, danach frisch. */
  readonly data = new LiveData(this.cache, () => this.dataChanged());
  readonly edu = new LiveData(this.cache, () => this.dataChanged());
  readonly school = schoolResources(this.gateway);
  private readonly eduData = eduResources(
    this.gateway,
    (value) => this.eduText(value),
    () => this.t,
    (ms) => this.eduNotificationDate(ms),
  );
  /** Nachrichten, Sprechstunden, Dienste und die neuen Eduvidual-Bereiche. */
  readonly extras = untisExtras(this.gateway);
  readonly eduMore = eduExtras(this.gateway);
  private dataRevision = 0;
  private dataChanged() {
    this.dataRevision++;
    this.changeDetector.markForCheck();
  }
  private readonly memos = new Map<string, { deps: unknown[]; value: unknown }>();
  /** Berechnet nur neu, wenn sich eine Grundlage geändert hat. */
  private memo<T>(name: string, deps: unknown[], compute: () => T): T {
    const known = this.memos.get(name);
    if (known && known.deps.length === deps.length && known.deps.every((dep, i) => dep === deps[i])) return known.value as T;
    const value = compute();
    this.memos.set(name, { deps, value });
    return value;
  }
  private readonly darkPreference = this.document.defaultView?.matchMedia(
    "(prefers-color-scheme: dark)",
  );
  preferences = this.readPreferences();
  syncEmail = "";
  syncPassword = "";
  syncConnected = false;
  syncBusy = false;
  syncResult: "success" | "error" | null = null;
  private syncAgain = false;
  workspace: PersonalWorkspace | null = null;
  lessonNoteEditor?: { key: string; subject: string; text: string; subjectKey: string; subjectText: string };
  readonly views: View[] = [
    "home",
    "timetable",
    "exams",
    "homeworks",
    "grades",
    "planner",
    "search",
    "absences",
    "messages",
    "eduvidual",
    "settings",
  ];
  readonly icons: Record<View, string> = {
    home: "⌂",
    timetable: "▦",
    exams: "◷",
    homeworks: "☑",
    grades: "◎",
    planner: "▤",
    search: "⌕",
    absences: "◴",
    messages: "✉",
    officehours: "◷",
    services: "▤",
    eduvidual: "▤",
    settings: "⚙",
  };
  active: View = "home";
  rememberLogin = false;
  connected = false;
  /** Profil offen ohne Anmeldung: Gespeichertes ist da, Neues braucht eine Anmeldung. */
  offline = false;
  /** Desktop: die gespeicherte Anmeldung läuft im Hintergrund. */
  restoring = false;
  /** Die Schule nimmt die Anmeldung nicht mehr an (oder es gibt keine gespeicherte). */
  loginRejected = false;
  signInOpen = false;
  /** Desktop: noch unklar, ob es eine gespeicherte Anmeldung gibt. */
  private starting = false;
  private sessionRun = 0;
  /** Nur Anmelden, Abmelden und Trennen; nie das Laden von Daten. */
  busy = false;
  error = "";
  mobileNav = false;
  login: UntisLogin = { server: "", school: "", username: "", password: "" };
  eduUser = "";
  eduPassword = "";
  eduRemember = false;
  eduRestoring = false;
  private eduProfile = "";
  private fileKv?: FileKv | null;
  savedFiles = new Set<string>();
  fileBusy = "";
  fileError = false;
  eduDrafts?: EduDraftStore;
  /** Entwürfe für Nachrichten und Testantworten; „Zwischenspeicher leeren“ lässt sie stehen. */
  drafts?: LocalDrafts;
  /** Saved Eduvidual data is open without a WebUntis session. */
  eduOnly = false;
  savedEdu = this.findSavedEdu();
  documentsBusy = false;
  documentsReport: DocumentSyncReport | null = null;
  absenceFilter: "all" | "open" | "excused" = "open";
  // --- Datensätze der offenen Seite; jede Woche und jede Nachricht hat ihren eigenen.
  get weekStart(): number {
    return this.thisWeek;
  }
  /** Zuletzt gezeigte Sprechstunden, für „Aktualisieren“. */
  officeKey = "";
  private get thisWeek(): number {
    return this.stamp(this.monday(this.nowDate));
  }
  get weekLive(): Live<SchoolSummary> {
    return this.data.live(`week:${this.stamp(this.start)}`);
  }
  get summary(): SchoolSummary {
    return this.weekLive.value ?? noSummary;
  }
  get homeLive(): Live<SchoolSummary> {
    return this.data.live(`week:${this.thisWeek}`);
  }
  /** Diese und nächste Woche ab heute. */
  get homeSummary(): SchoolSummary {
    const weeks = [this.homeLive.value, this.data.live<SchoolSummary>(`week:${shiftDay(this.thisWeek, 7)}`).value];
    const today = this.todayNumber;
    return this.memo("home", [...weeks, today], () => {
      const [a = noSummary, b = noSummary] = weeks;
      const ahead = <T extends { date?: unknown }>(items: T[]) => items.filter((item) => Number(item.date) >= today);
      const { exams, homeworks } = mergeSummaries(a, b);
      return {
        lessons: ahead([...a.lessons, ...b.lessons]).filter((lesson) => lesson.date <= shiftDay(today, 7)),
        exams: ahead(exams),
        homeworks: ahead(homeworks),
      };
    });
  }
  get messagesLive(): Live<SchoolItem[]> {
    return this.data.live("messages");
  }
  get messages(): SchoolItem[] {
    return this.messagesLive.value ?? noItems;
  }
  get plannerLive(): Live<PlannerData> {
    return this.data.live("planner-data");
  }
  get plannerData(): PlannerData | null {
    return this.plannerLive.value ?? null;
  }
  /** Prüfungen oder Hausübungen einer Woche: ein Fehler ist nie „leer“, und jeder Teil hat seinen eigenen Stand. */
  part(part: "exams" | "homeworks", live: Live<SchoolSummary>): Shown {
    return this.memo(`part:${part}:${live === this.weekLive}`, [live, live.saved, live.failure, live.loading], () => {
      const week = live.value;
      const at = week?.savedAt?.[part] ?? live.at;
      const { failure, retry } = live;
      if (week?.unavailable?.includes(part)) return { state: "forbidden", at, failure, retry };
      if (week?.failed?.includes(part))
        return { state: week.savedAt?.[part] ? "contentStale" : "failed", at, failure: failure ?? "network", retry };
      return { state: live.state, at, failure, retry };
    });
  }
  /** Ladezustand der offenen Seite. */
  get page(): Shown {
    switch (this.active) {
      case "exams":
      case "homeworks":
        return this.part(this.active, this.weekLive);
      case "absences":
        return this.absencesLive;
      case "messages":
        return this.messagesLive;
      case "grades":
      case "planner":
        return this.plannerLive;
      case "home":
        return this.homeLive;
      default:
        return this.weekLive;
    }
  }
  /** Speicherzeit der gezeigten Daten, heute nur die Uhrzeit. */
  asOf(at: number | undefined): string {
    if (!at) return "";
    const date = new Date(at);
    const clock = this.time(date.getHours() * 100 + date.getMinutes());
    return this.isToday(date) ? clock : `${this.displayDate(date)}, ${clock}`;
  }
  hasContent(shown: Shown): boolean {
    return shown.state === "content" || shown.state === "contentStale";
  }

  /** Schuljahr, Raster und Ferien; undefined, solange noch nichts davon geladen wurde. */
  get absenceCalendar(): AbsenceCalendar | undefined {
    const context = this.data.live<AbsenceContext>("context").value;
    return context && this.memo("calendar", [context, this.todayNumber], () => absenceCalendar(context));
  }
  private get absenceYear(): AbsenceCalendar["year"] {
    return (this.absenceCalendar ?? absenceCalendar({ schoolYear: null, timegrid: null, holidays: null })).year;
  }
  get absencesLive(): Live<SchoolItem[]> {
    return this.data.live(`absences:${absenceStamp(this.absenceYear.start)}`);
  }
  get absences(): SchoolItem[] {
    return this.absencesLive.value ?? noItems;
  }
  get absenceTotals(): { open: number; excused: number; unknown: number; minutes: number } | null {
    const calendar = this.absenceCalendar;
    if (!this.absencesLive.value || !calendar) return null;
    return this.memo("totals", [this.absences, calendar], () => {
      const totals = { open: 0, excused: 0, unknown: 0, minutes: 0 };
      for (const item of this.absences) {
        const date = Number(item.date);
        if (date < absenceStamp(calendar.year.start) || date > absenceStamp(calendar.year.end)) continue;
        const state = this.absenceState(item);
        totals[state] += absenceUnits(item, calendar);
        if (state !== "excused") totals.minutes += absenceMinutes(item);
      }
      return totals;
    });
  }
  private async loadAbsences(options: RefreshOptions<any> = {}): Promise<void> {
    const show = () => {
      const { start, end } = this.absenceYear;
      return this.data.show(this.school.absences(absenceStamp(start), absenceStamp(end)), options);
    };
    const known = (await this.data.peek("context")).value;
    const context = this.data.show(this.school.context(), { background: options.background });
    if (!known) await context;
    const start = this.absenceYear.start;
    await show();
    await context;
    if (this.absenceYear.start !== start) await show();
  }
  get absenceYearStart() {
    const now = new Date();
    return this.absenceCalendar
      ? new Date(this.absenceCalendar.year.start).getUTCFullYear()
      : now.getFullYear() - (now.getMonth() < 8 ? 1 : 0);
  }
  absenceYearLabel() {
    const year = this.absenceCalendar?.year;
    return year
      ? `${this.itemDate(absenceStamp(year.start))} – ${this.itemDate(absenceStamp(year.end))}`
      : "";
  }
  absenceState(item: SchoolItem): "open" | "excused" | "unknown" {
    if (item.isExcused === true) return "excused";
    if (item.isExcused === false) return "open";
    const status = (item.excuseStatus || "").trim().toLowerCase();
    if (["entschuldigt", "excused"].includes(status)) return "excused";
    if (["offen", "unentschuldigt", "open", "unexcused"].includes(status))
      return "open";
    return "unknown";
  }
  absenceStateLabel(item: SchoolItem) {
    const state = this.absenceState(item);
    return state === "open"
      ? this.t.absenceOpen
      : state === "excused"
        ? this.t.absenceExcused
        : this.t.absenceUnknown;
  }
  get gauge() {
    return gaugeDash(this.absenceTotals?.open ?? 0, this.absenceLimit);
  }
  get gaugeColor(): string {
    return GAUGE_COLORS[absenceLevel(this.absenceTotals?.open ?? 0, this.absenceLimit)];
  }
  get gaugeLevel() {
    return absenceLevel(this.absenceTotals?.open ?? 0, this.absenceLimit);
  }
  get absenceLevelMessage(): string {
    const open = this.absenceTotals?.open ?? 0;
    return this.t.absenceLevelText(absenceLevel(open, this.absenceLimit), open, this.absenceLimit);
  }
  get absenceLimit(): number {
    return clampSetting(this.preferences.absenceThresholdHours, ABSENCE_THRESHOLD);
  }
  get excuseDays(): number {
    return clampSetting(this.preferences.excuseDeadlineDays, EXCUSE_DEADLINE);
  }
  setNumberSetting(key: "absenceThresholdHours" | "excuseDeadlineDays", raw: unknown) {
    const range = key === "absenceThresholdHours" ? ABSENCE_THRESHOLD : EXCUSE_DEADLINE;
    this.setAppearance(key, clampSetting(Number(raw), range));
  }
  absenceDeadline(item: SchoolItem): string {
    if (this.absenceState(item) !== "open") return "";
    let date: Date | null = null;
    let estimated = false;
    if (item.deadline) {
      const raw = String(item.deadline);
      date = /^\d{8}$/.test(raw)
        ? new Date(+raw.slice(0, 4), +raw.slice(4, 6) - 1, +raw.slice(6, 8))
        : new Date(raw);
      if (isNaN(date.getTime())) date = null;
    }
    if (
      !date &&
      (item.endDate || item.date) &&
      /^\d{8}$/.test(String(item.endDate || item.date))
    ) {
      const raw = String(item.endDate || item.date);
      date = new Date(+raw.slice(0, 4), +raw.slice(4, 6) - 1, +raw.slice(6, 8));
      date.setDate(date.getDate() + this.excuseDays);
      estimated = true;
    }
    if (!date) return "";
    const today = new Date();
    today.setHours(0, 0, 0, 0);
    return `${estimated ? `${this.t.absenceDefaultDeadline} (${this.excuseDays})` : this.t.absenceDeadline}: ${this.displayDate(date, true)}${date < today ? ` · ${this.t.absenceOverdue}` : ""}`;
  }
  excuseProfile: ExcuseProfile = this.readExcuseProfile();
  excuseScope: "all" | "open" | "blank" = "all";
  excuseReason = "";
  excuseLang: ExcuseLang = "de";
  excuseError = false;
  private readExcuseProfile(): ExcuseProfile {
    const empty = {
      name: "",
      className: "",
      classTeacher: "",
      school: "",
      address: "",
      selfAuthorized: false,
    };
    try {
      const v = JSON.parse(
        this.document.defaultView?.localStorage.getItem("schulpult.excuse") ??
          "{}",
      );
      return Object.fromEntries(
        Object.entries(empty).map(([k, d]) => [
          k,
          typeof v[k] === typeof d ? v[k] : d,
        ]),
      ) as unknown as ExcuseProfile;
    } catch {
      return empty;
    }
  }
  saveExcuseProfile() {
    try {
      this.document.defaultView?.localStorage.setItem(
        "schulpult.excuse",
        JSON.stringify(this.excuseProfile),
      );
    } catch {
      /* The form still prints without saved data. */
    }
  }
  printExcuse(day?: SchoolItem) {
    const calendar = this.absenceCalendar;
    const items = day
      ? this.absences.filter((a) => a.date === day.date)
      : this.excuseScope === "blank"
        ? []
        : this.absences.filter(
            (a) => this.excuseScope === "all" || this.absenceState(a) === "open",
          );
    const now = new Date();
    const year = calendar?.year;
    const html = buildExcuseHtml({
      profile: this.excuseProfile,
      items,
      unitsOf:
        calendar && !calendar.gridFallback
          ? (item) => absenceUnits(item, calendar)
          : undefined,
      reason: this.excuseReason,
      yearStart: year ? absenceStamp(year.start) : this.absenceYearStart * 10000 + 901,
      yearEnd: year ? absenceStamp(year.end) : (this.absenceYearStart + 1) * 10000 + 715,
      issued: now,
      lang: this.excuseLang,
    });
    this.saveExcuseProfile();
    const doc = this.document;
    const frame = doc.createElement("iframe");
    frame.style.cssText = "position:fixed;width:0;height:0;border:0";
    frame.srcdoc = html;
    frame.onload = () => {
      const win = frame.contentWindow;
      if (!win) {
        this.excuseError = true;
        frame.remove();
        return;
      }
      win.document.title = excuseFileName(
        this.excuseProfile.school,
        now,
        this.excuseLang,
      );
      win.onafterprint = () => frame.remove();
      win.print();
    };
    this.excuseError = false;
    doc.body.appendChild(frame);
  }
  exportAbsences() {
    const rows = [
      [
        "startDate",
        "endDate",
        "startTime",
        "endTime",
        "reason",
        "note",
        "status",
        "deadline",
      ],
      ...this.absences.map((a) => [
        a.date,
        a.endDate,
        a.startTime,
        a.endTime,
        a.title,
        a.description,
        this.absenceStateLabel(a),
        a.deadline,
      ]),
    ];
    const csv = rows
      .map((row) =>
        row
          .map(
            (value) =>
              `"${String(value ?? "")
                .replace(/^[=+@\-\t\r]/, "'$&")
                .replace(/"/g, '""')}"`,
          )
          .join(","),
      )
      .join("\r\n");
    const url = URL.createObjectURL(
      new Blob(["\ufeff", csv], { type: "text/csv;charset=utf-8" }),
    );
    const link = this.document.createElement("a");
    link.href = url;
    link.download = `fehlzeiten-${this.absenceYearStart}.csv`;
    link.click();
    URL.revokeObjectURL(url);
  }
  reportStart = "";
  reportEnd = "";
  reportStartTime = "08:00";
  reportEndTime = "17:00";
  reportWholeDay = true;
  reportReason: AbsenceReport["reason"] = "Krankheit";
  reportNote = "";
  reportBusy = false;
  reportStatus?:
    "reportSuccess" | "reportPermission" | "reportFailure" | "reportInvalid";
  selectedCourse: SchoolItem | null = null;
  eduPostFileBusy = false;
  eduPostFileError = false;
  eduForumId = 0;
  eduForumPost?: EduForumPost;
  eduForumBusy = false;
  eduForumStatus?: "eduPostSent" | "eduWritePermission" | "eduPostUnconfirmed";
  eduNotificationBusy = 0;
  eduReadUnconfirmed = false;
  eduDetailOpened = false;
  autoStart: boolean | undefined;
  showShortcuts = false;
  appVersion = "";
  updateNotice: ReleaseNotice | null = null;
  updateStatus: "" | "checking" | "none" | "failed" = "";
  get updateAutoCheck(): boolean {
    return this.localStorage()?.getItem("schulpult.checkUpdates") !== "off";
  }
  toggleUpdateAuto() {
    try {
      this.localStorage()?.setItem(
        "schulpult.checkUpdates",
        this.updateAutoCheck ? "off" : "on",
      );
    } catch {
      /* The choice only applies to this run. */
    }
  }
  icsStatus: "" | "busy" | "done" | "empty" | "failed" = "";
  icsCount = 0;
  /** Exams, homework and Eduvidual events of the next four months as an .ics file. */
  async exportCalendar() {
    if (this.icsStatus === "busy") return;
    this.icsStatus = "busy";
    try {
      const today = new Date();
      let summary = this.summary;
      if (this.connected) {
        const end = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 120);
        try {
          summary = mergeSummaries(summary, await this.gateway.week(this.stamp(today), this.stamp(end)));
        } catch {
          /* Offline: the loaded week still counts. */
        }
      }
      const ics = buildIcs({
        exams: summary.exams,
        homeworks: summary.homeworks,
        eduEvents: [...new Map([...this.eduCalendar, ...this.eduDeadlines].map((event) => [event.id, event])).values()],
        language: this.language,
      });
      this.icsCount = (ics.match(/BEGIN:VEVENT/g) ?? []).length;
      if (!this.icsCount) {
        this.icsStatus = "empty";
        return;
      }
      const url = URL.createObjectURL(new Blob([ics], { type: "text/calendar;charset=utf-8" }));
      const link = this.document.createElement("a");
      link.href = url;
      link.download = "schulpult.ics";
      link.click();
      setTimeout(() => URL.revokeObjectURL(url), 60_000);
      this.icsStatus = "done";
    } catch {
      this.icsStatus = "failed";
    } finally {
      this.changeDetector.markForCheck();
    }
  }
  storage: { files: number; bytes: number; cache: number } | null = null;
  browserStorage: { usage?: number; quota?: number; persisted?: boolean } = {};
  storageConfirm = false;
  storageCleared = false;
  /** Our cap, lowered when the browser grants less room. */
  get storageLimit(): number {
    return effectiveLimit(MAX_TOTAL_BYTES, this.browserStorage);
  }
  sizeLabel(bytes: number): string {
    return bytes < 1024 * 1024 ? `${Math.ceil(bytes / 1024)} KB` : `${(bytes / 1024 / 1024).toFixed(1)} MB`;
  }
  async loadStorage() {
    const kv = indexedDbKv(this.document.defaultView?.indexedDB);
    const files = kv ? await new EduFileStore(kv, "", "").usage().catch(() => ({ files: 0, bytes: 0 })) : { files: 0, bytes: 0 };
    const cached = await this.cache.size();
    this.storage = { ...files, cache: cached + EduvidualCache.size(this.localStorage()) };
    this.browserStorage = await browserStorageInfo(this.document.defaultView?.navigator?.storage);
    this.changeDetector.markForCheck();
  }
  /** Saved files and overviews only; unsent drafts are the user's work and stay. */
  async clearStorage() {
    if (!this.storageConfirm) {
      this.storageConfirm = true;
      return;
    }
    const kv = indexedDbKv(this.document.defaultView?.indexedDB);
    await (kv ? new EduFileStore(kv, "", "").clearAll() : Promise.resolve()).catch(() => undefined);
    EduvidualCache.clearAll(this.localStorage());
    const ids = new Set([this.activeProfileId, this.eduProfile, ...this.knownProfiles.map((profile) => profile.id)]);
    for (const id of ids) if (id) await this.clearSaved(id);
    if (this.connected) void this.load();
    this.savedFiles = new Set();
    this.storageConfirm = false;
    this.storageCleared = true;
    await this.loadStorage();
  }
  /** Löscht den gespeicherten Stand eines Profils; Noten, Planer, Notizen und Entwürfe liegen woanders und bleiben. */
  private async clearSaved(id: string): Promise<void> {
    new EduvidualCache(id, this.localStorage()).clear(); // Stand aus 5.0.1
    for (const [live, scope] of [[this.data, id], [this.edu, `edu:${id}`]] as const)
      await (live.scope === scope ? live.clear() : this.cache.clear(scope));
  }

  /** Nur auf diesem Gerät, nicht im Abgleich. Im Browser und am Desktop gibt es nur Ein und Aus. */
  get filePrefetch(): FilePrefetch {
    return this.localStorage()?.getItem("schulpult.filePrefetch") === "always" ? "always" : FILE_PREFETCH_DEFAULT;
  }
  toggleFilePrefetch(): void {
    try {
      this.localStorage()?.setItem("schulpult.filePrefetch", this.filePrefetch === "off" ? "always" : "off");
    } catch {
      /* The choice only applies to this run. */
    }
    void this.prefetchFiles();
  }
  private filesRunning = false;
  /** Lädt Kursdateien nacheinander voraus, ohne dafür schon gespeicherte zu verdrängen. */
  private async prefetchFiles(): Promise<void> {
    const store = this.fileStore();
    const load = this.gateway.eduFile?.bind(this.gateway);
    const allowed = () => filePrefetchAllowed(this.filePrefetch, false) && !this.eduOffline;
    if (!store || !load || this.filesRunning || !allowed()) return;
    const scope = this.edu.scope;
    this.filesRunning = true;
    try {
      let used = (await store.usage()).bytes;
      for (const course of this.eduItems) {
        const id = Number(course.id);
        const saved = await store.saved(id);
        for (const file of this.edu.live<EduCourse>(`course:${id}`).value?.files ?? noRows as EduMaterial[]) {
          if (saved.has(`${file.moduleId}:${file.index}`) || !file.size || file.size > MAX_MATERIAL_BYTES || used + file.size > this.storageLimit) continue;
          if (scope !== this.edu.scope || !allowed()) return;
          try {
            const bytes = await load(id, file.moduleId, file.index);
            if (scope !== this.edu.scope || !allowed()) return;
            await store.put(id, file, bytes);
            used += bytes.length;
          } catch (error) {
            if (failureOf(error) !== "forbidden") return; // nächster Versuch beim nächsten Auffrischen
          }
        }
      }
    } catch {
      /* Gesperrter Speicher: Dateien werden weiter beim Öffnen geladen. */
    } finally {
      this.filesRunning = false;
      if (scope === this.edu.scope && this.selectedCourse) void this.loadSavedFiles();
    }
  }
  notifyDenied = false;
  get notifyOn(): boolean {
    return this.localStorage()?.getItem("schulpult.notify") === "on";
  }
  async toggleNotify() {
    const store = this.localStorage();
    const turnOn = !this.notifyOn;
    // The desktop app notifies through the system; the browser must ask first.
    const allowed =
      !turnOn || !!this.gateway.notify || (await globalThis.Notification?.requestPermission?.()) === "granted";
    this.notifyDenied = turnOn && !allowed;
    try {
      store?.setItem("schulpult.notify", turnOn && allowed ? "on" : "off");
    } catch {
      /* The choice only applies to this run. */
    }
    if (turnOn && allowed) void this.remind();
    this.changeDetector.markForCheck();
  }
  /** Timer or desktop backend: looks again for due reminders once signed in. */
  remindTick(): void {
    if (this.connected) void this.remind();
    // Desktop: the saved documents folder is loaded again every 3 hours.
    if (this.eduLoaded && !this.eduOffline && this.canSyncDocuments) void this.syncDocuments(true);
  }
  /** Announces each due exam or homework once; the shown ids are kept in the browser. */
  private async remind() {
    const store = this.localStorage();
    if (!this.notifyOn || !store) return;
    let shown: string[] = [];
    try {
      shown = JSON.parse(store.getItem("schulpult.reminded") ?? "[]");
    } catch {
      /* Starts over. */
    }
    if (!Array.isArray(shown)) shown = [];
    const options = {
      exams: this.flag("remindExams"),
      homework: this.flag("remindHomework"),
      examDays: this.numberSetting("remindExamDays"),
    };
    const today = new Date();
    const summary = await this.reminderSummary(options.examDays);
    const due = [...dueReminders(summary, options, this.stamp(today)), ...(options.homework ? dueDeadlines(this.eduDeadlines, today) : [])];
    const fresh = unseen(due, new Set(shown));
    for (const r of fresh) {
      const text = this.reminderText(r);
      try {
        if (this.gateway.notify) await this.gateway.notify("Schulpult", text);
        else new globalThis.Notification("Schulpult", { body: text });
        shown.push(r.id);
      } catch {
        /* Not announced; tried again at the next load. */
      }
    }
    try {
      store.setItem("schulpult.reminded", JSON.stringify(shown.slice(-200)));
    } catch {
      /* Quota: reminders may repeat. */
    }
  }
  /** Die nächsten Wochen über das Wochenende hinaus; ohne Netz zählt der gespeicherte Stand. */
  private async reminderSummary(examDays: number): Promise<SchoolSummary> {
    const last = Math.ceil(Math.max(LOOKAHEAD_DAYS, examDays) / 7);
    const weeks = await Promise.all(
      Array.from({ length: last + 1 }, (_, i) =>
        this.data.show(this.school.week(shiftDay(this.thisWeek, i * 7)), { background: i > 1 }),
      ),
    );
    return weeks.reduce((all, week) => mergeSummaries(all, week.value), noSummary);
  }
  private reminderText(r: Reminder): string {
    return r.kind === "exam"
      ? this.t.reminderExam(r.title, r.days)
      : this.t.reminderHomework(r.title, r.days);
  }
  /** Reads only GitHub's releases tagged `native-`; the user opens the page themselves. */
  async checkUpdate(silent: boolean) {
    if (!this.gateway.appVersion || this.updateStatus === "checking") return;
    this.updateStatus = silent ? "" : "checking";
    try {
      this.appVersion = await this.gateway.appVersion();
      const response = await globalThis.fetch(NATIVE_RELEASES_API, {
        headers: { Accept: "application/vnd.github+json" },
        cache: "no-store",
        credentials: "omit",
        redirect: "error",
        referrerPolicy: "no-referrer",
        signal: AbortSignal.timeout(15_000),
      });
      const notice =
        response.status === 404
          ? null
          : response.ok
            ? newerNativeRelease(await response.json(), this.appVersion)
            : (() => {
                throw new Error("status");
              })();
      this.updateNotice = notice;
      this.updateStatus = silent || notice ? "" : "none";
    } catch {
      this.updateStatus = silent ? "" : "failed";
    }
    this.changeDetector.markForCheck();
  }
  async openUpdatePage() {
    if (this.updateNotice && this.gateway.openExternal)
      await this.gateway.openExternal(this.updateNotice.url).catch(() => undefined);
  }
  onKey(event: KeyboardEvent) {
    const target = event.target as HTMLElement | null;
    const typing =
      !!target &&
      (["INPUT", "TEXTAREA", "SELECT"].includes(target.tagName) ||
        target.isContentEditable);
    if (event.key === "Escape") {
      if (this.lookAsk) { this.closeLookAsk(); event.preventDefault(); return; }
      if (this.lessonNoteEditor) { this.lessonNoteEditor = undefined; event.preventDefault(); return; }
      if (this.lessonDetail) { this.lessonDetail = undefined; event.preventDefault(); return; }
      if (this.searchOpen) { this.closeSearch(); event.preventDefault(); return; }
      if (this.moreOpen) { this.moreOpen = false; event.preventDefault(); return; }
    }
    const command = shortcutFor(
      { key: event.key, ctrlKey: event.ctrlKey, metaKey: event.metaKey, altKey: event.altKey, typing },
      this.visibleViews,
    );
    if (command && this.runCommand(command)) event.preventDefault();
  }
  onCommand(id: unknown) {
    const command = typeof id === "string" ? menuCommand(id) : null;
    if (command) this.runCommand(command);
  }
  private runCommand(command: ShortcutCommand): boolean {
    if (!this.inApp) return false;
    switch (command.kind) {
      case "go":
        if (!(this.visibleViews as string[]).includes(command.view)) return false;
        void this.navigate(command.view as View);
        return true;
      case "refresh":
        void this.refresh();
        return true;
      case "print-excuse":
        this.excuseFormOpen = true;
        this.reportFormOpen = false;
        void this.navigate("absences");
        return true;
      case "today":
        void this.goToday();
        return true;
      case "search":
        this.openSearch();
        return true;
      case "week":
        void this.changeWeek(command.offset);
        return true;
      case "settings":
        void this.navigate("settings");
        return true;
      case "shortcuts":
        this.showShortcuts = true;
        void this.navigate("settings");
        return true;
      case "check-update":
        void this.navigate("settings").then(() => this.checkUpdate(false));
        return true;
    }
  }
  start = this.monday(new Date());
  timetableDay = Math.min((new Date().getDay() + 6) % 7, 4);

  constructor() {
    this.data.onAuthLost = () => this.sessionLost();
    this.edu.onAuthLost = () => this.eduSessionLost();
    void this.boot();
    const applySystemTheme = () => {
      this.syncDocumentTheme();
      this.changeDetector.markForCheck();
    };
    this.darkPreference?.addEventListener("change", applySystemTheme);
    this.document.documentElement.lang = this.language;
    this.syncDocumentTheme();
    void this.gateway.setLanguage?.(this.language).catch(() => undefined);
    if (this.updateAutoCheck) void this.checkUpdate(true);
    const window = this.document.defaultView;
    const timer = window?.setInterval(() => {
      if (this.document.visibilityState === "visible") void this.syncSettings();
    }, 120_000);
    // Reminders also check while the window is hidden or the tab is in the background.
    const remindTimer = window?.setInterval(() => this.remindTick(), REMIND_INTERVAL_MS);
    const clockTimer = window?.setInterval(() => {
      this.nowDate = new Date();
      this.changeDetector.markForCheck();
    }, 30_000);
    this.destroy.onDestroy(() => {
      if (clockTimer !== undefined) window?.clearInterval(clockTimer);
      clearTimeout(this.schoolTimer);
      if (timer !== undefined) window?.clearInterval(timer);
      if (remindTimer !== undefined) window?.clearInterval(remindTimer);
      this.darkPreference?.removeEventListener("change", applySystemTheme);
      this.syncClient.disconnect();
    });
  }

  get language(): Lang {
    if (this.preferences.languageCode !== "system")
      return this.preferences.languageCode;
    return this.document.defaultView?.navigator.language
      .toLowerCase()
      .startsWith("en")
      ? "en"
      : "de";
  }
  get dark(): boolean {
    return (
      this.preferences.themeMode === "dark" ||
      (this.preferences.themeMode === "system" &&
        this.darkPreference?.matches === true)
    );
  }
  get t() {
    return words[this.language];
  }
  get inApp(): boolean {
    return this.connected || this.offline || this.eduOnly;
  }
  get visibleViews(): View[] {
    if (this.eduOnly) return onlyEdu;
    const hours = !!this.data.live<Area<unknown>>("office-classes").value?.released;
    // Das Format der Dienste ist nicht bestätigt: ohne erkannte Zeile kein Eintrag.
    const services = ["class-services", "class-exemptions"].some((key) => this.data.live<Area<unknown[]>>(key).value?.data?.length);
    return this.memo("views", [hours, services], () => [...this.views, ...(hours ? (["officehours"] as const) : []), ...(services ? (["services"] as const) : [])]);
  }
  private localStorage(): Storage | undefined {
    try {
      return this.document.defaultView?.localStorage;
    } catch {
      return undefined;
    }
  }
  private findSavedEdu() {
    return EduvidualCache.latest(this.localStorage());
  }
  async openSavedEdu() {
    const saved = this.savedEdu;
    if (!saved || this.busy || this.inApp) return;
    this.eduOnly = true;
    this.error = "";
    this.active = "eduvidual";
    await this.openEduProfile(saved.profile);
    void this.restoreEdu();
  }
  leaveEduOnly() {
    if (this.busy || this.eduForumBusy || this.eduNotificationBusy || this.documentsBusy) return;
    this.eduOnly = false;
    this.eduUser = "";
    this.closeCourse();
    this.edu.open("");
    this.eduDrafts = this.drafts = undefined;
    this.active = "home";
    this.savedEdu = this.findSavedEdu();
    this.changeDetector.markForCheck();
  }
  get canRememberLogin() {
    return this.gateway.connectSaved !== undefined;
  }
  get canSyncDocuments() {
    return this.gateway.syncDocuments !== undefined;
  }
  get locale() {
    return this.language === "de" ? "de-AT" : "en-GB";
  }
  get end() {
    return this.addDays(this.start, 6);
  }
  get weekLabel() {
    return `${this.displayDate(this.start)} – ${this.displayDate(this.end, true)}`;
  }
  get days() {
    const weekend = [5, 6].some((i) =>
      this.summary.lessons.some(
        (l) => l.date === this.stamp(this.addDays(this.start, i)),
      ),
    );
    return Array.from({ length: weekend ? 7 : 5 }, (_, i) =>
      this.addDays(this.start, i),
    );
  }
  get timetableDays(): Date[] {
    return this.dayView
      ? [this.days[Math.min(this.timetableDay, this.days.length - 1)]]
      : this.days;
  }
  get currentItems(): SchoolItem[] {
    return this.active === "exams"
      ? this.summary.exams
      : this.active === "homeworks"
        ? this.summary.homeworks
        : this.active === "absences"
          ? this.absences.filter(
              (item) =>
                this.absenceFilter === "all" ||
                (this.absenceState(item) === "excused") ===
                  (this.absenceFilter === "excused"),
            )
          : this.active === "messages"
            ? this.messages
            : this.eduItems;
  }
  private monday(date: Date): Date {
    const d = new Date(date.getFullYear(), date.getMonth(), date.getDate());
    d.setDate(d.getDate() - ((d.getDay() + 6) % 7));
    return d;
  }
  private addDays(date: Date, count: number): Date {
    const d = new Date(date);
    d.setDate(d.getDate() + count);
    return d;
  }
  private stamp(date: Date): number {
    return (
      date.getFullYear() * 10000 + (date.getMonth() + 1) * 100 + date.getDate()
    );
  }
  displayDate(date: Date, year = false) {
    return new Intl.DateTimeFormat(this.locale, {
      day: "numeric",
      month: "short",
      ...(year ? { year: "numeric" as const } : {}),
    }).format(date);
  }
  dayName(date: Date) {
    return new Intl.DateTimeFormat(this.locale, { weekday: "short" }).format(
      date,
    );
  }
  isToday(date: Date) {
    return this.stamp(date) === this.stamp(this.nowDate);
  }
  lessonsFor(date: Date): Lesson[] {
    const key = this.stamp(date);
    const day = this.summary.lessons
      .filter((l) => l.date === key)
      .sort((a, b) => a.startTime - b.startTime);
    return flagValue(this.preferences, "mergeDoubleLessons") ? mergeDoubles(day) : day;
  }
  time(value: number) {
    return `${Math.floor(value / 100)
      .toString()
      .padStart(2, "0")}:${(value % 100).toString().padStart(2, "0")}`;
  }
  itemDate(value: number | string | null | undefined): string {
    if (value == null || value === "" || value === 0) return this.t.unknownDate;
    const text = String(value);
    let date: Date;
    if (/^\d{8}$/.test(text))
      date = new Date(
        +text.slice(0, 4),
        +text.slice(4, 6) - 1,
        +text.slice(6, 8),
      );
    else date = new Date(value);
    return isNaN(date.getTime()) ? text : this.displayDate(date, true);
  }
  setLanguage(value: SyncSettings["languageCode"]) {
    this.applyPreferences({ ...this.preferences, languageCode: value });
    void this.syncSettings();
  }

  setTheme(value: SyncSettings["themeMode"]) {
    this.applyPreferences({ ...this.preferences, themeMode: value });
    void this.syncSettings();
  }

  setAppearance<K extends keyof SyncSettings>(key: K, value: SyncSettings[K]) {
    this.applyPreferences({ ...this.preferences, [key]: value });
    if (key === "subjectColorSource") this.loadSubjectColors();
    void this.syncSettings();
  }

  /** Home cards the web app can show; the others are kept for the sync. */
  readonly startTabs = START_TABS;
  readonly homeSupported = ["now", "day", "exams", "homework", "absences", "changes", "eduvidual", "holidays", "messages", "news"];
  get homeCards(): string[] {
    return homeCardOrder(this.preferences.homeCardOrder).filter((id) =>
      this.homeSupported.includes(id),
    );
  }
  homeShown(id: string): boolean {
    return !homeHiddenCards(this.preferences.homeHiddenCards).includes(id);
  }
  homeIndex(id: string): number {
    return homeCardOrder(this.preferences.homeCardOrder).indexOf(id);
  }
  toggleHomeCard(id: string) {
    const hidden = homeHiddenCards(this.preferences.homeHiddenCards);
    this.setAppearance(
      "homeHiddenCards",
      hidden.includes(id) ? hidden.filter((h) => h !== id) : [...hidden, id],
    );
  }
  get homeLessons(): Lesson[] {
    return this.homeSummary.lessons;
  }
  /** Plain-text news of today; empty when the school publishes none. */
  get homeNews(): { title: string; text: string }[] {
    const items = this.data.live<SchoolItem[]>(`news:${this.todayNumber}`).value;
    return this.memo("news", [items], () =>
      (items ?? noItems)
        .map((item) => ({ title: this.eduText(item.title), text: this.eduText(item.description) }))
        .filter((item) => item.title || item.text),
    );
  }
  get plannerLessons(): PromptLesson[] {
    const weeks = [-14, -7, 0].map((days) => this.data.live<SchoolSummary>(`week:${shiftDay(this.thisWeek, days)}`).value);
    const today = this.todayNumber;
    return this.memo("planner-lessons", [...weeks, today], () =>
      weeks
        .flatMap((week) => week?.lessons ?? [])
        .filter((lesson) => lesson.date >= shiftDay(today, -14) && lesson.date <= today)
        .map((lesson) => ({
          date: lesson.date,
          startTime: lesson.startTime,
          subject: lesson.subjects[0]?.name ?? "",
          cancelled: lessonKind(lesson) === "cancelled",
        })),
    );
  }
  plannerImported = 0;
  /** Exams, class book and released grades; grades are written to the grade book like Flutter does on sync. */
  private async loadPlanner(options: RefreshOptions<any> = {}): Promise<void> {
    const book = this.workspace;
    if (!this.gateway.plannerData || !book) return;
    this.plannerImported = 0;
    const [live] = await Promise.all([
      this.data.show(this.school.planner(this.todayNumber), options),
      ...[-14, -7, 0].map((days) => this.data.show(this.school.week(shiftDay(this.thisWeek, days)), options)),
    ]);
    const data = live.value as PlannerData | undefined;
    if (!data || live.failure || book !== this.workspace) return;
    const changes = importChanges(book.grades(), new Set(book.dismissedExams()), data.exams, data.grades, new Date());
    for (const entry of changes) book.saveGrade(entry);
    this.plannerImported = changes.length;
    if (changes.length) this.workspaceChanged();
    this.changeDetector.markForCheck();
  }
  get homeChanges(): Lesson[] {
    return this.memo("changes", [this.homeLessons, this.nowDate], () => upcomingChanges(this.homeLessons, this.nowDate));
  }
  get homeHoliday(): HolidayInfo | null {
    return nextHoliday(this.absenceCalendar?.holidays ?? [], new Date());
  }
  /** Die Schule zählt genauer als die geladene Liste; ohne diese Auskunft zählt die Liste. */
  get schoolUnread(): number {
    return this.data.live<Area<number>>("message-status").value?.data ?? unreadCount(this.messages);
  }
  get chatUnread(): number {
    return this.edu.live<Area<number>>("conversations-unread").value?.data ?? 0;
  }
  get unreadMessages(): number {
    return this.schoolUnread + this.chatUnread;
  }
  kindLabel(lesson: Lesson): string {
    return this.t.lessonKinds[lessonKind(lesson)];
  }
  kindOf(lesson: Lesson): LessonKind {
    return lessonKind(lesson);
  }
  readonly legendKinds: LessonKind[] = ["cancelled", "substitution", "roomChange", "exam", "additional"];

  // --- Flutter-style shell: navigation groups, start screen, week grid, onboarding steps.
  get u() {
    return shellWords[this.language];
  }
  /** Sidebar (wide screens). */
  readonly sidebarViews: View[] = ["home", "timetable", "homeworks", "grades", "absences", "search", "planner", "messages", "eduvidual", "officehours", "services"];
  /** What the "More" sheet of the bottom bar lists. */
  private readonly moreOrder: View[] = ["search", "absences", "messages", "planner", "eduvidual", "officehours", "services", "settings"];
  get moreViews(): View[] {
    const visible = this.visibleViews;
    return this.memo("more", [visible], () => this.moreOrder.filter((view) => visible.includes(view)));
  }
  // --- Look
  get look(): Look {
    return lookOf(this.preferences.look);
  }
  get lookMode(): LookMode {
    return this.dark ? (this.preferences.amoledDark ? "amoled" : "dark") : "light";
  }
  private readonly lookKey = "schulpult.lookChosen";
  private lookSeen = this.localStorage()?.getItem(this.lookKey) === "1";
  /** Noch nie gewählt, auch nicht auf einem abgeglichenen Gerät. */
  private get lookPending(): boolean {
    return !this.lookSeen && this.preferences.look === undefined;
  }
  /** Wer schon ein Profil hat, wird nach dem Update genau einmal gefragt; dahinter lädt alles weiter. */
  get lookAsk(): boolean {
    return this.inApp && !this.obStep && this.lookPending;
  }
  /** Schließen heißt Linienplan; hochgeladen wird erst eine echte Auswahl. */
  closeLookAsk(): void {
    this.lookSeen = true;
    try {
      this.localStorage()?.setItem(this.lookKey, "1");
    } catch {
      // Gesperrter Speicher: gilt nur bis zum nächsten Start.
    }
  }
  takeLook(look: Look): void {
    this.closeLookAsk();
    this.setAppearance("look", look);
  }
  /** Farbe der Browser- und Statusleiste: dieselbe wie ganz oben auf der Seite. */
  private get chromeColor(): string {
    const colors = lookColors(this.look, this.lookMode);
    if (this.look !== "block" || !this.inApp || this.obStep || this.active !== "home" || !this.nowJoined) return colors["header"];
    const state = nowState(this.nowLessons, this.nowDate);
    const subject = state.kind === "lesson" ? (state.lesson.subjects[0]?.name ?? "") : "";
    return subject ? subjectPair(this.look, this.dark, subject, this.subjectColorMap[subject.toUpperCase()])[0] : colors["now"];
  }
  private shownChrome = "";
  ngDoCheck(): void {
    const color = this.chromeColor;
    const shown = `${this.look} ${this.lookMode} ${color}`;
    if (shown === this.shownChrome) return;
    this.shownChrome = shown;
    this.syncDocumentTheme();
    this.document.querySelector?.('meta[name="theme-color"]')?.setAttribute("content", color);
  }
  fontLicenses: string[] = [];
  async toggleFontLicenses(): Promise<void> {
    if (this.fontLicenses.length) this.fontLicenses = [];
    else {
      const { fontLicenses } = await import("./font-licenses");
      this.fontLicenses = fontLicenses;
    }
    this.changeDetector.markForCheck();
  }
  get themeChoice(): "system" | "light" | "dark" | "amoled" {
    if (this.preferences.themeMode === "dark" && this.preferences.amoledDark) return "amoled";
    return this.preferences.themeMode;
  }
  setThemeChoice(choice: "system" | "light" | "dark" | "amoled"): void {
    if (choice === "amoled") {
      this.applyPreferences({ ...this.preferences, themeMode: "dark", amoledDark: true });
    } else if (choice === "dark") {
      this.applyPreferences({ ...this.preferences, themeMode: "dark", amoledDark: false });
    } else {
      this.applyPreferences({ ...this.preferences, themeMode: choice });
    }
    void this.syncSettings();
  }
  reportFormOpen = false;
  excuseFormOpen = false;
  /** Vom Server als gelesen markiert, weil der volle Text geladen wurde. */
  messageRead(item: SchoolItem): void {
    this.data.update<UntisMessage[]>("messages", (items) => items.map((other) => (other.id === item.id ? { ...other, isRead: true } : other)));
    this.data.update<Area<number>>("message-status", (area) => ({ ...area, data: Math.max(0, (area.data ?? 0) - 1) }));
  }
  readonly plainText = (html: unknown, lines = false) => this.descriptionText(typeof html === "string" ? html : "", lines);
  readonly dateText = (value: unknown) => this.itemDate(value as string);
  readonly sizeText = (bytes: number) => this.fileSize(bytes);
  get openTodosCount(): number {
    return this.workspace?.todos().filter((t) => !t.done).length ?? 0;
  }
  get pendingExamPromptsCount(): number {
    if (!this.workspace) return 0;
    return pendingPrompts(this.workspace.grades(), this.plannerLessons, this.nowDate).length;
  }
  /** Non-zero when a grade/todo changes inside GradesView/PersonalPanel/ExamPlanner. */
  workspaceRevision = 0;
  moreOpen = false;
  legendOpen = false;
  nowDate = new Date();
  onboardStep: ObStep | null = "welcome";
  manualSchool = false;
  schoolQuery = "";
  schoolHits: SchoolHit[] = [];
  schoolSearching = false;
  schoolSearchFailed = false;
  private schoolTimer?: ReturnType<typeof setTimeout>;
  private schoolRun = 0;
  private readonly onboardedKey = "schulpult-native.onboarded.v1";

  /** Normalised step: before sign-in only welcome/school/login exist, afterwards edu/account/done. */
  get obStep(): ObStep | null {
    const step = this.onboardStep;
    if (this.starting) return null;
    if (this.signInOpen && !this.connected) return "login";
    if (this.inApp) return step === "edu" || step === "account" || step === "done" ? step : null;
    return step === "look" || step === "school" || step === "login" ? step : "welcome";
  }
  get obNumber(): number {
    return this.obSteps.indexOf(this.obStep ?? "welcome") + 1;
  }
  /** Der Look kommt vor der Schulsuche; wer schon gewählt hat, überspringt den Schritt. */
  private readonly allSteps: ObStep[] = ["welcome", "look", "school", "login", "edu", "account", "done"];
  private askLookFirst = this.lookPending;
  get obSteps(): ObStep[] {
    return this.memo("steps", [this.askLookFirst], () => this.allSteps.filter((step) => step !== "look" || this.askLookFirst));
  }
  get canSearchSchools(): boolean {
    return !!this.gateway.searchSchools;
  }
  startOnboarding(step: ObStep): void {
    this.onboardStep = step;
    this.error = "";
  }
  onSchoolInput(): void {
    clearTimeout(this.schoolTimer);
    const query = this.schoolQuery.trim();
    this.schoolSearchFailed = false;
    if (query.length < 3 || !this.gateway.searchSchools) {
      this.schoolHits = [];
      this.schoolSearching = false;
      return;
    }
    this.schoolSearching = true;
    const run = ++this.schoolRun;
    this.schoolTimer = setTimeout(async () => {
      try {
        const hits = await this.gateway.searchSchools!(query);
        if (run === this.schoolRun) this.schoolHits = hits;
      } catch {
        if (run === this.schoolRun) {
          this.schoolHits = [];
          this.schoolSearchFailed = true;
        }
      } finally {
        if (run === this.schoolRun) this.schoolSearching = false;
        this.changeDetector.markForCheck();
      }
    }, 350);
  }
  pickSchool(hit: SchoolHit): void {
    this.login.server = hit.server;
    this.login.school = hit.loginName;
    this.schoolSchoolName = hit.displayName;
    this.startOnboarding("login");
  }
  schoolSchoolName = "";
  get schoolChosen(): boolean {
    return !!this.login.server && !!this.login.school;
  }
  /** After sign-in: first run offers the optional Eduvidual, account, and done steps. */
  private afterSignIn(): void {
    const seen = this.localStorage()?.getItem(this.onboardedKey) === "1";
    this.onboardStep = seen ? null : this.eduLoaded ? "account" : "edu";
    if (this.onboardStep === "account" && this.syncConnected) this.onboardStep = "done";
  }
  nextOnboarding(): void {
    if (this.onboardStep === "edu") this.onboardStep = this.syncConnected ? "done" : "account";
    else if (this.onboardStep === "account") this.onboardStep = "done";
    else this.finishOnboarding();
  }
  finishOnboarding(): void {
    try {
      this.localStorage()?.setItem(this.onboardedKey, "1");
    } catch {
      // storage is blocked: the steps simply show again next time
    }
    this.onboardStep = null;
    this.askLookFirst = false;
    this.error = "";
  }
  async onboardEdu(): Promise<void> {
    await this.connectEdu();
    if (this.eduLoaded) this.nextOnboarding();
  }
  async onboardSync(): Promise<void> {
    await this.connectSync();
    if (this.syncConnected) this.onboardStep = "done";
  }

  get firstName(): string {
    const raw = (this.eduOnly ? this.eduAccount : this.login.username).split("@")[0].split(/[._-]/)[0];
    return raw ? raw[0].toUpperCase() + raw.slice(1) : "";
  }
  get accountName(): string {
    return this.eduOnly ? this.eduAccount : this.login.username;
  }
  initialsOf(name: string): string {
    return initials(name);
  }
  get greeting(): string {
    const key = greetingKey(this.nowDate);
    const text = key === "morning" ? this.u.goodMorning : key === "day" ? this.u.goodDay : this.u.goodEvening;
    return this.firstName ? `${text}, ${this.firstName}` : text;
  }
  get todayLabel(): string {
    return new Intl.DateTimeFormat(this.locale, { weekday: "long", day: "numeric", month: "long" }).format(this.nowDate);
  }
  get todayNumber(): number {
    return this.stamp(this.nowDate);
  }
  get todayLessons(): Lesson[] {
    const key = this.todayNumber;
    const lessons = this.homeLessons;
    const merge = flagValue(this.preferences, "mergeDoubleLessons");
    return this.memo("today", [lessons, key, merge], () => {
      const day = lessons.filter((l) => l.date === key).sort((a, b) => a.startTime - b.startTime);
      return merge ? mergeDoubles(day) : day;
    });
  }
  /** Eigene Fachfarben der Schule nach Kürzel; leer, solange die Palette des Looks gilt. */
  get subjectColorMap(): Record<string, string> {
    const master = this.preferences.subjectColorSource === "webuntis" ? this.data.live<MasterData>("master").value : undefined;
    return this.memo("colors", [master], () =>
      Object.fromEntries((master?.subjects ?? []).filter((s) => s.color).map((s) => [s.name.toUpperCase(), s.color!])),
    );
  }
  /** Bei „Farben der Schule“ werden die Stammdaten gebraucht. */
  private loadSubjectColors(): void {
    if (this.preferences.subjectColorSource === "webuntis" && this.gateway.masterData) void this.data.show(this.school.master(), { background: true });
  }
  /** Heute und die Tage bis zur nächsten Stunde; in den Ferien liegt sie einige Wochen weiter. */
  get nowLessons(): Lesson[] {
    const later = this.weeksAhead.map((monday) => this.data.live<SchoolSummary>(`week:${monday}`).value?.lessons);
    const { todayLessons: today, todayNumber } = this;
    const home = this.homeLessons;
    return this.memo("now", [today, home, todayNumber, ...later], () => [
      ...today,
      ...home.filter((l) => l.date > todayNumber),
      ...later.flatMap((lessons) => lessons ?? []).filter((l) => l.date > shiftDay(todayNumber, 7)),
    ]);
  }
  private get weeksAhead(): number[] {
    return this.memo("ahead", [this.thisWeek], () => [1, 2, 3, 4].map((week) => shiftDay(this.thisWeek, week * 7)));
  }
  /** „Jetzt“ bildet mit dem Kopf eine Fläche, wenn es in der eigenen Reihenfolge vor dem Tag kommt. */
  get nowJoined(): boolean {
    return this.homeShown("now") && (!this.homeShown("day") || this.homeIndex("now") < this.homeIndex("day"));
  }
  tint(lesson: Lesson): Record<string, string> {
    return this.tintOf(lesson.subjects[0]?.name ?? "");
  }
  tintOf(subject: string): Record<string, string> {
    return subjectVars(this.look, this.dark, subject, this.subjectColorMap[subject.toUpperCase()]);
  }
  private get weekWide(): GridLayout {
    return layoutWeek(this.days.map((day) => this.lessonsFor(day)));
  }
  /** Gleichzeitige Stunden stehen immer nebeneinander; reicht die Breite nicht, gilt die Tagesansicht. */
  get weekTooNarrow(): boolean {
    return this.preferences.defaultTimetableView !== "day" && !weekFits(this.weekWide, this.flag("showLegend"));
  }
  get dayView(): boolean {
    return this.preferences.defaultTimetableView === "day" || this.weekTooNarrow;
  }
  get shownDay(): Lesson[] {
    return this.lessonsFor(this.timetableDays[0]);
  }
  /** One row per distinct start time of the visible days. */
  get grid(): GridLayout {
    return layoutWeek(this.timetableDays.map((day) => this.lessonsFor(day)));
  }
  /** Subjects of the shown week with their long names, for the legend. */
  get weekSubjects(): { name: string; longName: string }[] {
    const seen = new Map<string, string>();
    for (const lesson of this.summary.lessons) {
      const subject = lesson.subjects[0];
      if (subject && !seen.has(subject.name)) seen.set(subject.name, subject.longName || subject.name);
    }
    return [...seen].map(([name, longName]) => ({ name, longName })).sort((a, b) => a.name.localeCompare(b.name));
  }
  get weekNumber(): number {
    return isoWeek(this.start);
  }
  get planSubtitle(): string {
    const last = this.days[this.days.length - 1];
    const range = `${this.displayDate(this.start)} – ${this.displayDate(last, true)}`;
    return this.u.planSubtitle(this.weekNumber, range);
  }
  get isTaskView(): boolean {
    return this.active === "homeworks" || this.active === "exams";
  }
  isMoreActive(): boolean {
    return this.moreViews.includes(this.active);
  }
  async openMore(view: View): Promise<void> {
    this.moreOpen = false;
    await this.navigate(view);
  }
  get moreBadge(): number {
    return this.unreadMessages;
  }
  readonly navIcons: Record<View, string> = {
    home: "home",
    timetable: "plan",
    exams: "exam",
    homeworks: "tasks",
    grades: "grades",
    planner: "planner",
    search: "search",
    absences: "absences",
    messages: "mail",
    officehours: "clock",
    services: "list",
    eduvidual: "book",
    settings: "gear",
  };
  navLabel(view: View): string {
    switch (view) {
      case "home":
        return this.u.navHome;
      case "timetable":
        return this.u.navPlan;
      case "homeworks":
        return this.u.navTasks;
      case "grades":
        return this.u.navGrades;
      case "search":
        return this.u.searchRooms;
      case "planner":
        return this.t.planner;
      default:
        return this.t[view];
    }
  }
  get navViews(): View[] {
    return this.sidebarViews.filter((view) => this.visibleViews.includes(view));
  }
  get bottomItems(): { view: View; icon: string; label: string; active: boolean }[] {
    const views: View[] = this.eduOnly ? ["eduvidual"] : ["home", "timetable", "homeworks", "grades"];
    return views.map((view) => ({
      view,
      icon: this.navIcons[view],
      label: view === "homeworks" ? this.u.navTasks : view === "grades" ? this.u.navGrades : this.navLabel(view),
      active: view === "homeworks" ? this.isTaskView : this.active === view,
    }));
  }
  holidayDate(ms: number): string {
    return this.displayDate(new Date(new Date(ms).getUTCFullYear(), new Date(ms).getUTCMonth(), new Date(ms).getUTCDate()), true);
  }

  // --- Profiles: data is stored per profile id; this lists, switches and removes them.
  private readonly profiles = new ProfileRegistry(this.localStorage());
  knownProfiles: KnownProfile[] = this.profiles.list();
  profileRemoving = "";
  get activeProfileId(): string {
    return this.workspace?.id ?? "";
  }
  profileLabel(profile: KnownProfile): string {
    return `${profile.username} · ${profile.school}`;
  }
  /** Fills the sign-in form; the password is always typed again. */
  useProfile(profile?: KnownProfile) {
    this.login = {
      server: profile?.server ?? "",
      school: profile?.school ?? "",
      username: profile?.username ?? "",
      password: "",
    };
  }
  async switchProfile(profile?: KnownProfile) {
    if (this.busy) return;
    if (this.inApp) await this.signOut(!!profile && !!this.gateway.connectProfile, true);
    if (this.inApp) return;
    this.useProfile(profile);
    if (!profile) return;
    // Gespeichertes sofort zeigen; ohne gespeicherten Stand und ohne gespeicherte Anmeldung direkt zum Passwort.
    const connect = this.gateway.connectProfile?.bind(this.gateway);
    if (connect || (await this.cache.peek(profile.id, "index:week"))) {
      void this.openSaved(profile);
      if (!connect) this.loginRejected = true;
      else if (!(await this.reconnect(() => connect(profile.id))) && this.loginRejected) this.signInOpen = true;
    } else this.startOnboarding("login");
    this.changeDetector.markForCheck();
  }
  async removeProfile(id: string) {
    if (this.workspace?.id === id) {
      await this.signOut();
      if (this.inApp) return;
    }
    await this.gateway.forgetProfile?.(id).catch(() => undefined);
    this.profiles.remove(id);
    await this.clearSaved(id);
    await this.clearFiles(id);
    this.knownProfiles = this.profiles.list();
    this.savedEdu = this.findSavedEdu();
    this.profileRemoving = "";
    this.changeDetector.markForCheck();
  }
  private async clearFiles(id: string): Promise<void> {
    const kv = indexedDbKv(this.document.defaultView?.indexedDB);
    await (kv ? new EduFileStore(kv, id, "").clearProfile() : Promise.resolve()).catch(() => undefined);
  }

  readonly localFlags = LOCAL_FLAGS;
  readonly deviceFlags = DEVICE_FLAGS;
  readonly deviceNumbers = DEVICE_NUMBERS;
  readonly deviceTimes = DEVICE_TIMES;
  flag(key: FlagKey): boolean {
    return flagValue(this.preferences, key);
  }
  setFlag(key: FlagKey, value: boolean) {
    this.setAppearance(key, value);
  }
  numberSetting(key: NumberKey): number {
    return numberValue(this.preferences, key);
  }
  timeSetting(key: NumberKey): string {
    return minutesToTime(this.numberSetting(key));
  }
  /** Invalid input is dropped and the stored value shown again. */
  setNumber(key: NumberKey, raw: unknown) {
    const value = parseNumberSetting(key, raw);
    if (value === null) this.changeDetector.markForCheck();
    else this.setAppearance(key, value);
  }

  /** Swaps with the next card in that direction that the web app shows. */
  moveHomeCard(id: string, step: -1 | 1) {
    const order = homeCardOrder(this.preferences.homeCardOrder);
    const from = order.indexOf(id);
    let to = from + step;
    while (to >= 0 && to < order.length && !this.homeSupported.includes(order[to]))
      to += step;
    if (from < 0 || to < 0 || to >= order.length) return;
    [order[from], order[to]] = [order[to], order[from]];
    this.setAppearance("homeCardOrder", order);
  }
  private applyStartTab() {
    const view: Partial<Record<StartTab, View>> = {
      "/timetable": "timetable",
      "/filter": "search",
      "/grades": "grades",
      "/tasks": "homeworks",
      "/absences": "absences",
      "/messages": "messages",
    };
    this.active = (this.preferences.startTab && view[this.preferences.startTab]) || "home";
  }

  private readPreferences(): SyncSettings {
    try {
      const saved =
        this.document.defaultView?.localStorage.getItem(preferencesKey);
      if (saved) {
        const values = JSON.parse(saved);
        return {
          ...values,
          accentColor: [
            "blue",
            "teal",
            "green",
            "orange",
            "pink",
            "system",
          ].includes(values.accentColor)
            ? values.accentColor
            : "blue",
          look: LOOK_KEYS.includes(values.look) ? values.look : undefined,
          compactDensity: values.compactDensity === true,
          reduceMotion: values.reduceMotion === true,
          amoledDark: values.amoledDark === true,
          dimPastLessons: values.dimPastLessons !== false,
          defaultTimetableView:
            values.defaultTimetableView === "day" ? "day" : "week",
          startTab: (START_TABS as readonly string[]).includes(values.startTab)
            ? values.startTab
            : "/home",
          homeCardOrder: homeCardOrder(values.homeCardOrder),
          homeHiddenCards: homeHiddenCards(values.homeHiddenCards),
          absenceThresholdHours: clampSetting(values.absenceThresholdHours, ABSENCE_THRESHOLD),
          excuseDeadlineDays: clampSetting(values.excuseDeadlineDays, EXCUSE_DEADLINE),
          themeMode:
            values.themeMode === "light" || values.themeMode === "dark"
              ? values.themeMode
              : "system",
          languageCode:
            values.languageCode === "en" || values.languageCode === "system"
              ? values.languageCode
              : "de",
        };
      }
    } catch {
      /* Optional local preference persistence may be unavailable. */
    }
    return {
      themeMode: "system",
      languageCode: "de",
      accentColor: "blue",
      compactDensity: false,
      reduceMotion: false,
      amoledDark: false,
      dimPastLessons: true,
      defaultTimetableView: "week",
      absenceThresholdHours: ABSENCE_THRESHOLD.fallback,
      excuseDeadlineDays: EXCUSE_DEADLINE.fallback,
      startTab: "/home",
      homeCardOrder: homeCardOrder(undefined),
      homeHiddenCards: [],
    };
  }

  private syncDocumentTheme(): void {
    const root = this.document.documentElement;
    if (!root?.classList) return;
    const isDark = this.dark;
    root.classList.toggle("dark", isDark);
    root.classList.toggle("light", !isDark);
    root.classList.toggle("amoled", isDark && this.preferences.amoledDark);
    root.setAttribute?.("data-look", this.look);
    for (const [name, value] of Object.entries(lookVars(this.look, this.lookMode))) root.style?.setProperty(name, value);
  }

  private applyPreferences(settings: SyncSettings) {
    this.preferences = settings;
    this.document.documentElement.lang = this.language;
    this.syncDocumentTheme();
    void this.gateway.setLanguage?.(this.language).catch(() => undefined);
    try {
      this.document.defaultView?.localStorage.setItem(
        preferencesKey,
        JSON.stringify(settings),
      );
    } catch {
      /* Local rendering still works. */
    }
  }

  private applySyncedPreferences(sent: SyncSettings, remote: SyncSettings) {
    const result = { ...remote };
    for (const key of [
      "themeMode",
      "languageCode",
      "look",
      "accentColor",
      "compactDensity",
      "reduceMotion",
      "amoledDark",
      "dimPastLessons",
      "defaultTimetableView",
      "absenceThresholdHours",
      "excuseDeadlineDays",
      "startTab",
      "homeCardOrder",
      "homeHiddenCards",
    ] as const) {
      if (JSON.stringify(this.preferences[key]) !== JSON.stringify(sent[key])) {
        Object.assign(result, { [key]: this.preferences[key] });
        this.syncAgain = true;
      }
    }
    this.applyPreferences(result);
  }

  async connectSync() {
    if (this.syncBusy || this.syncConnected) return;
    this.syncBusy = true;
    this.syncResult = null;
    const sent = this.preferences;
    try {
      const synced = await this.syncClient.connect(
        this.syncEmail,
        this.syncPassword,
        sent,
      );
      this.syncConnected = true;
      this.applySyncedPreferences(sent, synced);
      await this.syncWorkspace();
      this.syncResult = "success";
    } catch {
      if (!this.syncConnected) this.syncClient.disconnect();
      this.syncResult = "error";
    } finally {
      this.syncPassword = "";
      this.syncBusy = false;
      this.changeDetector.markForCheck();
    }
    if (this.syncAgain) await this.syncSettings();
  }

  async syncSettings() {
    if (!this.syncConnected) return;
    if (this.syncBusy) {
      this.syncAgain = true;
      return;
    }
    this.syncBusy = true;
    this.syncResult = null;
    this.changeDetector.markForCheck();
    try {
      do {
        this.syncAgain = false;
        const sent = this.preferences;
        const synced = await this.syncClient.sync(sent);
        if (!this.syncConnected) return;
        this.applySyncedPreferences(sent, synced);
        await this.syncWorkspace();
        this.syncResult = "success";
      } while (this.syncAgain && this.syncConnected);
    } catch {
      if (this.syncConnected) this.syncResult = "error";
    } finally {
      this.syncBusy = false;
      this.changeDetector.markForCheck();
    }
  }

  disconnectSync() {
    this.syncClient.disconnect();
    this.syncConnected = false;
    this.syncAgain = false;
    this.syncResult = null;
    this.syncEmail = "";
    this.syncPassword = "";
  }

  /** Öffnet Notizen und gespeicherte Daten eines Profils; dasselbe Profil bleibt, wie es ist. */
  private async openWorkspace(known?: string): Promise<void> {
    const id = known ?? (await this.gateway.profileId());
    if (!id) return;
    if (this.workspace?.id !== id) {
      this.workspace = new PersonalWorkspace(id, this.localStorage());
      this.data.open(id);
      // Welche Bereiche die Schule freigibt, steht schon im Speicher; so springt das Menü nicht.
      for (const key of ["message-permissions", "message-status", "office-classes", "class-services", "class-exemptions"]) void this.data.peek(key);
    }
    if (this.login.server && this.login.school && this.login.username) {
      this.profiles.remember({ id, server: this.login.server, school: this.login.school, username: this.login.username });
      this.knownProfiles = this.profiles.list();
    }
    try {
      this.localStorage()?.setItem(openProfileKey, id);
    } catch {
      /* Beim nächsten Start ist eine Anmeldung nötig. */
    }
    const edu = this.openEduProfile(id);
    if (this.syncConnected) void this.syncSettings();
    await edu;
  }

  private async syncWorkspace(): Promise<void> {
    const workspace = this.workspace;
    if (!workspace || !this.syncConnected) return;
    const sent = workspace.snapshot();
    const sentEdits = workspace.editTimestamps();
    const merged = await this.syncClient.syncProfile(
      workspace.id,
      sent,
      sentEdits,
    );
    if (this.workspace === workspace && this.syncConnected)
      workspace.applySynced(merged, sent, sentEdits);
  }

  workspaceChanged(): void {
    this.workspaceRevision++;
    void this.syncSettings();
  }

  lessonDetail?: Lesson;
  private get lessonLive(): Live<LessonInfo> | undefined {
    return this.lessonDetail && this.data.live(this.school.lesson(this.lessonDetail).key);
  }
  /** Topic, homework and attachments from WebUntis; undefined while loading or when not offered. */
  get lessonExtra(): LessonInfo | undefined {
    const info = this.lessonLive?.value;
    return info && this.memo("lesson", [info], () => ({
      topic: this.eduText(info.topic),
      homework: info.homework.map((h) => this.eduText(h)),
      notes: this.eduText(info.notes),
      attachments: info.attachments.filter((a) => /^https:\/\//i.test(a.url) || a.name),
    }));
  }
  get lessonExtraLoading(): boolean {
    return !!this.lessonLive?.loading && !this.lessonLive.value;
  }
  openLesson(lesson: Lesson): void {
    this.lessonDetail = lesson;
    if (this.gateway.lessonInfo) void this.data.show(this.school.lesson(lesson));
  }
  get lessonExtraEmpty(): boolean {
    const x = this.lessonExtra;
    return !x || (!x.topic && !x.homework.length && !x.notes && !x.attachments.length);
  }
  safeUrl(url: string): string | null {
    return /^https:\/\//i.test(url) ? url : null;
  }
  get detailExams(): SchoolItem[] {
    const lesson = this.lessonDetail;
    if (!lesson) return [];
    return this.summary.exams.filter((exam) => Number(exam.date) === lesson.date);
  }
  entity(entity: { name: string; longName?: string }, teacher = false): string {
    return entityLabel(entity, teacher && flagValue(this.preferences, "preferLongTeacherNames"));
  }
  isReplaced = replaced;
  lessonDateLabel(lesson: Lesson): string {
    const d = String(lesson.date);
    return this.displayDate(new Date(+d.slice(0, 4), +d.slice(4, 6) - 1, +d.slice(6, 8)), true);
  }

  // --- Global search
  searchOpen = false;
  searchQuery = "";
  private searchCache?: { query: string; hits: SearchHit[] };
  openSearch() {
    if (!this.inApp) return;
    this.searchOpen = true;
    this.searchQuery = "";
    this.mobileNav = false;
    this.document.defaultView?.setTimeout(
      () => (this.document.getElementById("global-search") as HTMLInputElement | null)?.focus(),
      0,
    );
  }
  closeSearch() {
    this.searchOpen = false;
  }
  get searchHits(): SearchHit[] {
    const key = `${this.searchQuery}|${this.workspaceRevision}|${this.dataRevision}|${this.stamp(this.start)}|${this.language}`;
    if (this.searchCache?.query !== key) {
      this.searchCache = {
        query: key,
        hits: search(this.searchQuery, this.searchSources(), this.stamp(this.nowDate)),
      };
    }
    return this.searchCache.hits;
  }
  get searchGroups() {
    return grouped(this.searchHits);
  }
  searchSources(): SearchSources {
    return this.memo(
      "sources",
      [this.dataRevision, this.workspaceRevision, this.workspace, this.stamp(this.start), this.language, this.eduOnly],
      () => this.buildSearchSources(),
    );
  }
  private buildSearchSources(): SearchSources {
    const t = this.t;
    const workspace = this.workspace;
    const courses = this.eduItems;
    const week = mergeSummaries(this.summary, this.homeSummary);
    return {
      ...emptySources,
      pages: [...(this.visibleViews as View[])].map((view) => ({
        title: t[view],
        keywords: (t.searchKeywords as Record<string, string>)[view] ?? "",
        view,
      })),
      lessons: [...this.summary.lessons, ...this.homeLessons],
      exams: week.exams,
      homeworks: week.homeworks,
      messages: this.messages,
      todos: workspace?.todos() ?? [],
      notes: workspace?.notes() ?? new Map(),
      grades: workspace?.grades() ?? [],
      courses,
      files: courses.flatMap((course) =>
        (this.edu.live<EduCourse>(`course:${course.id}`).value?.files ?? []).map((file) => ({
          courseId: Number(course.id),
          courseTitle: course.title,
          moduleId: file.moduleId,
          name: file.name,
        })),
      ),
      assignments: courses.flatMap((course) => {
        const rows = this.edu.live<EduGroupRow[]>(`group:assignments:${course.id}`).value ?? [];
        return rows.map((row) => ({
          courseId: Number(course.id),
          courseTitle: course.title,
          id: row.id,
          title: row.title,
          detail: row.detail,
        }));
      }),
    };
  }
  async openHit(hit: SearchHit) {
    this.searchOpen = false;
    const view = hit.target.view as View;
    if (!(this.visibleViews as View[]).includes(view)) return;
    if (hit.target.date) {
      const d = String(hit.target.date);
      this.start = this.monday(new Date(+d.slice(0, 4), +d.slice(4, 6) - 1, +d.slice(6, 8)));
    }
    await this.navigate(view);
    const course = hit.target.courseId
      ? this.eduItems.find((item) => Number(item.id) === hit.target.courseId)
      : undefined;
    if (course && this.active === "eduvidual") await this.openCourse(course);
  }
  onSearchKey(event: KeyboardEvent) {
    if (event.key === "Escape") this.closeSearch();
    else if (event.key === "Enter" && this.searchHits[0]) void this.openHit(this.searchHits[0]);
  }

  openLessonNote(lesson: Lesson): void {
    if (!this.workspace) return;
    const subject = lesson.subjects[0]?.name.toUpperCase() ?? "";
    const key = `L:${lesson.date}:${subject}:${lesson.startTime}`;
    const subjectKey = `S:${subject}`;
    this.lessonNoteEditor = {
      key,
      subject,
      text: this.workspace.note(key),
      subjectKey,
      subjectText: this.workspace.note(subjectKey),
    };
  }

  saveLessonNote(): void {
    const note = this.lessonNoteEditor;
    if (!this.workspace || !note) return;
    this.workspace.saveNote(note.key, note.text);
    if (note.subject) this.workspace.saveNote(note.subjectKey, note.subjectText);
    this.lessonNoteEditor = undefined;
    this.workspaceChanged();
  }

  isHomeworkDone(item: SchoolItem): boolean {
    return this.workspace?.homeworkDone(Number(item.id)) ?? false;
  }
  setHomeworkDone(item: SchoolItem, checked: boolean): void {
    this.workspace?.setHomeworkDone(Number(item.id), checked);
    this.workspaceChanged();
  }
  /** Beim Start: zuletzt benutztes Profil sofort aus dem Speicher, die Schule antwortet später. */
  private async boot(): Promise<void> {
    const id = this.localStorage()?.getItem(openProfileKey);
    const last = this.knownProfiles.find((profile) => profile.id === id);
    if (last) void this.openSaved(last);
    if (!this.gateway.connectSaved) {
      this.loginRejected = !!last;
      return;
    }
    this.starting = !last;
    const saved = await this.gateway.savedLogin?.().catch(() => null);
    this.starting = false;
    if (saved && saved.id !== last?.id && !this.busy && !this.connected) void this.openSaved(saved);
    this.changeDetector.markForCheck();
    await this.restoreLogin();
  }
  private async openSaved(profile: SavedLogin): Promise<void> {
    this.useProfile(profile);
    this.offline = true;
    this.eduOnly = false;
    this.onboardStep = null;
    this.applyStartTab();
    const opened = this.openWorkspace(profile.id);
    if (this.gateway.connectSaved) this.data.mode = "connecting";
    await opened;
    await this.load();
  }
  async restoreLogin(): Promise<void> {
    const connect = this.gateway.connectSaved?.bind(this.gateway);
    if (connect && !this.connected && !this.restoring && !this.busy) await this.reconnect(connect);
  }
  /** Desktop: meldet im Hintergrund an; das Gespeicherte bleibt dabei bedienbar. */
  private async reconnect(connect: () => Promise<boolean>): Promise<boolean> {
    const run = ++this.sessionRun;
    this.restoring = true;
    this.data.mode = "connecting";
    this.error = "";
    try {
      const connected = await connect();
      if (run !== this.sessionRun) return false;
      if (connected) {
        this.rememberLogin = true;
        await this.goOnline();
      } else this.loginRejected = true;
    } catch (error) {
      if (run !== this.sessionRun) return false;
      this.loginRejected = failureOf(error) === "auth";
      if (error === "vault_unavailable" || !this.inApp || this.loginRejected) this.error = this.signInError(error);
    } finally {
      if (run === this.sessionRun) {
        this.restoring = false;
        if (!this.connected) {
          this.data.mode = "offline";
          void this.load();
        }
        this.changeDetector.markForCheck();
      }
    }
    return this.connected;
  }
  /** Angemeldet: dasselbe Profil bleibt offen, ein anderes ersetzt es; danach wird im Hintergrund geladen. */
  private async goOnline(): Promise<void> {
    const wasOpen = this.offline;
    this.connected = true;
    this.offline = this.eduOnly = this.signInOpen = this.loginRejected = false;
    this.error = "";
    await this.openWorkspace();
    if (!this.connected) return;
    this.data.mode = "online";
    if (!wasOpen) this.applyStartTab();
    void this.load().then(() => this.prefetch());
    void this.restoreEdu();
  }
  /** Die Schule lehnt die Sitzung ab: Gespeichertes bleibt offen, zum Auffrischen neu anmelden. */
  private sessionLost(): void {
    if (!this.connected) return;
    this.connected = false;
    this.offline = this.loginRejected = true;
    this.data.mode = "offline";
    this.changeDetector.markForCheck();
  }
  openSignIn(): void {
    this.signInOpen = true;
    this.error = "";
  }
  closeSignIn(): void {
    this.signInOpen = false;
    this.error = "";
    this.useProfile(this.knownProfiles.find((profile) => profile.id === this.activeProfileId));
  }
  private signInError(error: unknown): string {
    if (error === "vault_unavailable") return this.t.vaultError;
    // Nur ein erkannter Netzfehler; alles andere (auch falscher Server) sind die Angaben.
    const offline = error === "network" || (error as { kind?: string } | null)?.kind === "network";
    return offline ? this.u.loginOffline : this.t.loginError;
  }
  async signIn() {
    if (this.busy) return;
    this.busy = true;
    this.error = "";
    ++this.sessionRun;
    this.restoring = false;
    try {
      await this.gateway.connect({ ...this.login }, this.rememberLogin);
      await this.goOnline();
      this.afterSignIn();
    } catch (error) {
      this.error = this.signInError(error);
    } finally {
      this.login.password = "";
      this.finish();
    }
  }
  /** Lädt die offene Seite: Gespeichertes sofort, Neues nach Frist oder mit `force`. */
  async load(force = false): Promise<void> {
    const { data, school, gateway } = this;
    this.loadSubjectColors();
    const options = { force };
    const week = (monday: number) => data.show(school.week(monday), options);
    switch (this.active) {
      case "home":
        await Promise.all([
          week(this.thisWeek),
          week(shiftDay(this.thisWeek, 7)),
          this.loadAbsences(options),
          this.loadMessages(options),
          gateway.news && data.show(school.news(this.todayNumber), options),
          this.loadEdu(force),
        ]);
        void this.remind();
        // Ferien: die nächste Stunde liegt hinter den zwei geladenen Wochen.
        for (const monday of this.weeksAhead.slice(1)) {
          const state = nowState(this.nowLessons, this.nowDate);
          if (this.active !== "home" || state.kind !== "free" || state.next) break;
          await data.show(school.week(monday), { background: true });
        }
        break;
      case "timetable":
      case "exams":
      case "homeworks":
        await week(this.stamp(this.start));
        void this.remind();
        break;
      case "absences":
        await this.loadAbsences(options);
        break;
      case "messages":
        await this.loadMessages(options);
        if (force) data.live("messages-sent").retry();
        break;
      case "grades":
      case "planner":
        await this.loadPlanner(options);
        break;
      case "eduvidual":
        await this.loadEdu(force);
        break;
      case "officehours":
        await data.show(this.extras.officeClasses(), options);
        if (force) data.live<unknown>(this.officeKey).retry();
        break;
      case "services":
        await Promise.all(
          [this.extras.services, this.extras.exemptions].map((area) => data.show(area(shiftDay(this.thisWeek, -7), shiftDay(this.thisWeek, 34)), options)),
        );
        break;
    }
  }
  private async loadMessages(options: { force?: boolean }): Promise<void> {
    const { data, extras } = this;
    await Promise.all([
      data.show(this.school.messages(), options),
      ...(this.gateway.untisRead ? [data.show(extras.permissions(), options), data.show(extras.unread(), options)] : []),
      ...(this.eduCan("core_message_get_conversations") ? [this.edu.show(this.eduMore.conversations(), options), this.edu.show(this.eduMore.unread(), options)] : []),
    ]);
  }
  /** Was als Nächstes gebraucht wird, ohne sichtbare Anfragen zu bremsen. */
  private prefetch(): void {
    const { data, school, gateway } = this;
    const weeks = new Set([...weeksAround(this.stamp(this.start)), ...weeksAround(this.thisWeek)]);
    void data.prefetch([
      ...[...weeks].map((monday) => school.week(monday)),
      school.messages(),
      ...(gateway.plannerData ? [school.planner(this.todayNumber)] : []),
      ...(gateway.news ? [school.news(this.todayNumber)] : []),
      ...(gateway.masterData ? [school.master()] : []),
      ...(gateway.untisRead
        ? [
            this.extras.permissions(),
            this.extras.officeClasses(),
            this.extras.services(shiftDay(this.thisWeek, -7), shiftDay(this.thisWeek, 34)),
            this.extras.exemptions(shiftDay(this.thisWeek, -7), shiftDay(this.thisWeek, 34)),
          ]
        : []),
    ]);
    if (this.connected) void this.loadAbsences({ background: true });
  }
  /** Fenster wieder vorn oder Netz wieder da: nach Frist auffrischen. */
  wake(): void {
    if (!this.inApp || this.document.visibilityState === "hidden") return;
    this.nowDate = new Date();
    if (this.connected) void this.load().then(() => this.prefetch());
    else if (this.offline && !this.loginRejected) void this.restoreLogin();
    if (this.eduOffline) void this.restoreEdu();
  }
  async changeWeek(offset: number) {
    this.start = this.addDays(this.start, offset * 7);
    const shown = this.load();
    void this.data.prefetch([this.school.week(this.stamp(this.addDays(this.start, offset * 7)))]);
    await shown;
  }
  async goToday() {
    this.start = this.monday(new Date());
    await this.load();
  }
  async navigate(view: View) {
    this.active = view;
    this.mobileNav = false;
    this.error = "";
    if (view === "settings") {
      this.storageConfirm = this.storageCleared = false;
      void this.loadStorage();
      this.autoStart ??= await this.gateway.getAutoStart?.().catch(() => undefined);
      this.changeDetector.markForCheck();
      return;
    }
    if (view === "eduvidual" && this.eduOffline) void this.restoreEdu();
    await this.load();
  }
  async toggleAutoStart() {
    if (this.busy || this.autoStart === undefined || !this.gateway.setAutoStart)
      return;
    this.busy = true;
    this.error = "";
    try {
      await this.gateway.setAutoStart(!this.autoStart);
      this.autoStart = !this.autoStart;
    } catch {
      this.error = this.t.loadError;
    } finally {
      this.finish();
    }
  }
  async refresh() {
    this.error = "";
    if (this.offline && !this.loginRejected) await this.restoreLogin();
    else await this.load(true);
  }
  async submitAbsence() {
    if (this.reportBusy) return;
    const date = (v: string) =>
      /^\d{4}-\d{2}-\d{2}$/.test(v) ? Number(v.replaceAll("-", "")) : 0;
    const time = (v: string) =>
      /^\d{2}:\d{2}$/.test(v) ? Number(v.replace(":", "")) : -1;
    const report: AbsenceReport = {
      startDate: date(this.reportStart),
      endDate: date(this.reportEnd),
      startTime: this.reportWholeDay ? 0 : time(this.reportStartTime),
      endTime: this.reportWholeDay ? 2359 : time(this.reportEndTime),
      reason: this.reportReason,
      note: this.reportNote,
    };
    if (!validAbsenceReport(report)) {
      this.reportStatus = "reportInvalid";
      return;
    }
    this.reportBusy = true;
    this.reportStatus = undefined;
    try {
      await this.gateway.reportAbsence(report);
      this.reportStatus = "reportSuccess";
      void this.loadAbsences({ afterWrite: true });
    } catch (error) {
      this.reportStatus =
        error === "permission" ||
        (error instanceof Error && error.message === "permission")
          ? "reportPermission"
          : "reportFailure";
    } finally {
      this.reportNote = "";
      this.reportBusy = false;
      this.changeDetector.markForCheck();
    }
  }
  async connectEdu() {
    if (this.busy) return;
    this.busy = true;
    this.error = "";
    try {
      const courses = await this.gateway.connectEduvidual(
        this.eduUser,
        this.eduPassword,
        this.eduRemember,
      );
      await this.acceptEduCourses(this.eduUser.trim(), courses);
    } catch (error) {
      this.error = this.eduError(error);
    } finally {
      this.eduPassword = "";
      this.finish();
    }
  }

  private get coursesLive(): Live<EduCourses> {
    return this.edu.live("courses");
  }
  get eduLoaded(): boolean {
    return !!this.coursesLive.value;
  }
  get eduAccount(): string {
    return this.coursesLive.value?.account ?? "";
  }
  get eduItems(): SchoolItem[] {
    return this.coursesLive.value?.courses ?? noItems;
  }
  get eduLastSync(): number | undefined {
    return this.coursesLive.at;
  }
  get eduOffline(): boolean {
    return this.edu.mode !== "online";
  }
  get calendarLive(): Live<EduEvent[]> {
    return this.edu.live("calendar");
  }
  get eduCalendar(): EduEvent[] {
    return this.calendarLive.value ?? noRows;
  }
  /** Funktionen, die Eduvidual für dieses Konto freigibt. */
  get eduFunctions(): string[] | undefined {
    return this.edu.live<EduSite>("site").value?.functions;
  }
  private eduCan(name: string): boolean {
    return !!this.gateway.eduRead && !!this.eduFunctions?.includes(name);
  }
  get deadlinesLive(): Live<EduEvent[]> {
    return this.edu.live("deadlines");
  }
  /** Offene Fristen ab jetzt; gespeicherte können inzwischen vorbei sein. */
  get eduDeadlines(): EduEvent[] {
    const rows = this.deadlinesLive.value ?? noRows;
    const now = this.nowDate.getTime();
    return this.memo("deadlines", [rows, Math.floor(now / 60_000)], () => rows.filter((row) => row.at > now));
  }
  courseFilter: "now" | "past" | "future" = "now";
  get canFilterCourses(): boolean {
    return this.eduCan("core_course_get_enrolled_courses_by_timeline_classification");
  }
  get filteredCoursesLive(): Live<SchoolItem[]> {
    return this.edu.live(`courses:${this.courseFilter}`);
  }
  get shownCourses(): SchoolItem[] {
    return this.courseFilter === "now" ? this.eduItems : (this.filteredCoursesLive.value ?? noItems);
  }
  filterCourses(filter: "now" | "past" | "future"): void {
    this.courseFilter = filter;
    if (filter !== "now") void this.edu.show(this.eduMore.courses(filter));
  }
  courseGrade(course: SchoolItem): string {
    return this.edu.live<{ courseId: number; grade: string }[]>("grade-overview").value?.find((row) => row.courseId === Number(course.id))?.grade ?? "";
  }
  get notificationsLive(): Live<EduNotifications> {
    return this.edu.live("notifications");
  }
  get eduNotifications(): EduNotification[] {
    return this.notificationsLive.value?.rows ?? noRows;
  }
  get eduUnread(): number {
    return this.notificationsLive.value?.unread ?? 0;
  }
  eduSessionExpired = false;

  /** Gespeicherter Eduvidual-Stand des Profils, beim ersten Mal aus 5.0.1 übernommen. */
  private async openEduProfile(profile: string): Promise<void> {
    const scope = `edu:${profile}`;
    if (this.edu.scope === scope) return;
    const storage = this.localStorage();
    this.closeCourse();
    this.eduSessionExpired = this.eduReadUnconfirmed = false;
    this.eduProfile = profile;
    this.eduDrafts = new EduDraftStore(profile, storage);
    this.drafts = new LocalDrafts(profile, storage);
    this.edu.open(scope);
    await migrateEdu(this.cache, scope, new EduvidualCache(profile, storage));
    await this.edu.peek("courses");
    if (this.edu.scope !== scope) return;
    this.eduUser ||= this.eduAccount;
    await Promise.all([
      this.edu.peek("calendar"),
      this.edu.peek("notifications"),
      ...["site", "deadlines", "grade-overview", "conversations", "conversations-unread"].map((key) => this.edu.peek(key)),
      // Für die Suche; liest nur den Speicher.
      ...this.eduItems.flatMap((course) => [this.edu.peek(`course:${course.id}`), this.edu.peek(`group:assignments:${course.id}`)]),
    ]);
  }

  private async acceptEduCourses(account: string, courses: SchoolItem[]): Promise<void> {
    if (this.eduLoaded && this.eduAccount !== account) {
      this.closeCourse();
      await this.edu.clear();
    }
    this.edu.put("courses", this.eduData.courses(account, courses));
    this.eduUser = account;
    this.edu.mode = "online";
    this.eduSessionExpired = false;
    void this.loadEdu().then(async () => {
      await this.edu.prefetch(this.eduItems.map((course) => this.eduData.course(Number(course.id))));
      await this.prefetchFiles();
    });
    if (this.canSyncDocuments) void this.loadDocumentSettings();
  }

  /** Fristen, Mitteilungen und der offene Kurs; ohne Verbindung nur der gespeicherte Stand. */
  async loadEdu(force = false): Promise<void> {
    if (!this.eduLoaded) return;
    const more = this.eduMore;
    if (this.gateway.eduSite) await this.edu.show(more.site(), { force });
    await Promise.all([
      this.eduCan("core_calendar_get_action_events_by_timesort") && this.edu.show(more.deadlines(Date.now()), { force }),
      this.eduCan("gradereport_overview_get_course_grades") && this.edu.show(more.grades(), { force, background: true }),
      this.eduCan("core_message_get_conversations") && this.edu.show(more.conversations(), { background: true }),
      this.eduCan("core_message_get_unread_conversations_count") && this.edu.show(more.unread(), { background: true }),
      this.courseFilter !== "now" && this.edu.show(more.courses(this.courseFilter), { force }),
      this.edu.show(this.eduData.calendar(), { force }),
      this.edu.show(this.eduData.notifications(), { force }),
      this.selectedCourse && this.loadCourse(force),
    ]);
  }

  /** A rejected token ends the online session: keep the saved overview and ask for a new sign-in. */
  private eduSessionLost(): void {
    if (this.eduOffline) return;
    this.edu.mode = "offline";
    this.eduSessionExpired = true;
    this.eduPassword = "";
    void this.gateway.eduSessionEnded?.();
    this.changeDetector.markForCheck();
  }
  private noteEduFailure(error: unknown): void {
    if (failureOf(error) === "auth") this.eduSessionLost();
  }

  private eduError(error: unknown): string {
    switch (eduErrorCode(error)) {
      case "vault_unavailable":
        return this.t.vaultError;
      case "edu_auth":
        return this.t.eduAuthError;
      case "edu_network":
        return this.t.eduNetworkError;
      case "edu_unavailable":
        return this.t.eduMaintenanceError;
      case "edu_denied":
        return this.t.eduDeniedError;
      default:
        return this.t.loadError;
    }
  }
  /** Desktop: verbindet mit der gespeicherten Anmeldung im Hintergrund, ohne die Bedienung zu sperren. */
  private async restoreEdu(): Promise<void> {
    const restore = this.gateway.restoreEduvidual?.bind(this.gateway);
    const scope = this.edu.scope;
    if (!restore || !scope || this.eduRestoring || this.eduSessionExpired) return;
    this.eduRestoring = true;
    try {
      const restored = await restore();
      if (scope !== this.edu.scope || !restored) return;
      this.eduRemember = true;
      await this.acceptEduCourses(restored.username, restored.courses);
    } catch (error) {
      if (scope !== this.edu.scope) return;
      if (failureOf(error) === "auth") this.eduSessionExpired = true;
      if (this.active === "eduvidual" && !this.eduLoaded) this.error = this.eduError(error);
    } finally {
      this.eduRestoring = false;
      this.changeDetector.markForCheck();
    }
  }
  async disconnectEdu() {
    if (
      this.busy ||
      this.eduForumBusy ||
      this.eduNotificationBusy ||
      this.documentsBusy ||
      !this.gateway.disconnectEduvidual ||
      !this.document.defaultView?.confirm(this.t.eduDisconnectConfirm)
    )
      return;
    this.busy = true;
    this.error = "";
    try {
      try {
        new EduvidualCache(this.eduProfile, this.localStorage()).clear();
        await this.edu.clear();
        await this.clearFiles(this.eduProfile);
      } finally {
        await this.gateway.disconnectEduvidual();
      }
    } catch (error) {
      this.error = this.eduError(error);
    } finally {
      this.edu.mode = "offline";
      this.eduUser = "";
      this.eduPassword = "";
      this.eduRemember = false;
      this.eduSessionExpired = false;
      this.closeCourse();
      this.finish();
    }
  }

  async downloadPostFile(postId: number, file: EduPostFile): Promise<void> {
    const get = this.gateway.eduPostFile;
    if (!get || !this.eduWritable || this.eduPostFileBusy) return;
    const shown = this.detailKey;
    this.eduPostFileBusy = true;
    this.eduPostFileError = false;
    try {
      const bytes = await get.call(this.gateway, this.eduDetailId, postId, file.index);
      if (shown !== this.detailKey) return;
      this.showMaterial({ moduleId: 0, index: file.index, name: file.name, size: file.size, mime: "" }, bytes);
    } catch {
      if (shown === this.detailKey) this.eduPostFileError = true;
    } finally {
      this.eduPostFileBusy = false;
      this.changeDetector.markForCheck();
    }
  }

  eduNotificationDate(date: number): string {
    return new Intl.DateTimeFormat(this.language, {
      dateStyle: "medium",
      timeStyle: "short",
    }).format(date);
  }

  async markEduNotification(id: number): Promise<void> {
    if (
      this.eduOffline ||
      this.eduNotificationBusy ||
      !this.eduNotifications.some((item) => item.id === id && !item.read)
    )
      return;
    const scope = this.edu.scope;
    this.eduNotificationBusy = id;
    this.eduReadUnconfirmed = false;
    try {
      await this.gateway.eduMarkRead(id);
      if (scope !== this.edu.scope) return;
      this.edu.update<EduNotifications>("notifications", ({ rows, unread }) => ({
        rows: rows.map((item) => (item.id === id ? { ...item, read: true } : item)),
        unread: Math.max(0, unread - 1),
      }));
    } catch (error) {
      if (scope !== this.edu.scope) return;
      this.noteEduFailure(error);
      this.eduReadUnconfirmed = true;
    } finally {
      this.eduNotificationBusy = 0;
      void this.edu.show(this.eduData.notifications(), { afterWrite: true });
      this.changeDetector.markForCheck();
    }
  }

  readonly eduGroupKinds: EduGroupKind[] = ["assignments", "forums", "quizzes", "grades"];
  groupTitle(kind: EduGroupKind): string {
    const { t } = this;
    return { assignments: t.eduAssignments, forums: t.eduForums, quizzes: t.eduQuizzes, grades: t.eduGrades }[kind];
  }
  group(kind: EduGroupKind): Live<EduGroupRow[]> {
    return this.edu.live(`group:${kind}:${this.eduCourseId}`);
  }
  get courseLive(): Live<EduCourse> {
    return this.edu.live(`course:${this.eduCourseId}`);
  }
  get courseSections(): CourseSection[] {
    return this.courseLive.value?.sections ?? noRows;
  }
  get courseFiles(): EduMaterial[] {
    return this.courseLive.value?.files ?? noRows;
  }
  async openCourse(course: SchoolItem): Promise<void> {
    if (this.eduForumBusy) return;
    if (this.selectedCourse?.id !== course.id) this.closeCourse();
    this.selectedCourse = course;
    await this.loadCourse();
  }
  private async loadCourse(force = false): Promise<void> {
    const id = this.eduCourseId;
    void this.loadSavedFiles();
    await Promise.all([
      this.edu.show(this.eduData.course(id), { force }),
      ...this.eduGroupKinds.map((kind) => this.edu.show(this.eduData.group(kind, id), { force })),
      this.eduDetailOpened && this.edu.show(this.eduData.detail(this.eduDetailKind, this.eduDetailId), { force }),
    ]);
  }
  private fileStore(): EduFileStore | undefined {
    if (this.fileKv === undefined)
      this.fileKv = indexedDbKv(this.document.defaultView?.indexedDB) ?? null;
    return this.fileKv && this.eduProfile && this.eduAccount
      ? new EduFileStore(this.fileKv, this.eduProfile, this.eduAccount, this.storageLimit)
      : undefined;
  }
  private async loadSavedFiles(): Promise<void> {
    const id = this.eduCourseId;
    const saved = await this.fileStore()?.saved(id).catch(() => undefined);
    if (id !== this.eduCourseId) return;
    this.savedFiles = saved ?? new Set();
    this.changeDetector.markForCheck();
  }
  isFileSaved(file: EduMaterial) {
    return this.savedFiles.has(`${file.moduleId}:${file.index}`);
  }
  fileSize(bytes: number) {
    return bytes >= 1048576
      ? `${(bytes / 1048576).toFixed(1)} MB`
      : `${Math.max(1, Math.round(bytes / 1024))} kB`;
  }
  /** Opens the file, from the offline copy when there is one. */
  async openMaterial(file: EduMaterial) {
    await this.materialAction(file, "open");
  }
  async saveMaterial(file: EduMaterial) {
    await this.materialAction(file, "save");
  }
  async removeMaterial(file: EduMaterial) {
    const course = this.selectedCourse;
    if (!course) return;
    await this.fileStore()?.remove(Number(course.id), file).catch(() => undefined);
    this.savedFiles.delete(`${file.moduleId}:${file.index}`);
    this.changeDetector.markForCheck();
  }
  private async materialAction(file: EduMaterial, action: "open" | "save") {
    const course = this.selectedCourse;
    if (!course || this.fileBusy) return;
    const courseId = Number(course.id);
    this.fileBusy = `${file.moduleId}:${file.index}`;
    this.fileError = false;
    try {
      const store = this.fileStore();
      let bytes = (await store?.get(courseId, file).catch(() => undefined))?.bytes;
      // An der Schule geändert: die alte Kopie dient nur noch ohne Verbindung.
      if (bytes && file.size > 0 && bytes.length !== file.size && !this.eduOffline) bytes = undefined;
      if (!bytes) {
        if (this.eduOffline || !this.gateway.eduFile) throw new Error("offline");
        bytes = await this.gateway.eduFile(courseId, file.moduleId, file.index);
        if (courseId !== this.eduCourseId) return;
        if (action === "save") {
          await store?.put(courseId, file, bytes);
          void requestPersistence(this.document.defaultView?.navigator?.storage);
          // The limit may have removed older files.
          this.savedFiles = (await store?.saved(courseId)) ?? new Set();
        }
      }
      if (action === "open") this.showMaterial(file, bytes);
    } catch (error) {
      this.noteEduFailure(error);
      this.fileError = true;
    } finally {
      this.fileBusy = "";
      this.changeDetector.markForCheck();
    }
  }
  private showMaterial(file: EduMaterial, bytes: Uint8Array) {
    saveFile(this.document, file.name, file.mime, bytes);
  }
  closeCourse() {
    this.selectedCourse = null;
    this.savedFiles = new Set();
    this.fileError = false;
    this.eduForumId = 0;
    this.eduForumPost = undefined;
    this.eduForumStatus = undefined;
    this.eduDetailOpened = false;
    this.courseItem = undefined;
  }
  /** Offene Aktivität mit eigener Ansicht: Seite, Buch, Umfrage, Test … */
  courseItem?: CourseItem;
  readonly reloadCourse = () => void this.edu.show(this.eduData.course(this.eduCourseId), { afterWrite: true });
  openItem(item: CourseItem): void {
    const opens = opensHere(item, this.eduFunctions);
    if (opens === "assign") void this.openEduDetail("submission", item.instance);
    else if (opens === "forum") void this.openEduDetail("discussions", item.instance);
    else if (opens === "web" || opens === "link") {
      if (item.link) openLink(this.gateway, this.document, item.link);
      return;
    } else this.courseItem = item;
    this.document.defaultView?.scrollTo({ top: 0 });
  }
  /** Zurück zum Kurs; nach einem Test zählt der neue Stand. */
  closeItem(): void {
    if (this.eduForumBusy) return;
    const quiz = this.courseItem?.opens === "quiz";
    this.courseItem = undefined;
    this.eduDetailOpened = false;
    this.eduForumPost = undefined;
    if (!quiz || this.eduOffline) return;
    this.reloadCourse();
    void this.edu.show(this.eduData.group("quizzes", this.eduCourseId), { afterWrite: true });
  }
  /** Weitere Themen eines Forums, solange die letzte Seite voll war. */
  olderBusy = false;
  olderFailed = false;
  get canLoadOlder(): boolean {
    return this.eduDetailKind === "discussions" && !this.eduOffline && !!this.gateway.eduRead && this.forumEnd !== this.detailKey && this.eduDetailRows.length >= FORUM_PAGE;
  }
  async loadOlder(): Promise<void> {
    if (this.olderBusy) return;
    const key = this.detailKey, id = this.eduDetailId, scope = this.edu.scope;
    this.olderBusy = true;
    this.olderFailed = false;
    try {
      const older = await this.eduData.olderDiscussions(id, Math.floor(this.eduDetailRows.length / FORUM_PAGE));
      if (scope !== this.edu.scope) return;
      const before = this.edu.live<EduDetailRow[]>(key).value ?? noRows, rows = forumPage(before, older);
      this.edu.update<EduDetailRow[]>(key, () => rows);
      // Weniger als eine Seite oder nichts Neues: das war das Ende.
      if (older.length < FORUM_PAGE || rows.length === before.length) this.forumEnd = key;
    } catch (error) {
      this.noteEduFailure(error);
      this.olderFailed = true;
    } finally {
      this.olderBusy = false;
      this.changeDetector.markForCheck();
    }
  }
  forumEnd = "";
  async acceptSso(result: { username: string; courses: SchoolItem[] }): Promise<void> {
    this.error = "";
    await this.acceptEduCourses(result.username, result.courses);
    if (this.obStep === "edu") this.nextOnboarding();
    this.changeDetector.markForCheck();
  }

  private eduText(value: unknown): string {
    return this.descriptionText(
      typeof value === "string" || typeof value === "number"
        ? String(value)
        : "",
    );
  }
  private get detailKey(): string {
    return this.eduDetailOpened ? `detail:${this.eduDetailKind}:${this.eduDetailId}` : "";
  }
  get detailLive(): Live<EduDetailRow[]> {
    return this.edu.live(this.detailKey);
  }
  get eduDetailRows(): EduDetailRow[] {
    return this.detailLive.value ?? noRows;
  }
  /** Schreiben nur mit Verbindung und frischem Stand; der Server prüft die Rechte zusätzlich. */
  get eduWritable(): boolean {
    return !this.eduOffline && !!this.detailLive.value && !this.detailLive.failure;
  }
  async openEduDetail(kind: EduDetail, id: number, keepStatus = false, afterWrite = false): Promise<void> {
    if (this.eduForumBusy) return;
    if (kind === "discussions") this.eduForumId = id;
    else if (kind !== "posts") this.eduForumId = 0;
    this.eduForumPost = undefined;
    if (!keepStatus) this.eduForumStatus = undefined;
    this.eduPostFileError = false;
    this.eduDetailOpened = true;
    this.forumEnd = "";
    this.eduDetailKind = kind;
    this.eduDetailId = id;
    await this.edu.show(this.eduData.detail(kind, id), { afterWrite });
  }

  startEduPost(id: number, replyTo?: string): void {
    if (!this.eduWritable || this.eduForumBusy || !id) return;
    this.eduForumStatus = undefined;
    this.eduForumPost =
      replyTo === undefined
        ? {
            kind: "topic",
            scopeId: this.eduCourseId,
            id,
            subject: "",
            text: "",
          }
        : {
            kind: "reply",
            scopeId: this.eduDetailId,
            id,
            subject: replyTo.startsWith("Re: ")
              ? replyTo
              : `Re: ${replyTo || this.t.eduPosts}`,
            text: "",
          };
  }

  async sendEduPost(): Promise<void> {
    const post = this.eduForumPost;
    if (
      !this.eduWritable || !post || this.eduForumBusy || !post.subject.trim() || !post.text.trim()
    ) return;
    this.eduForumBusy = true;
    this.eduForumStatus = undefined;
    const shown = this.detailKey;
    try {
      await this.gateway.eduPostForum({ ...post });
      if (shown !== this.detailKey) return;
      this.eduForumPost = undefined;
      this.eduForumStatus = "eduPostSent";
    } catch (error) {
      if (shown !== this.detailKey) return;
      this.eduForumStatus =
        error === "permission" ||
        (error instanceof Error && error.message === "permission")
          ? "eduWritePermission"
          : "eduPostUnconfirmed";
    } finally {
      this.eduForumBusy = false;
      if (this.eduForumStatus === "eduPostSent")
        await this.openEduDetail(this.eduDetailKind, this.eduDetailId, true, true);
      this.changeDetector.markForCheck();
    }
  }
  eduDetailKind: EduDetail = "submission";
  eduDetailId = 0;
  get eduCourseId(): number {
    return Number(this.selectedCourse?.id) || 0;
  }

  /** Reiner Text; mit `lines` bleiben die Absätze einer Nachricht erhalten. */
  private descriptionText(html: string, lines = false): string {
    if (!html) return "";
    const template = document.createElement("template");
    template.innerHTML = html;
    for (const element of template.content.querySelectorAll(
      "script,style,template",
    ))
      element.remove();
    for (const element of template.content.querySelectorAll("br,p,li,div"))
      element.after(lines ? "\n" : " ");
    const text = template.content.textContent ?? "";
    return lines
      ? text.replace(/[^\S\n]+/g, " ").replace(/ ?\n ?/g, "\n").replace(/\n{3,}/g, "\n\n").trim()
      : text.replace(/\s+/g, " ").trim();
  }

  async syncDocuments(timer = false) {
    if (!this.gateway.syncDocuments || this.documentsBusy) return;
    this.documentsBusy = true;
    if (!timer) {
      this.error = "";
      this.documentsReport = null;
    }
    try {
      const report = await this.gateway.syncDocuments(timer);
      if (report || !timer) this.documentsReport = report;
    } catch {
      if (!timer) this.error = this.t.documentsFailed;
    } finally {
      this.documentsBusy = false;
      void this.loadDocumentSettings();
    }
  }
  documentSettings: DocumentSettings | null = null;
  async loadDocumentSettings() {
    try {
      this.documentSettings = (await this.gateway.documentsSettings?.()) ?? null;
    } catch {
      this.documentSettings = null;
    }
    this.changeDetector.markForCheck();
  }
  async changeDocumentFolder(mode: "choose" | "default" | "none") {
    if (!this.gateway.setDocumentsFolder || this.documentsBusy) return;
    this.documentsBusy = true;
    try {
      this.documentSettings = await this.gateway.setDocumentsFolder(mode);
    } catch {
      this.error = this.t.documentsFailed;
    } finally {
      this.documentsBusy = false;
      this.changeDetector.markForCheck();
    }
  }
  async changeDocumentLimit(value: string) {
    const mb = Number(value);
    if (!this.gateway.setDocumentsLimit || !this.documentSettings?.limits.includes(mb)) return;
    try {
      this.documentSettings = await this.gateway.setDocumentsLimit(mb);
    } catch {
      this.error = this.t.documentsFailed;
    }
    this.changeDetector.markForCheck();
  }
  documentsWhen(seconds: number): string {
    return new Date(seconds * 1000).toLocaleString(this.language);
  }
  /** `keepSaved`: Anmeldung am Desktop behalten; `keepData`: nur Profil wechseln, Gespeichertes bleibt. */
  async signOut(keepSaved = false, keepData = false) {
    if (
      this.busy ||
      this.documentsBusy ||
      this.reportBusy ||
      this.eduForumBusy ||
      this.eduNotificationBusy
    )
      return;
    this.busy = true;
    this.error = "";
    try {
      await this.gateway.disconnect(keepSaved);
    } catch (error) {
      this.error =
        error === "vault_unavailable" ? this.t.vaultError : this.t.loadError;
    } finally {
      const id = this.activeProfileId;
      ++this.sessionRun;
      this.connected = this.offline = this.restoring = this.signInOpen = this.loginRejected = false;
      this.localStorage()?.removeItem(openProfileKey);
      if (id && !keepData) {
        await this.clearSaved(id);
        await this.clearFiles(id);
      }
      this.data.open("");
      this.edu.open("");
      this.memos.clear();
      this.dataRevision++;
      this.workspace = null;
      this.lessonNoteEditor = undefined;
      this.rememberLogin = false;
      this.eduRemember = false;
      this.eduSessionExpired = false;
      this.eduDrafts = this.drafts = undefined;
      this.closeCourse();
      this.documentsReport = null;
      this.eduUser = "";
      this.onboardStep = "welcome";
      this.savedEdu = this.findSavedEdu();
      this.lessonDetail = undefined;
      this.reportFormOpen = false;
      this.excuseFormOpen = false;
      this.workspaceRevision++;
      this.searchOpen = false;
      this.reportStart = "";
      this.reportEnd = "";
      this.reportStartTime = "08:00";
      this.reportEndTime = "17:00";
      this.reportWholeDay = true;
      this.reportReason = "Krankheit";
      this.reportNote = "";
      this.reportStatus = undefined;
      this.active = "home";
      this.finish();
    }
  }

  private finish() {
    this.busy = false;
    this.changeDetector.markForCheck();
  }
}
