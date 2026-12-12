import { CommonModule, DOCUMENT } from "@angular/common";
import { ChangeDetectorRef, Component, inject } from "@angular/core";
import { FormsModule } from "@angular/forms";
import {
  SCHOOL_GATEWAY,
  SchoolGateway,
  SchoolItem,
  SchoolSummary,
  Lesson,
  UntisLogin,
} from "./gateway";

type View =
  | "home"
  | "timetable"
  | "exams"
  | "homeworks"
  | "absences"
  | "messages"
  | "eduvidual"
  | "settings";
type Lang = "de" | "en";
const words = {
  de: {
    home: "Startseite",
    timetable: "Stundenplan",
    exams: "Prüfungen",
    homeworks: "Hausübungen",
    absences: "Fehlzeiten",
    messages: "Nachrichten",
    eduvidual: "Eduvidual",
    settings: "Einstellungen",
    welcome: "Willkommen bei Schulpult",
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
    absencesHint: "Fehlzeiten in der ausgewählten Woche.",
    messagesHint: "Deine Nachrichten aus WebUntis.",
    eduHint:
      "Verbinde deinen Eduvidual-Account, um verfügbare Einträge abzurufen.",
    eduTitle: "Eduvidual verbinden",
    eduConnected: "Eduvidual-Einträge",
    eduButton: "Eduvidual verbinden",
    preferences: "Darstellung und Sprache",
    language: "Sprache",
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
    absences: "Absences",
    messages: "Messages",
    eduvidual: "Eduvidual",
    settings: "Settings",
    welcome: "Welcome to Schulpult",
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
    absencesHint: "Absences in the selected week.",
    messagesHint: "Your messages from WebUntis.",
    eduHint: "Connect your Eduvidual account to retrieve your courses.",
    eduTitle: "Connect Eduvidual",
    eduConnected: "Eduvidual courses",
    eduButton: "Connect Eduvidual",
    preferences: "Appearance and language",
    language: "Language",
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
  imports: [CommonModule, FormsModule],
  templateUrl: "./school-shell.html",
  styleUrl: "./school-shell.css",
})
export class SchoolShell {
  private readonly gateway: SchoolGateway = inject(SCHOOL_GATEWAY);
  private readonly changeDetector = inject(ChangeDetectorRef);
  private readonly document = inject(DOCUMENT);
  readonly views: View[] = [
    "home",
    "timetable",
    "exams",
    "homeworks",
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
    absences: "◴",
    messages: "✉",
    eduvidual: "▤",
    settings: "⚙",
  };
  language: Lang = "de";
  dark = false;
  active: View = "home";
  connected = false;
  busy = false;
  error = "";
  mobileNav = false;
  login: UntisLogin = { server: "", school: "", username: "", password: "" };
  eduUser = "";
  eduPassword = "";
  eduLoaded = false;
  summary: SchoolSummary = { lessons: [], exams: [], homeworks: [] };
  absences: SchoolItem[] = [];
  messages: SchoolItem[] = [];
  eduItems: SchoolItem[] = [];
  autoStart: boolean | undefined;
  start = this.monday(new Date());
  get t() {
    return words[this.language];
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
  get currentItems(): SchoolItem[] {
    return this.active === "exams"
      ? this.summary.exams
      : this.active === "homeworks"
        ? this.summary.homeworks
        : this.active === "absences"
          ? this.absences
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
    return this.stamp(date) === this.stamp(new Date());
  }
  lessonsFor(date: Date): Lesson[] {
    const key = this.stamp(date);
    return this.summary.lessons
      .filter((l) => l.date === key)
      .sort((a, b) => a.startTime - b.startTime);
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
  setLanguage(value: Lang) {
    this.language = value;
    this.document.documentElement.lang = value;
  }
  async signIn() {
    if (this.busy) return;
    this.busy = true;
    this.error = "";
    try {
      await this.gateway.connect({ ...this.login });
      this.connected = true;
      await this.loadWeek();
    } catch {
      this.error = this.t.loginError;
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
      if (this.active === "absences")
        this.absences = await this.gateway.absences(
          this.stamp(this.start),
          this.stamp(this.end),
        );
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
    if (view === "absences" || view === "messages") await this.refresh();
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
    this.busy = true;
    this.error = "";
    try {
      if (this.active === "messages")
        this.messages = await this.gateway.messages();
      else if (this.active === "absences") {
        this.absences = [];
        this.absences = await this.gateway.absences(
          this.stamp(this.start),
          this.stamp(this.end),
        );
      } else if (this.active !== "eduvidual" && this.active !== "settings")
        await this.loadWeek();
    } catch {
      this.error = this.t.loadError;
    } finally {
      this.finish();
    }
  }
  async connectEdu() {
    if (this.busy) return;
    this.busy = true;
    this.error = "";
    try {
      this.eduItems = await this.gateway.connectEduvidual(
        this.eduUser,
        this.eduPassword,
      );
      this.eduLoaded = true;
    } catch {
      this.error = this.t.loadError;
    } finally {
      this.eduPassword = "";
      this.finish();
    }
  }
  async signOut() {
    if (this.busy) return;
    this.busy = true;
    this.error = "";
    try {
      await this.gateway.disconnect();
      this.connected = false;
      this.eduLoaded = false;
      this.eduItems = [];
      this.eduUser = "";
      this.summary = { lessons: [], exams: [], homeworks: [] };
      this.absences = [];
      this.messages = [];
      this.active = "home";
    } catch {
      this.error = this.t.loadError;
    } finally {
      this.finish();
    }
  }

  private finish() {
    this.busy = false;
    this.changeDetector.markForCheck();
  }
}
