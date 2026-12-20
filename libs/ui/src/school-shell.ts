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
import { EduDraftStore } from "./edu-drafts";
import {
  calendarEvents,
  postFiles,
  quizAttempts,
  quizzes,
  submissionFeedback,
  type EduAttempt,
  type EduEvent,
  type EduFeedback,
  type EduPostFile,
} from "./edu-extras";
import { buildIcs } from "./ics";
import { eduErrorCode, eduSessionLost, browserStorageInfo, effectiveLimit, requestPersistence } from "./edu-session";
import { EduvidualCache, cacheEduText, type EduNotification } from "./eduvidual-cache";
import { EduSubmissionEditor } from "./edu-submission-editor";
import { PersonalPanel } from "./personal-panel";
import { shellWords } from "./shell-words";
import {
  greetingKey,
  initials,
  isoWeek,
  layoutWeek,
  lessonProgress,
  minutesLeft,
  subjectColors,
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
import { LOOKAHEAD_DAYS, REMIND_INTERVAL_MS, dueReminders, mergeSummaries, unseen, type Reminder } from "./reminders";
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
  inject,
} from "@angular/core";
import { FormsModule } from "@angular/forms";
import {
  SCHOOL_GATEWAY,
  AbsenceReport,
  EduMaterial,
  SchoolGateway,
  SchoolItem,
  CourseSection,
  EduDetail,
  EduForumPost,
  DocumentSyncReport,
  SchoolSummary,
  Lesson,
  LessonInfo,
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
  | "settings";
type Lang = "de" | "en";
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
    accentColor: "Akzentfarbe",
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
    blue: "Blau",
    teal: "Türkis",
    green: "Grün",
    orange: "Orange",
    pink: "Pink",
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
    accentColor: "Accent color",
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
    blue: "Blue",
    teal: "Teal",
    green: "Green",
    orange: "Orange",
    pink: "Pink",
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
  imports: [CommonModule, FormsModule, EduSubmissionEditor, PersonalPanel, ExamPlanner, GradesView, SearchRoomsView],
  host: {
    "(document:keydown)": "onKey($event)",
    "(window:schulpult-command)": "onCommand($any($event).detail)",
    "(window:schulpult-remind)": "remindTick()",
  },
  templateUrl: "./school-shell.html",
  styleUrl: "./school-shell.css",
})
export class SchoolShell {
  readonly gateway: SchoolGateway = inject(SCHOOL_GATEWAY);
  private readonly changeDetector = inject(ChangeDetectorRef);
  private readonly document = inject(DOCUMENT);
  private readonly syncClient = inject(SETTINGS_SYNC);
  private readonly destroy = inject(DestroyRef);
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
    eduvidual: "▤",
    settings: "⚙",
  };
  active: View = "home";
  rememberLogin = false;
  connected = false;
  busy = false;
  error = "";
  mobileNav = false;
  login: UntisLogin = { server: "", school: "", username: "", password: "" };
  eduUser = "";
  eduPassword = "";
  eduLoaded = false;
  eduRemember = false;
  eduRestoreAttempted = false;
  eduLastSync: Date | null = null;
  private eduCache?: EduvidualCache;
  private eduProfile = "";
  private fileKv?: FileKv | null;
  courseFiles: EduMaterial[] = [];
  savedFiles = new Set<string>();
  fileBusy = "";
  fileError = false;
  eduDrafts?: EduDraftStore;
  /** Saved Eduvidual data is open without a WebUntis session. */
  eduOnly = false;
  savedEdu = this.findSavedEdu();
  eduAccount = "";
  eduOffline = false;
  courseSaved?: number;
  eduDetailSaved?: number;
  eduNotificationsSaved?: number;
  documentsBusy = false;
  documentsReport: DocumentSyncReport | null = null;
  summary: SchoolSummary = { lessons: [], exams: [], homeworks: [] };
  absences: SchoolItem[] = [];
  absenceFilter: "all" | "open" | "excused" = "open";
  absenceCalendar?: AbsenceCalendar;
  absenceTotals: { open: number; excused: number; unknown: number; minutes: number } | null =
    null;
  private async loadAbsences() {
    const previous = this.absenceCalendar;
    if (
      !previous ||
      previous.yearFallback ||
      previous.gridFallback ||
      previous.holidaysUnavailable
    ) {
      const next = absenceCalendar(await this.gateway.absenceContext());
      if (previous) {
        if (next.yearFallback && !previous.yearFallback) {
          next.year = previous.year;
          next.yearFallback = false;
        }
        if (next.gridFallback && !previous.gridFallback) {
          next.slots = previous.slots;
          next.gridFallback = false;
        }
        if (next.holidaysUnavailable && !previous.holidaysUnavailable) {
          next.holidays = previous.holidays;
          next.holidaysUnavailable = false;
        }
      }
      this.absenceCalendar = next;
    }
    const calendar = this.absenceCalendar!;
    this.absenceTotals = null;
    this.absences = await this.gateway.absences(
      absenceStamp(calendar.year.start),
      absenceStamp(calendar.year.end),
    );
    const totals = { open: 0, excused: 0, unknown: 0, minutes: 0 };
    for (const item of this.absences) {
      const date = Number(item.date);
      if (
        date >= absenceStamp(calendar.year.start) &&
        date <= absenceStamp(calendar.year.end)
      ) {
        const state = this.absenceState(item);
        totals[state] += absenceUnits(item, calendar);
        if (state !== "excused") totals.minutes += absenceMinutes(item);
      }
    }
    this.absenceTotals = totals;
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
  messages: SchoolItem[] = [];
  eduItems: SchoolItem[] = [];
  selectedCourse: SchoolItem | null = null;
  courseSections: CourseSection[] = [];
  eduGroups: {
    kind: EduDetail;
    title: string;
    rows: { id: number; title: string; detail: string; lines?: string[]; canStart?: boolean }[];
    error: boolean;
    loading: boolean;
    saved?: number;
  }[] = [];
  eduDetailRows: {
    id: number;
    title: string;
    detail: string;
    lines?: string[];
    files?: EduPostFile[];
    pinned: boolean;
    canReply: boolean;
  }[] = [];
  eduCalendar: EduEvent[] = [];
  eduCalendarBusy = false;
  eduCalendarError = false;
  eduCalendarSaved?: number;
  private eduCalendarRequest = 0;
  eduPostFileBusy = false;
  eduPostFileError = false;
  eduForumId = 0;
  eduForumPost?: EduForumPost;
  eduForumBusy = false;
  eduForumStatus?: "eduPostSent" | "eduWritePermission" | "eduPostUnconfirmed";
  eduNotifications: EduNotification[] = [];
  eduUnread = 0;
  eduNotificationsBusy = false;
  eduNotificationBusy = 0;
  eduNotificationsError?: "eduUnavailable" | "eduReadUnconfirmed";
  private eduNotificationsRequest = 0;
  eduDetailError = false;
  eduDetailBusy = false;
  eduDetailOpened = false;
  private eduDetailRequest = 0;

  courseBusy = false;
  courseError = false;
  private courseRequest = 0;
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
        eduEvents: this.eduCalendar,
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
    this.storage = { ...files, cache: EduvidualCache.size(this.localStorage()) };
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
    this.savedFiles = new Set();
    this.storageConfirm = false;
    this.storageCleared = true;
    await this.loadStorage();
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
    const summary = mergeSummaries(this.summary, await this.reminderLookahead(today, options.examDays));
    const fresh = unseen(dueReminders(summary, options, this.stamp(today)), new Set(shown));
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
  private lookahead?: { at: number; day: number; summary: SchoolSummary };
  /** Exams and homework of the next days, so reminders do not stop at the end of the shown week. Fetched at most every 15 minutes. */
  private async reminderLookahead(today: Date, examDays: number): Promise<SchoolSummary | undefined> {
    const day = this.stamp(today);
    const cached = this.lookahead;
    if (cached && cached.day === day && Date.now() - cached.at < 15 * 60_000) return cached.summary;
    const days = Math.max(LOOKAHEAD_DAYS, examDays);
    const end = new Date(today.getFullYear(), today.getMonth(), today.getDate() + days);
    try {
      const summary = await this.gateway.week(day, this.stamp(end));
      this.lookahead = { at: Date.now(), day, summary };
      return summary;
    } catch {
      return cached?.summary; // Offline: the shown week still counts.
    }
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
      if (this.lessonNoteEditor) { this.lessonNoteEditor = undefined; event.preventDefault(); return; }
      if (this.lessonDetail) { this.lessonDetail = undefined; event.preventDefault(); return; }
      if (this.messageDetail) { this.messageDetail = undefined; event.preventDefault(); return; }
      if (this.searchOpen) { this.closeSearch(); event.preventDefault(); return; }
      if (this.moreOpen) { this.moreOpen = false; event.preventDefault(); return; }
    }
    const command = shortcutFor({ ...event, typing }, this.visibleViews);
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
    if (this.gateway.connectSaved) void this.restoreLogin();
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
    return this.connected || this.eduOnly;
  }
  get visibleViews(): View[] {
    return this.eduOnly ? ["eduvidual"] : this.views;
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
    if (!saved || this.busy || this.connected) return;
    const storage = this.localStorage();
    this.eduProfile = saved.profile;
    this.eduCache = new EduvidualCache(saved.profile, storage);
    this.eduDrafts = new EduDraftStore(saved.profile, storage);
    this.eduOnly = true;
    this.error = "";
    await this.navigate("eduvidual");
  }
  leaveEduOnly() {
    if (this.busy || this.eduForumBusy || this.eduNotificationBusy || this.documentsBusy) return;
    this.eduOnly = false;
    this.eduLoaded = false;
    this.eduRestoreAttempted = false;
    this.eduItems = [];
    this.eduAccount = "";
    this.eduUser = "";
    this.eduLastSync = null;
    this.eduOffline = false;
    this.eduCache = undefined;
    this.eduDrafts = undefined;
    this.resetEduReads();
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
    return this.preferences.defaultTimetableView === "day"
      ? [this.days[Math.min(this.timetableDay, this.days.length - 1)]]
      : this.days;
  }
  isPastLesson(lesson: Lesson): boolean {
    const today = this.stamp(this.nowDate);
    return (
      lesson.date < today ||
      (lesson.date === today &&
        lesson.endTime <= this.nowDate.getHours() * 100 + this.nowDate.getMinutes())
    );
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
  teacherLabel(lesson: Lesson): string {
    return lesson.teachers[0]
      ? flagValue(this.preferences, "preferLongTeacherNames")
        ? lesson.teachers[0].longName || lesson.teachers[0].name
        : lesson.teachers[0].name
      : "";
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
  // --- Home cards that need more than the week: loaded quietly, never an error banner.
  homeLessons: Lesson[] = [];
  /** Plain-text news of today; empty when the school publishes none. */
  homeNews: { title: string; text: string }[] = [];
  private homeExtrasLoaded = false;
  async loadHomeExtras(force = false) {
    if (!this.connected || (this.homeExtrasLoaded && !force)) return;
    this.homeExtrasLoaded = true;
    const today = new Date();
    const stamp = (d: Date) => this.stamp(d);
    const next = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 7);
    await Promise.all([
      this.gateway
        .week(stamp(today), stamp(next))
        .then((week) => (this.homeLessons = week.lessons))
        .catch(() => undefined),
      this.loadAbsences().catch(() => undefined),
      this.gateway
        .news?.(stamp(today))
        .then((items) => (this.homeNews = items.map((item) => ({
          title: this.eduText(item.title),
          text: this.eduText(item.description),
        })).filter((item) => item.title || item.text)))
        .catch(() => undefined),
      this.gateway
        .messages()
        .then((items) => (this.messages = items))
        .catch(() => undefined),
    ]);
    this.changeDetector.markForCheck();
  }
  plannerData: PlannerData | null = null;
  plannerLessons: PromptLesson[] = [];
  plannerLoading = false;
  plannerImported = 0;
  /** Exams, class book and released grades; grades are written to the grade book like Flutter does on sync. */
  async loadPlanner(): Promise<void> {
    const load = this.gateway.plannerData?.bind(this.gateway);
    const book = this.workspace;
    if (!load || !book || !this.connected || this.plannerLoading) return;
    this.plannerLoading = true;
    this.plannerImported = 0;
    const today = new Date();
    const day = (offset: number) =>
      this.stamp(new Date(today.getFullYear(), today.getMonth(), today.getDate() + offset));
    try {
      const [data, recent] = await Promise.all([
        load(day(-365), day(90)),
        this.gateway.week(day(-14), day(0)).catch(() => undefined),
      ]);
      if (book !== this.workspace) return;
      this.plannerLessons = (recent?.lessons ?? []).map((lesson) => ({
        date: lesson.date,
        startTime: lesson.startTime,
        subject: lesson.subjects[0]?.name ?? "",
        cancelled: lessonKind(lesson) === "cancelled",
      }));
      const changes = importChanges(book.grades(), new Set(book.dismissedExams()), data.exams, data.grades, today);
      for (const entry of changes) book.saveGrade(entry);
      this.plannerImported = changes.length;
      this.plannerData = data;
      if (changes.length) this.workspaceChanged();
    } catch {
      this.plannerData = null;
    } finally {
      this.plannerLoading = false;
      this.changeDetector.markForCheck();
    }
  }
  get homeChanges(): Lesson[] {
    return upcomingChanges(this.homeLessons, new Date());
  }
  get homeHoliday(): HolidayInfo | null {
    return nextHoliday(this.absenceCalendar?.holidays ?? [], new Date());
  }
  get unreadMessages(): number {
    return unreadCount(this.messages);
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
  readonly sidebarViews: View[] = ["home", "timetable", "homeworks", "grades", "absences", "search", "planner", "messages", "eduvidual"];
  /** What the "More" sheet of the bottom bar lists. */
  readonly moreViews: View[] = ["search", "absences", "messages", "planner", "eduvidual", "settings"];
  readonly accentSwatches: { key: SyncSettings["accentColor"]; color: string; labelKey: "system" | "blue" | "teal" | "green" | "orange" | "pink" }[] = [
    { key: "blue", color: "#2563EB", labelKey: "blue" },
    { key: "teal", color: "#0D9488", labelKey: "teal" },
    { key: "green", color: "#16A34A", labelKey: "green" },
    { key: "orange", color: "#EA580C", labelKey: "orange" },
    { key: "pink", color: "#DB2777", labelKey: "pink" },
    { key: "system", color: "#64748B", labelKey: "system" },
  ];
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
  messageDetail?: SchoolItem;
  openMessage(item: SchoolItem): void {
    this.messageDetail = item;
  }
  messagePreview(item: SchoolItem): string {
    return this.eduText(item.description);
  }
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
  onboardStep: "welcome" | "school" | "login" | "edu" | "account" | "done" | null = "welcome";
  manualSchool = false;
  schoolQuery = "";
  schoolHits: SchoolHit[] = [];
  schoolSearching = false;
  schoolSearchFailed = false;
  private schoolTimer?: ReturnType<typeof setTimeout>;
  private schoolRun = 0;
  private readonly onboardedKey = "schulpult-native.onboarded.v1";

  /** Normalised step: before sign-in only welcome/school/login exist, afterwards edu/account/done. */
  get obStep(): "welcome" | "school" | "login" | "edu" | "account" | "done" | null {
    const step = this.onboardStep;
    if (this.inApp) return step === "edu" || step === "account" || step === "done" ? step : null;
    return step === "school" || step === "login" ? step : "welcome";
  }
  get obNumber(): number {
    return { welcome: 1, school: 2, login: 3, edu: 4, account: 5, done: 6 }[this.obStep ?? "welcome"];
  }
  get canSearchSchools(): boolean {
    return !!this.gateway.searchSchools;
  }
  startOnboarding(step: "welcome" | "school" | "login"): void {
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
    const pool = this.homeLessons.length ? this.homeLessons : this.summary.lessons;
    const day = pool.filter((l) => l.date === key).sort((a, b) => a.startTime - b.startTime);
    return flagValue(this.preferences, "mergeDoubleLessons") ? mergeDoubles(day) : day;
  }
  private clock(): number {
    return this.nowDate.getHours() * 100 + this.nowDate.getMinutes();
  }
  get currentLesson(): Lesson | undefined {
    const clock = this.clock();
    return this.todayLessons.find((l) => l.code !== "cancelled" && l.startTime <= clock && clock < l.endTime);
  }
  get nextLesson(): Lesson | undefined {
    const clock = this.clock();
    const current = this.currentLesson;
    return this.todayLessons.find((l) => l.code !== "cancelled" && l !== current && l.startTime > clock);
  }
  progressOf(lesson: Lesson): number | null {
    return lessonProgress(lesson, this.todayNumber, this.nowDate);
  }
  minutesLeftOf(lesson: Lesson): number {
    return minutesLeft(lesson, this.nowDate);
  }
  subjectName(lesson: Lesson): string {
    return lesson.subjects[0]?.name || "—";
  }
  subjectLong(lesson: Lesson): string {
    return lesson.subjects[0]?.longName || lesson.subjects[0]?.name || "—";
  }
  roomTeacher(lesson: Lesson): string {
    return [lesson.rooms[0]?.name, this.teacherLabel(lesson)].filter(Boolean).join(" · ");
  }
  tint(lesson: Lesson): Record<string, string> {
    const { stripe, text } = subjectColors(lesson.subjects[0]?.name ?? "", this.dark);
    return { "--stripe": stripe, "--ink-subject": text };
  }
  tintOf(subject: string): Record<string, string> {
    const { stripe, text } = subjectColors(subject, this.dark);
    return { "--stripe": stripe, "--ink-subject": text };
  }
  /** One row per distinct start time of the visible days. */
  get grid(): GridLayout {
    return layoutWeek(this.timetableDays.map((day) => this.lessonsFor(day)));
  }
  gridStyle(item: { row: number; span: number }): Record<string, string> {
    return { "grid-row": `${item.row} / span ${item.span}` };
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
  /** Red current-time indicator in today's column when between lessons (when no tile contains now). */
  nowLineSlot(day: Date, slots: number[]): { row: number; pct: number } | null {
    if (!this.isToday(day) || !slots.length) return null;
    if (this.currentLesson) return null;
    const nowMin = this.nowDate.getHours() * 60 + this.nowDate.getMinutes();
    const toMin = (hhmm: number) => Math.floor(hhmm / 100) * 60 + (hhmm % 100);
    const firstMin = toMin(slots[0]);
    const lastMin = toMin(slots[slots.length - 1]) + 50;
    if (nowMin < firstMin || nowMin > lastMin) return null;
    for (let i = 0; i < slots.length; i++) {
      const start = toMin(slots[i]);
      const nextStart = i + 1 < slots.length ? toMin(slots[i + 1]) : start + 50;
      if (nowMin >= start && nowMin < nextStart) {
        return { row: i + 1, pct: ((nowMin - start) / Math.max(1, nextStart - start)) * 100 };
      }
    }
    return null;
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
    if (this.connected) await this.signOut(!!profile && !!this.gateway.connectProfile);
    if (!this.connected && !(profile && (await this.connectSavedProfile(profile)))) this.useProfile(profile);
  }
  /** Desktop: signs in with the login the system keychain holds for this profile, no password. */
  private async connectSavedProfile(profile: KnownProfile): Promise<boolean> {
    const connect = this.gateway.connectProfile?.bind(this.gateway);
    if (!connect || this.busy) return false;
    this.busy = true;
    this.error = "";
    try {
      if (!(await connect(profile.id))) return false;
      this.connected = true;
      this.eduOnly = false;
      this.rememberLogin = true;
      await this.openWorkspace();
      this.applyStartTab();
      await this.loadWeek();
      return true;
    } catch (error) {
      this.error = error === "vault_unavailable" ? this.t.vaultError : this.t.loginError;
      return this.connected;
    } finally {
      this.finish();
    }
  }
  async removeProfile(id: string) {
    if (this.workspace?.id === id) {
      await this.signOut();
      if (this.connected) return;
    }
    await this.gateway.forgetProfile?.(id).catch(() => undefined);
    this.profiles.remove(id);
    const kv = indexedDbKv(this.document.defaultView?.indexedDB);
    await (kv ? new EduFileStore(kv, id, "").clearProfile() : Promise.resolve()).catch(() => undefined);
    this.knownProfiles = this.profiles.list();
    this.savedEdu = this.findSavedEdu();
    this.profileRemoving = "";
    this.changeDetector.markForCheck();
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

  private async openWorkspace(): Promise<void> {
    const id = await this.gateway.profileId();
    if (!id) return;
    let storage: Storage | undefined;
    try {
      storage = this.document.defaultView?.localStorage;
    } catch {
      /* Local memory remains available. */
    }
    this.workspace = new PersonalWorkspace(id, storage);
    this.plannerData = null;
    if (this.login.server && this.login.school && this.login.username) {
      this.profiles.remember({ id, server: this.login.server, school: this.login.school, username: this.login.username });
      this.knownProfiles = this.profiles.list();
    }
    this.eduProfile = id;
    this.eduCache = new EduvidualCache(id, storage);
    this.eduDrafts = new EduDraftStore(id, storage);
    if (this.syncConnected) void this.syncSettings();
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
  /** Topic, homework and attachments from WebUntis; undefined while loading or when not offered. */
  lessonExtra?: { topic: string; homework: string[]; notes: string; attachments: { name: string; url: string }[] };
  lessonExtraLoading = false;
  private lessonExtraCache = new Map<string, LessonInfo | null>();
  openLesson(lesson: Lesson): void {
    this.lessonDetail = lesson;
    this.lessonExtra = undefined;
    const load = this.gateway.lessonInfo?.bind(this.gateway);
    if (!load) return;
    const key = `${lesson.date}:${lesson.startTime}:${lesson.endTime}`;
    const show = (info: LessonInfo | null) => {
      if (this.lessonDetail !== lesson) return;
      this.lessonExtra = info
        ? {
            topic: this.eduText(info.topic),
            homework: info.homework.map((h) => this.eduText(h)),
            notes: this.eduText(info.notes),
            attachments: info.attachments.filter((a) => /^https:\/\//i.test(a.url) || a.name),
          }
        : undefined;
    };
    if (this.lessonExtraCache.has(key)) return show(this.lessonExtraCache.get(key) ?? null);
    this.lessonExtraLoading = true;
    void load(lesson)
      .then((info) => {
        this.lessonExtraCache.set(key, info);
        show(info);
      })
      .catch(() => undefined)
      .finally(() => {
        this.lessonExtraLoading = false;
        this.changeDetector.markForCheck();
      });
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
    const key = `${this.searchQuery}|${this.workspaceRevision}|${this.summary.lessons.length}|${this.homeLessons.length}|${this.messages.length}|${this.eduItems.length}`;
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
    const t = this.t;
    const workspace = this.workspace;
    const courses = this.eduItems;
    const account = this.eduAccount;
    return {
      ...emptySources,
      pages: [...(this.visibleViews as View[])].map((view) => ({
        title: t[view],
        keywords: (t.searchKeywords as Record<string, string>)[view] ?? "",
        view,
      })),
      lessons: [...this.summary.lessons, ...this.homeLessons],
      exams: this.summary.exams,
      homeworks: this.summary.homeworks,
      messages: this.messages,
      todos: workspace?.todos() ?? [],
      notes: workspace?.notes() ?? new Map(),
      grades: workspace?.grades() ?? [],
      courses,
      files: courses.flatMap((course) =>
        (this.eduCache?.load(account, "files", String(course.id))?.value ?? []).map((file) => ({
          courseId: Number(course.id),
          courseTitle: course.title,
          moduleId: file.moduleId,
          name: file.name,
        })),
      ),
      assignments: courses.flatMap((course) => {
        const rows = this.eduCache?.load(account, "group", `assignments:${course.id}`)?.value ?? [];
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
    if (this.busy || !(this.visibleViews as View[]).includes(view)) return;
    if (hit.target.date) {
      const d = String(hit.target.date);
      this.start = this.monday(new Date(+d.slice(0, 4), +d.slice(4, 6) - 1, +d.slice(6, 8)));
    }
    if (view === "timetable" && hit.target.date) {
      this.active = view;
      await this.refresh();
      return;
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
  async restoreLogin() {
    const connect = this.gateway.connectSaved?.bind(this.gateway);
    if (!connect) return;
    this.busy = true;
    try {
      this.connected = await connect();
      if (this.connected) {
        this.rememberLogin = true;
        await this.openWorkspace();
        this.applyStartTab();
        await this.loadWeek();
      }
    } catch (error) {
      this.error =
        error === "vault_unavailable"
          ? this.t.vaultError
          : this.connected
            ? this.t.loadError
            : this.t.loginError;
    } finally {
      this.finish();
    }
  }
  async signIn() {
    if (this.busy) return;
    this.busy = true;
    this.error = "";
    try {
      await this.gateway.connect({ ...this.login }, this.rememberLogin);
      this.connected = true;
      this.eduOnly = false;
      await this.openWorkspace();
      this.applyStartTab();
      this.afterSignIn();
      await this.loadWeek();
    } catch (error) {
      this.error =
        error === "vault_unavailable" ? this.t.vaultError : this.t.loginError;
    } finally {
      this.login.password = "";
      this.finish();
    }
  }
  async loadWeek() {
    this.summary = { lessons: [], exams: [], homeworks: [] };
    try {
      this.summary = await this.gateway.week(
        this.stamp(this.start),
        this.stamp(this.end),
      );
      if (this.active === "absences") await this.loadAbsences();
      void this.remind();
    } catch {
      this.error = this.t.loadError;
    }
  }
  async changeWeek(offset: number) {
    if (this.busy) return;
    this.start = this.addDays(this.start, offset * 7);
    await this.refresh();
  }
  async goToday() {
    if (this.busy) return;
    this.start = this.monday(new Date());
    await this.refresh();
  }
  async navigate(view: View) {
    if (this.busy) return;
    this.active = view;
    this.mobileNav = false;
    this.error = "";
    if (view === "home") void this.loadHomeExtras();
    if (view === "planner" || view === "grades") void this.loadPlanner();
    if (view === "settings") {
      this.storageConfirm = this.storageCleared = false;
      void this.loadStorage();
    }
    if (
      view === "eduvidual" &&
      !this.eduLoaded &&
      !this.eduRestoreAttempted
    )
      await this.restoreEdu();
    else if (view === "absences" || view === "messages") await this.refresh();
    else if (view === "settings" && this.gateway.getAutoStart) {
      this.busy = true;
      try {
        this.autoStart = await this.gateway.getAutoStart();
      } catch {
        this.error = this.t.loadError;
      } finally {
        this.finish();
      }
    }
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
    if (this.busy) return;
    if (this.active === "home") this.homeExtrasLoaded = false;
    this.busy = true;
    this.error = "";
    try {
      if (this.active === "messages")
        this.messages = await this.gateway.messages();
      else if (this.active === "absences") {
        this.absences = [];
        await this.loadAbsences();
      } else if (this.active === "grades" || this.active === "planner")
        await this.loadPlanner();
      else if (this.active !== "eduvidual" && this.active !== "settings" && this.active !== "search")
        await this.loadWeek();
    } catch {
      this.error = this.t.loadError;
    } finally {
      this.finish();
    }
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
      this.acceptEduCourses(this.eduUser.trim(), courses);
    } catch (error) {
      this.error = this.eduError(error);
    } finally {
      this.eduPassword = "";
      this.finish();
    }
  }

  private acceptEduCourses(account: string, courses: SchoolItem[]): void {
    this.resetEduReads();
    this.eduAccount = account;
    this.eduUser = account;
    this.eduItems = courses.map((course) => ({
      id: course.id,
      title: this.eduText(course.title),
      description: this.eduText(course.description),
      ...(course.progress !== undefined && { progress: course.progress }),
    }));
    this.eduLoaded = true;
    this.eduOffline = false;
    this.eduSessionExpired = false;
    this.eduLastSync = new Date();
    this.eduCache?.save(account, "courses", this.eduItems.map((course) => ({
      id: course.id,
      title: cacheEduText(course.title),
      description: cacheEduText(course.description ?? ""),
      ...(course.progress !== undefined && { progress: course.progress }),
    })));
    void this.loadEduNotifications();
    void this.loadEduCalendar();
    if (this.canSyncDocuments) void this.loadDocumentSettings();
  }

  private showSavedEdu(): void {
    const account = this.eduCache?.account;
    if (!account) return;
    const saved = this.eduCache?.load(account, "courses");
    if (!saved) return;
    this.eduAccount = account;
    this.eduUser = account;
    this.eduItems = saved.value;
    this.eduLoaded = true;
    this.eduOffline = true;
    this.eduLastSync = new Date(saved.savedAt);
    void this.loadEduNotifications();
    void this.loadEduCalendar();
  }

  private resetEduReads(): void {
    ++this.eduCalendarRequest;
    this.eduCalendar = [];
    this.eduCalendarBusy = false;
    this.eduCalendarError = false;
    this.eduCalendarSaved = undefined;
    ++this.eduNotificationsRequest;
    this.eduNotifications = [];
    this.eduNotificationsBusy = false;
    this.eduNotificationBusy = 0;
    this.eduNotificationsSaved = undefined;
    this.eduNotificationsError = undefined;
    this.eduUnread = 0;
    this.closeCourse();
  }

  /** A rejected token ends the online session: keep the saved overview and ask for a new sign-in. */
  private noteEduFailure(error: unknown): void {
    if (!this.eduLoaded || this.eduOffline || !eduSessionLost(error)) return;
    this.eduOffline = true;
    this.eduSessionExpired = true;
    this.eduPassword = "";
    void this.gateway.eduSessionEnded?.();
    this.changeDetector.markForCheck();
  }
  eduSessionExpired = false;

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
  private async restoreEdu() {
    const restore = this.gateway.restoreEduvidual;
    if (this.busy) return;
    this.eduRestoreAttempted = true;
    this.busy = true;
    const workspace = this.workspace;
    try {
      const restored = await restore?.();
      if (this.workspace !== workspace || !(this.connected || this.eduOnly)) return;
      if (restored) {
        this.eduRemember = true;
        this.acceptEduCourses(restored.username, restored.courses);
      } else {
        this.showSavedEdu();
      }
    } catch (error) {
      if (this.workspace === workspace) {
        this.error = this.eduError(error);
        this.showSavedEdu();
      }
    } finally {
      this.finish();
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
        this.eduCache?.clear();
        await this.fileStore()?.clearProfile().catch(() => undefined);
      } finally {
        await this.gateway.disconnectEduvidual();
      }
    } catch (error) {
      this.error = this.eduError(error);
    } finally {
      this.eduLoaded = false;
      this.eduItems = [];
      this.eduUser = "";
      this.eduPassword = "";
      this.eduRemember = false;
      this.eduLastSync = null;
      this.eduAccount = "";
      this.eduOffline = false;
      this.eduSessionExpired = false;
      this.resetEduReads();
      this.finish();
    }
  }

  async loadEduCalendar(): Promise<void> {
    if (!this.eduLoaded || this.eduCalendarBusy) return;
    const request = ++this.eduCalendarRequest;
    this.eduCalendarBusy = true;
    this.eduCalendarError = false;
    this.eduCalendarSaved = undefined;
    try {
      if (this.eduOffline) throw new Error("offline");
      const data = await this.gateway.eduDetail("calendar", 1);
      if (request !== this.eduCalendarRequest) return;
      if (!Array.isArray(this.eduRecord(data)["events"])) throw new Error("response");
      this.eduCalendar = calendarEvents(data).map((e) => ({
        ...e,
        title: this.eduText(e.title),
        course: this.eduText(e.course),
      }));
      this.eduCache?.save(this.eduAccount, "calendar", this.eduCalendar.map((e) => ({
        ...e,
        title: cacheEduText(e.title),
        course: cacheEduText(e.course),
      })));
    } catch (error) {
      this.noteEduFailure(error);
      if (request === this.eduCalendarRequest) {
        const saved = this.eduCache?.load(this.eduAccount, "calendar");
        this.eduCalendar = saved?.value ?? [];
        this.eduCalendarSaved = saved?.savedAt;
        this.eduCalendarError = !saved;
      }
    } finally {
      if (request === this.eduCalendarRequest) {
        this.eduCalendarBusy = false;
        this.changeDetector.markForCheck();
      }
    }
  }

  /** Quiz facts as short lines, in the interface language. */
  private quizLines(q: ReturnType<typeof quizzes>[number]): string[] {
    const t = this.t;
    return [
      ...(q.opens !== undefined ? [t.eduQuizOpens(this.eduNotificationDate(q.opens))] : []),
      ...(q.closes !== undefined ? [t.eduQuizCloses(this.eduNotificationDate(q.closes))] : []),
      ...(q.timeLimitMinutes ? [t.eduQuizLimit(q.timeLimitMinutes)] : []),
      t.eduQuizAllowed(q.maxAttempts),
      ...(q.maxGrade ? [t.eduQuizMaxGrade(q.maxGrade)] : []),
    ];
  }
  private attemptLines(a: EduAttempt): string[] {
    const t = this.t as Record<string, unknown>;
    const state = t["eduAttempt" + a.state.charAt(0).toUpperCase() + a.state.slice(1)];
    return [
      ...(typeof state === "string" ? [state] : []),
      ...(a.started !== undefined ? [this.eduNotificationDate(a.started)] : []),
      ...(a.finished !== undefined ? [this.eduNotificationDate(a.finished)] : []),
      ...(a.points !== undefined ? [this.t.eduQuizPoints(a.points)] : []),
    ];
  }
  private feedbackLines(f: EduFeedback): string[] {
    const t = this.t;
    return [
      ...(f.grade ? [t.eduFeedbackGrade(f.grade)] : []),
      ...(f.comment ? [t.eduFeedbackComment(f.comment)] : []),
      ...(f.attempt !== undefined && f.attempt > 0 ? [t.eduAttemptNo(f.attempt + 1)] : []),
      ...(f.submittedAt !== undefined ? [t.eduSubmittedAt(this.eduNotificationDate(f.submittedAt))] : []),
    ];
  }

  async downloadPostFile(postId: number, file: EduPostFile): Promise<void> {
    const get = this.gateway.eduPostFile;
    if (!get || this.eduOffline || this.eduDetailSaved || this.eduPostFileBusy) return;
    const request = this.eduDetailRequest;
    this.eduPostFileBusy = true;
    this.eduPostFileError = false;
    try {
      const bytes = await get.call(this.gateway, this.eduDetailId, postId, file.index);
      if (request !== this.eduDetailRequest) return;
      this.showMaterial({ moduleId: 0, index: file.index, name: file.name, size: file.size, mime: "" }, bytes);
    } catch {
      if (request === this.eduDetailRequest) this.eduPostFileError = true;
    } finally {
      this.eduPostFileBusy = false;
      this.changeDetector.markForCheck();
    }
  }

  async loadEduNotifications(): Promise<void> {
    if (
      !this.eduLoaded ||
      this.eduNotificationsBusy ||
      this.eduNotificationBusy
    )
      return;
    const request = ++this.eduNotificationsRequest;
    this.eduNotificationsBusy = true;
    this.eduNotificationsError = undefined;
    this.eduNotificationsSaved = undefined;
    try {
      if (this.eduOffline) throw new Error("offline");
      const data = this.eduRecord(await this.gateway.eduNotifications());
      if (request !== this.eduNotificationsRequest) return;
      if (!Array.isArray(data["notifications"])) throw new Error("response");
      this.eduNotifications = this.eduList(data["notifications"]).flatMap(
        (raw) => {
          const id = Number(raw["id"]);
          if (!Number.isSafeInteger(id) || id <= 0) return [];
          const seconds = Number(raw["timecreated"]);
          return [
            {
              id,
              title: this.eduText(raw["subject"]),
              text: this.eduText(raw["smallmessage"] || raw["fullmessage"]),
              read: raw["read"] === true,
              date:
                Number.isSafeInteger(seconds) &&
                seconds > 0 &&
                seconds <= 8_640_000_000_000
                  ? seconds * 1000
                  : undefined,
            },
          ];
        },
      );
      const unread = Number(data["unreadcount"]);
      this.eduUnread =
        data["unreadcount"] != null &&
        Number.isSafeInteger(unread) &&
        unread >= 0
          ? unread
          : this.eduNotifications.filter((item) => !item.read).length;
      this.eduCache?.save(this.eduAccount, "notifications", {
        rows: this.eduNotifications.map((row) => ({
          ...row,
          title: cacheEduText(row.title),
          text: cacheEduText(row.text),
        })),
        unread: this.eduUnread,
      });
    } catch (error) {
      this.noteEduFailure(error);
      if (request === this.eduNotificationsRequest) {
        const saved = this.eduCache?.load(this.eduAccount, "notifications");
        if (saved) {
          this.eduNotifications = saved.value.rows;
          this.eduUnread = saved.value.unread;
          this.eduNotificationsSaved = saved.savedAt;
        } else {
          this.eduNotifications = [];
          this.eduUnread = 0;
          this.eduNotificationsError = "eduUnavailable";
        }
      }
    } finally {
      if (request === this.eduNotificationsRequest) {
        this.eduNotificationsBusy = false;
        this.changeDetector.markForCheck();
      }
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
      this.busy ||
      this.eduOffline ||
      this.eduNotificationsSaved ||
      this.eduNotificationBusy ||
      this.eduNotificationsBusy ||
      !this.eduNotifications.some((item) => item.id === id && !item.read)
    )
      return;
    const request = this.eduNotificationsRequest;
    this.eduNotificationBusy = id;
    this.eduNotificationsError = undefined;
    try {
      await this.gateway.eduMarkRead(id);
      if (request !== this.eduNotificationsRequest) return;
      this.eduNotifications = this.eduNotifications.map((item) =>
        item.id === id ? { ...item, read: true } : item,
      );
      this.eduUnread = Math.max(0, this.eduUnread - 1);
    } catch (error) {
      this.noteEduFailure(error);
      if (request === this.eduNotificationsRequest)
        this.eduNotificationsError = "eduReadUnconfirmed";
    } finally {
      if (request === this.eduNotificationsRequest) {
        this.eduNotificationBusy = 0;
        this.changeDetector.markForCheck();
      }
    }
  }

  async openCourse(course: SchoolItem) {
    if (this.eduForumBusy) return;
    const request = ++this.courseRequest;
    this.selectedCourse = course;
    this.courseSections = [];
    this.courseError = false;
    this.courseSaved = undefined;
    this.courseBusy = true;
    this.loadEduGroups(Number(course.id), request);
    void this.loadCourseFiles(course, request);
    try {
      if (this.eduOffline) throw new Error("offline");
      const sections = await this.gateway.courseContents(Number(course.id));
      if (request === this.courseRequest) {
        this.courseSections = sections.map((section) => ({
          id: section.id,
          title: this.eduText(section.title),
          description: this.eduText(section.description),
          modules: section.modules.map((module) => ({
            id: module.id,
            title: this.eduText(module.title),
            description: this.eduText(module.description),
            type: module.type,
          })),
        }));
        this.eduCache?.save(this.eduAccount, "contents", this.courseSections.map((section) => ({
          ...section,
          title: cacheEduText(section.title),
          description: cacheEduText(section.description),
          modules: section.modules.map((module) => ({
            ...module,
            title: cacheEduText(module.title),
            description: cacheEduText(module.description),
            type: cacheEduText(module.type),
          })),
        })), String(course.id));
      }
    } catch (error) {
      this.noteEduFailure(error);
      if (request === this.courseRequest) {
        const saved = this.eduCache?.load(this.eduAccount, "contents", String(course.id));
        this.courseSections = saved?.value ?? [];
        this.courseSaved = saved?.savedAt;
        this.courseError = !saved;
      }
    } finally {
      if (request === this.courseRequest) this.courseBusy = false;
      this.changeDetector.markForCheck();
    }
  }
  private fileStore(): EduFileStore | undefined {
    if (this.fileKv === undefined)
      this.fileKv = indexedDbKv(this.document.defaultView?.indexedDB) ?? null;
    return this.fileKv && this.eduProfile && this.eduAccount
      ? new EduFileStore(this.fileKv, this.eduProfile, this.eduAccount, this.storageLimit)
      : undefined;
  }
  private async loadCourseFiles(course: SchoolItem, request: number) {
    const id = Number(course.id);
    this.courseFiles = [];
    this.savedFiles = new Set();
    this.fileError = false;
    let files: EduMaterial[] | undefined;
    try {
      if (this.eduOffline || !this.gateway.eduCourseFiles) throw new Error("offline");
      files = await this.gateway.eduCourseFiles(id);
      this.eduCache?.save(
        this.eduAccount,
        "files",
        files.map((f) => ({ ...f, name: cacheEduText(f.name), mime: cacheEduText(f.mime) })),
        String(id),
      );
    } catch (error) {
      this.noteEduFailure(error);
      files = this.eduCache?.load(this.eduAccount, "files", String(id))?.value;
    }
    const saved = await this.fileStore()?.saved(id).catch(() => new Set<string>());
    if (request !== this.courseRequest) return;
    this.courseFiles = (files ?? []).map((f) => ({ ...f, name: this.eduText(f.name) }));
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
    const request = this.courseRequest;
    this.fileBusy = `${file.moduleId}:${file.index}`;
    this.fileError = false;
    try {
      const store = this.fileStore();
      let bytes = (await store?.get(courseId, file).catch(() => undefined))?.bytes;
      if (!bytes) {
        if (this.eduOffline || !this.gateway.eduFile) throw new Error("offline");
        bytes = await this.gateway.eduFile(courseId, file.moduleId, file.index);
        if (request !== this.courseRequest) return;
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
    const doc = this.document;
    const url = URL.createObjectURL(
      new Blob([bytes as BlobPart], { type: file.mime || "application/octet-stream" }),
    );
    const link = doc.createElement("a");
    link.href = url;
    link.download = file.name;
    link.rel = "noopener";
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 60_000);
  }
  closeCourse() {
    ++this.courseRequest;
    this.selectedCourse = null;
    this.courseSections = [];
    this.courseFiles = [];
    this.savedFiles = new Set();
    this.eduGroups = [];
    ++this.eduDetailRequest;
    this.eduDetailRows = [];
    this.eduForumId = 0;
    this.eduForumPost = undefined;
    this.eduForumStatus = undefined;
    this.eduDetailBusy = false;
    this.eduDetailOpened = false;
    this.courseBusy = false;
    this.courseError = false;
  }

  private eduRecord(value: unknown): Record<string, unknown> {
    return value !== null && typeof value === "object" && !Array.isArray(value)
      ? (value as Record<string, unknown>)
      : {};
  }
  private eduList(value: unknown): Record<string, unknown>[] {
    return Array.isArray(value) ? value.map((x) => this.eduRecord(x)) : [];
  }
  private eduText(value: unknown): string {
    return this.descriptionText(
      typeof value === "string" || typeof value === "number"
        ? String(value)
        : "",
    );
  }
  private async loadEduGroups(id: number, request: number) {
    ++this.eduDetailRequest;
    this.eduDetailRows = [];
    this.eduForumId = 0;
    this.eduForumPost = undefined;
    this.eduForumStatus = undefined;
    this.eduDetailOpened = false;
    this.eduDetailError = false;
    const groups: {
      kind: EduDetail;
      title: string;
      rows: { id: number; title: string; detail: string; lines?: string[]; canStart?: boolean }[];
      error: boolean;
      loading: boolean;
      saved?: number;
    }[] = [
      {
        kind: "assignments",
        title: this.t.eduAssignments,
        rows: [],
        error: false,
        loading: true,
      },
      {
        kind: "forums",
        title: this.t.eduForums,
        rows: [],
        error: false,
        loading: true,
      },
      {
        kind: "quizzes",
        title: this.t.eduQuizzes,
        rows: [],
        error: false,
        loading: true,
      },
      {
        kind: "grades",
        title: this.t.eduGrades,
        rows: [],
        error: false,
        loading: true,
      },
    ];
    this.eduGroups = groups;
    await Promise.all(
      groups.map(async (group) => {
        const key = `${group.kind}:${id}`;
        try {
          if (this.eduOffline) throw new Error("offline");
          const data = await this.gateway.eduDetail(group.kind, id);
          if (request !== this.courseRequest) return;
          const obj = this.eduRecord(data);
          const valid =
            group.kind === "forums"
              ? Array.isArray(data)
              : group.kind === "assignments"
                ? Array.isArray(obj["courses"])
                : group.kind === "quizzes"
                  ? Array.isArray(obj["quizzes"])
                  : Array.isArray(obj["usergrades"]);
          if (!valid) throw new Error("response");
          let rows: Record<string, unknown>[] = [];
          if (group.kind === "assignments")
            rows = this.eduList(obj["courses"]).flatMap((c) =>
              this.eduList(c["assignments"]),
            );
          if (group.kind === "forums") rows = this.eduList(data);
          if (group.kind === "quizzes") rows = this.eduList(obj["quizzes"]);
          if (group.kind === "grades")
            rows = this.eduList(
              this.eduList(obj["usergrades"])[0]?.["gradeitems"],
            );
          group.rows = rows.map((row) => ({
            id: Number(row["id"]) || 0,
            title: this.eduText(row["name"] ?? row["itemname"]),
            detail: this.eduText(row["intro"] ?? row["gradeformatted"]),
            canStart: row["cancreatediscussions"] === true,
          }));
          if (group.kind === "quizzes")
            group.rows = quizzes(data).map((q) => ({
              id: q.id,
              title: this.eduText(q.title),
              detail: this.eduText(q.intro),
              lines: this.quizLines(q),
            }));
          this.eduCache?.save(this.eduAccount, "group", group.rows.map((row) => ({
            id: row.id,
            title: cacheEduText(row.title),
            detail: cacheEduText(row.detail),
            ...(row.lines && { lines: row.lines.map(cacheEduText) }),
          })), key);
        } catch (error) {
          this.noteEduFailure(error);
          if (request !== this.courseRequest) return;
          const saved = this.eduCache?.load(this.eduAccount, "group", key);
          group.rows = saved?.value ?? [];
          group.saved = saved?.savedAt;
          group.error = !saved;
        } finally {
          group.loading = false;
          if (request === this.courseRequest)
            this.changeDetector.markForCheck();
        }
      }),
    );
  }
  async openEduDetail(kind: EduDetail, id: number, keepStatus = false) {
    if (this.eduForumBusy) return;
    if (kind === "discussions") this.eduForumId = id;
    else if (kind !== "posts") this.eduForumId = 0;
    this.eduForumPost = undefined;
    if (!keepStatus) this.eduForumStatus = undefined;
    const request = ++this.eduDetailRequest;
    this.eduDetailRows = [];
    this.eduPostFileError = false;
    this.eduDetailError = false;
    this.eduDetailSaved = undefined;
    this.eduDetailBusy = true;
    this.eduDetailOpened = true;
    this.eduDetailKind = kind;
    this.eduDetailId = id;
    const key = `${kind}:${id}`;
    try {
      if (this.eduOffline) throw new Error("offline");
      const data = await this.gateway.eduDetail(kind, id);
      if (request !== this.eduDetailRequest) return;
      const obj = this.eduRecord(data);
      let rows: Record<string, unknown>[] = [];
      if (kind !== "submission" && !Array.isArray(obj[kind])) throw new Error("response");
      if (kind === "submission" && (data === null || typeof data !== "object" || Array.isArray(data)))
        throw new Error("response");
      if (kind === "discussions")
        rows = this.eduList(obj["discussions"]).sort(
          (a, b) => Number(b["pinned"] === true) - Number(a["pinned"] === true),
        );
      if (kind === "posts")
        rows = this.eduList(obj["posts"])
          .filter((p) => p["isdeleted"] !== true)
          .sort(
            (a, b) =>
              (Number(a["timecreated"]) || 0) - (Number(b["timecreated"]) || 0),
          );
      if (kind === "attempts") rows = this.eduList(obj["attempts"]);
      if (kind === "submission") {
        const last = this.eduRecord(obj["lastattempt"]);
        const submission = this.eduRecord(
          last["submission"] ?? last["teamsubmission"],
        );
        rows = [
          {
            subject: submission["status"] ?? "-",
            message: this.eduRecord(obj["feedback"])["gradefordisplay"],
          },
        ];
      }
      this.eduDetailRows = rows.map((row) => ({
        id: Number(kind === "posts" ? row["id"] : row["discussion"]) || 0,
        pinned: row["pinned"] === true,
        canReply:
          kind === "posts" &&
          this.eduRecord(row["capabilities"])["reply"] === true,
        title: this.eduText(row["subject"] ?? row["name"] ?? row["state"]),
        detail: [
          this.eduText(
            this.eduRecord(row["author"])["fullname"] ?? row["userfullname"],
          ),
          this.eduText(row["message"] ?? row["sumgrades"]),
        ]
          .filter(Boolean)
          .join(" · "),
      }));
      if (kind === "posts")
        this.eduDetailRows.forEach((row, i) => {
          const files = postFiles(rows[i]);
          if (files.length) row.files = files;
        });
      if (kind === "submission") {
        const feedback = submissionFeedback(data);
        const state = this.t as Record<string, unknown>;
        const label = state["eduState" + feedback.state.charAt(0).toUpperCase() + feedback.state.slice(1)];
        this.eduDetailRows = [{
          id: 0,
          pinned: false,
          canReply: false,
          title: typeof label === "string" ? label : "-",
          detail: "",
          lines: this.feedbackLines(feedback).map((line) => this.eduText(line)),
        }];
      }
      if (kind === "attempts")
        this.eduDetailRows = quizAttempts(data).map((a) => ({
          id: a.number,
          pinned: false,
          canReply: false,
          title: this.t.eduAttemptNo(a.number),
          detail: "",
          lines: this.attemptLines(a),
        }));
      this.eduCache?.save(this.eduAccount, "detail", this.eduDetailRows.map((row) => ({
        ...row,
        canReply: false,
        title: cacheEduText(row.title),
        detail: cacheEduText(row.detail),
        ...(row.lines && { lines: row.lines.map(cacheEduText) }),
      })), key);
    } catch (error) {
      this.noteEduFailure(error);
      if (request === this.eduDetailRequest) {
        const saved = this.eduCache?.load(this.eduAccount, "detail", key);
        this.eduDetailRows = saved?.value ?? [];
        this.eduDetailSaved = saved?.savedAt;
        this.eduDetailError = !saved;
      }
    } finally {
      if (request === this.eduDetailRequest) {
        this.eduDetailBusy = false;
        this.changeDetector.markForCheck();
      }
    }
  }

  startEduPost(id: number, replyTo?: string): void {
    if (this.busy || this.eduOffline || this.eduDetailSaved || this.eduForumBusy || !id)
      return;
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
      this.busy || this.eduOffline || this.eduDetailSaved || !post ||
      this.eduForumBusy || !post.subject.trim() || !post.text.trim()
    ) return;
    this.eduForumBusy = true;
    this.eduForumStatus = undefined;
    const request = this.eduDetailRequest;
    try {
      await this.gateway.eduPostForum({ ...post });
      if (request !== this.eduDetailRequest) return;
      this.eduForumPost = undefined;
      this.eduForumStatus = "eduPostSent";
    } catch (error) {
      if (request !== this.eduDetailRequest) return;
      this.eduForumStatus =
        error === "permission" ||
        (error instanceof Error && error.message === "permission")
          ? "eduWritePermission"
          : "eduPostUnconfirmed";
    } finally {
      this.eduForumBusy = false;
      if (this.eduForumStatus === "eduPostSent")
        await this.openEduDetail(this.eduDetailKind, this.eduDetailId, true);
      this.changeDetector.markForCheck();
    }
  }
  eduDetailKind: EduDetail = "submission";
  eduDetailId = 0;
  get eduCourseId(): number {
    return Number(this.selectedCourse?.id) || 0;
  }

  private descriptionText(html: string): string {
    if (!html) return "";
    const template = document.createElement("template");
    template.innerHTML = html;
    for (const element of template.content.querySelectorAll(
      "script,style,template",
    ))
      element.remove();
    for (const element of template.content.querySelectorAll("br,p,li,div"))
      element.after(" ");
    return (template.content.textContent ?? "").replace(/\s+/g, " ").trim();
  }

  async syncDocuments(timer = false) {
    if (!this.gateway.syncDocuments || this.documentsBusy || this.busy) return;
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
  async signOut(keepSaved = false) {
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
      this.connected = false;
      this.workspace = null;
      this.plannerData = null;
      this.lessonNoteEditor = undefined;
      this.rememberLogin = false;
      this.eduLoaded = false;
      this.eduRestoreAttempted = false;
      this.eduRemember = false;
      this.eduLastSync = null;
      this.eduItems = [];
      this.eduAccount = "";
      this.eduCache = undefined;
      this.eduDrafts = undefined;
      this.eduOffline = false;
      this.resetEduReads();
      this.documentsReport = null;
      this.eduUser = "";
      this.summary = { lessons: [], exams: [], homeworks: [] };
      this.absences = [];
      this.absenceCalendar = undefined;
      this.absenceTotals = null;
      this.homeLessons = [];
      this.homeNews = [];
      this.messages = [];
      this.homeExtrasLoaded = false;
      this.lessonDetail = undefined;
      this.messageDetail = undefined;
      this.reportFormOpen = false;
      this.excuseFormOpen = false;
      this.workspaceRevision++;
      this.lessonExtra = undefined;
      this.lessonExtraCache.clear();
      this.searchOpen = false;
      this.reportStart = "";
      this.reportEnd = "";
      this.reportStartTime = "08:00";
      this.reportEndTime = "17:00";
      this.reportWholeDay = true;
      this.reportReason = "Krankheit";
      this.reportNote = "";
      this.reportStatus = undefined;
      this.messages = [];
      this.active = "home";
      this.finish();
    }
  }

  private finish() {
    this.busy = false;
    if (this.active === "home") void this.loadHomeExtras();
    this.changeDetector.markForCheck();
  }
}
