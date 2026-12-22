import { CommonModule } from "@angular/common";
import { ChangeDetectorRef, Component, EventEmitter, Input, OnChanges, OnInit, Output, SimpleChanges, inject } from "@angular/core";
import { FormsModule } from "@angular/forms";
import type { DayPlan, Live, LiveData, SchoolResources } from "./cached-gateway";
import type { Lesson, MasterData, MasterEntity, SchoolGateway, TimegridSlot } from "./gateway";
import { grouped, search, type SearchHit, type SearchKind, type SearchSources } from "./search";
import { isoWeek, layoutWeek, subjectColors } from "./shell-model";

const labels = {
  de: {
    title: "Suche & Räume",
    subtitle: "Globale Suche, freie Räume und Stundenpläne anderer Einheiten",
    tabSearch: "Suche",
    tabRooms: "Freie Räume",
    tabPlans: "Pläne",
    searchPlaceholder: "Fächer, Lehrkräfte, Räume, Aufgaben, Noten …",
    searchEmpty: "Keine Treffer gefunden.",
    searchHint: "Tippe los, um alle Bereiche gleichzeitig zu durchsuchen.",
    freeOnly: "Nur freie Räume",
    free: "Frei",
    occupied: "Belegt",
    filterRooms: "Raum suchen …",
    filterPlans: "Name oder Kürzel …",
    now: "Jetzt",
    date: "Datum",
    period: "Stunde",
    noRooms: "Keine Räume gefunden.",
    noEntries: "Keine Einträge gefunden.",
    derivedHint: "Nur aus deinem eigenen Stundenplan. Ob ein Raum wirklich frei ist, lässt sich so nicht sagen.",
    missingPlans: (n: number) => (n === 1 ? "Ein Stundenplan fehlt" : `${n} Stundenpläne fehlen`) + ", die Angaben können unvollständig sein.",
    unknown: "Unbekannt",
    failed: "Konnte nicht geladen werden.",
    forbidden: "Von der Schule nicht freigegeben.",
    offline: "Noch nichts gespeichert. Zum Laden bitte anmelden.",
    stale: "Nicht aktualisiert",
    asOf: "Stand",
    weekHint: (kw: number, range: string) => `KW ${kw} · ${range}`,
    backToRooms: "Zurück zu Räumen",
    backToList: "Zurück zur Liste",
    today: "Heute",
    prev: "Vorherige Woche",
    next: "Nächste Woche",
    loading: "Wird geladen …",
    emptyPlan: "Keine Stunden in dieser Woche.",
    teachers: "Lehrkräfte",
    classes: "Klassen",
    rooms: "Räume",
    subjects: "Fächer",
    freeCount: (free: number, total: number) => `${free} von ${total} frei`,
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
    } as Record<SearchKind, string>,
  },
  en: {
    title: "Search & rooms",
    subtitle: "Global search, free rooms and timetables of other units",
    tabSearch: "Search",
    tabRooms: "Free rooms",
    tabPlans: "Plans",
    searchPlaceholder: "Subjects, teachers, rooms, tasks, grades …",
    searchEmpty: "No results found.",
    searchHint: "Start typing to search across all sections at once.",
    freeOnly: "Free only",
    free: "Free",
    occupied: "Occupied",
    filterRooms: "Filter rooms …",
    filterPlans: "Name or code …",
    now: "Now",
    date: "Date",
    period: "Period",
    noRooms: "No rooms found.",
    noEntries: "No entries found.",
    derivedHint: "Only from your own timetable. It cannot tell whether a room is really free.",
    missingPlans: (n: number) => (n === 1 ? "One timetable is missing" : `${n} timetables are missing`) + ", so this may be incomplete.",
    unknown: "Unknown",
    failed: "Could not be loaded.",
    forbidden: "Not made available by the school.",
    offline: "Nothing saved yet. Please sign in to load it.",
    stale: "Not refreshed",
    asOf: "Updated",
    weekHint: (kw: number, range: string) => `Week ${kw} · ${range}`,
    backToRooms: "Back to rooms",
    backToList: "Back to list",
    today: "Today",
    prev: "Previous week",
    next: "Next week",
    loading: "Loading …",
    emptyPlan: "No lessons this week.",
    teachers: "Teachers",
    classes: "Classes",
    rooms: "Rooms",
    subjects: "Subjects",
    freeCount: (free: number, total: number) => `${free} of ${total} free`,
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
    } as Record<SearchKind, string>,
  },
};

const DEFAULT_SLOTS: TimegridSlot[] = [
  { name: "1", startTime: 800, endTime: 850 },
  { name: "2", startTime: 855, endTime: 945 },
  { name: "3", startTime: 955, endTime: 1045 },
  { name: "4", startTime: 1050, endTime: 1140 },
  { name: "5", startTime: 1145, endTime: 1235 },
  { name: "6", startTime: 1240, endTime: 1330 },
  { name: "7", startTime: 1335, endTime: 1425 },
  { name: "8", startTime: 1430, endTime: 1520 },
];

function stampOf(date: Date): number {
  return date.getFullYear() * 10000 + (date.getMonth() + 1) * 100 + date.getDate();
}
function isoOf(date: Date): string {
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;
}
function mondayOf(date: Date): Date {
  const d = new Date(date.getFullYear(), date.getMonth(), date.getDate());
  d.setDate(d.getDate() - ((d.getDay() + 6) % 7));
  return d;
}
function addDays(date: Date, count: number): Date {
  const d = new Date(date);
  d.setDate(d.getDate() + count);
  return d;
}
function fmtTime(hhmm: number): string {
  return `${String(Math.floor(hhmm / 100)).padStart(2, "0")}:${String(hhmm % 100).padStart(2, "0")}`;
}

interface RoomRow {
  entity: MasterEntity;
  /** null: unbekannt, weil die Pläne der anderen Klassen fehlen. */
  free: boolean | null;
  lesson?: Lesson;
}

@Component({
  selector: "search-rooms-view",
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="sr-page">
      <div class="page-heading">
        <div>
          <button *ngIf="selectedEntity" type="button" class="back-pill" (click)="closePlan()">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M15 5l-7 7 7 7"/></svg>
            {{ tab === 'rooms' ? text.backToRooms : text.backToList }}
          </button>
          <h1>{{ selectedEntity ? (selectedEntity.longName || selectedEntity.name) : text.title }}</h1>
          <p *ngIf="!selectedEntity">{{ text.subtitle }}</p>
          <p *ngIf="selectedEntity">{{ weekSubtitle }}</p>
        </div>
        <div *ngIf="selectedEntity" class="week-nav">
          <button type="button" class="icon-pill" (click)="shiftWeek(-1)" [attr.aria-label]="text.prev">
            <svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 5l-7 7 7 7"/></svg>
          </button>
          <button type="button" class="chip" (click)="goThisWeek()">{{ text.today }}</button>
          <button type="button" class="icon-pill" (click)="shiftWeek(1)" [attr.aria-label]="text.next">
            <svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 5l7 7-7 7"/></svg>
          </button>
        </div>
      </div>

      <!-- ENTITY WEEK PLAN -->
      <ng-container *ngIf="selectedEntity; else tabsContent">
        <ng-container *ngTemplateOutlet="loadNote; context: { $implicit: planLive }"></ng-container>
        <div *ngIf="(!planLive || planLive.value) && !planGrid.slots.length" class="card empty-card"><p>{{ text.emptyPlan }}</p></div>
        <div *ngIf="planGrid.slots.length" class="card plan-card" [style.--days]="planDays.length">
          <div class="week-head">
            <span></span>
            <div *ngFor="let day of planDays" class="wh" [class.today]="isToday(day)">
              <small>{{ dayLabel(day) }}</small>
              <b>{{ day.getDate() }}.{{ day.getMonth() + 1 }}.</b>
            </div>
          </div>
          <div class="week-body" [style.--rows]="planGrid.slots.length">
            <ng-container *ngFor="let slot of planGrid.slots; let r = index">
              <span *ngFor="let day of planDays; let d = index" class="empty-slot" [style.grid-row]="r + 1" [style.grid-column]="d + 2" aria-hidden="true"></span>
            </ng-container>
            <span *ngFor="let slot of planGrid.slots; let i = index" class="slot-time" [style.grid-row]="i + 1">{{ fmtTime(slot) }}</span>
            <ng-container *ngFor="let col of planGrid.columns; let d = index">
              <button
                *ngFor="let item of col"
                type="button"
                class="tile"
                [class.cancelled]="item.lesson.code === 'cancelled'"
                [style]="tintStyle(item.lesson)"
                [style.grid-row]="item.row + ' / span ' + item.span"
                [style.grid-column]="d + 2"
                [style.width]="item.lanes ? 'calc(' + 100 / item.lanes + '% - 2px)' : null"
                [style.margin-left.%]="item.lanes ? (item.lane! * 100) / item.lanes : null"
                (click)="lessonSelected.emit(item.lesson)"
              >
                <b class="t-sub">{{ item.lesson.subjects[0]?.name || '—' }}</b>
                <span *ngIf="selectedEntity.type !== 4 && item.lesson.rooms.length">{{ item.lesson.rooms[0].name }}</span>
                <span *ngIf="selectedEntity.type === 4 && item.lesson.classes?.length">{{ item.lesson.classes![0].name }}</span>
                <span *ngIf="item.lesson.teachers.length">{{ item.lesson.teachers[0].name }}</span>
              </button>
            </ng-container>
          </div>
        </div>
      </ng-container>

      <!-- TABS CONTENT -->
      <ng-template #tabsContent>
        <div class="tabs-bar" role="tablist">
          <button type="button" role="tab" [attr.aria-selected]="tab === 'search'" [class.on]="tab === 'search'" (click)="tab = 'search'">
            {{ text.tabSearch }}
          </button>
          <button type="button" role="tab" [attr.aria-selected]="tab === 'rooms'" [class.on]="tab === 'rooms'" (click)="selectTab('rooms')">
            {{ text.tabRooms }}
            <b *ngIf="freeRoomCount > 0">{{ freeRoomCount }}</b>
          </button>
          <button type="button" role="tab" [attr.aria-selected]="tab === 'plans'" [class.on]="tab === 'plans'" (click)="selectTab('plans')">
            {{ text.tabPlans }}
          </button>
        </div>

        <!-- GLOBAL SEARCH TAB -->
        <ng-container *ngIf="tab === 'search'">
          <div class="search-box-wrap">
            <svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/></svg>
            <input
              type="search"
              autocomplete="off"
              [(ngModel)]="query"
              [placeholder]="text.searchPlaceholder"
              [attr.aria-label]="text.tabSearch"
            />
          </div>
          <p *ngIf="!query.trim()" class="muted-hint">{{ text.searchHint }}</p>
          <p *ngIf="query.trim() && !searchHits.length" class="card empty-card">{{ text.searchEmpty }}</p>
          <div class="hit-groups" *ngIf="searchGroups.length">
            <section *ngFor="let g of searchGroups" class="card group-card">
              <h2>{{ text.searchKinds[g.kind] }}</h2>
              <button *ngFor="let hit of g.hits" type="button" class="hit-row" (click)="hitSelected.emit(hit)">
                <span class="hit-icon" aria-hidden="true" [ngSwitch]="g.kind">
                  <svg *ngSwitchCase="'teacher'" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="8" r="4"/><path d="M4 20c0-4 3.6-6 8-6s8 2 8 6"/></svg>
                  <svg *ngSwitchCase="'subject'" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M12 6c-2-1.5-5-2-8-2v14c3 0 6 .5 8 2 2-1.5 5-2 8-2V4c-3 0-6 .5-8 2zM12 6v14"/></svg>
                  <svg *ngSwitchCase="'room'" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M13 4h3a2 2 0 0 1 2 2v14M3 20h18M6 20V6a2 2 0 0 1 2-2h5v16"/><circle cx="11" cy="12" r="0.8" fill="currentColor"/></svg>
                  <svg *ngSwitchCase="'grade'" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M2 9l10-5 10 5-10 5z"/><path d="M6 11v5c0 1.5 3 3 6 3s6-1.5 6-3v-5"/></svg>
                  <svg *ngSwitchCase="'exam'" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M12 4l2.4 5 5.6.7-4.1 3.8 1.1 5.5L12 16.3 7 19l1.1-5.5L4 9.7 9.6 9z"/></svg>
                  <svg *ngSwitchCase="'message'" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M3 7l9 6 9-6"/></svg>
                  <svg *ngSwitchCase="'note'" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M6 3h9l4 4v14H6z"/><path d="M9 12h6M9 16h4"/></svg>
                  <svg *ngSwitchCase="'homework'" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="4" width="14" height="17" rx="2"/><path d="M9 3h6v3H9zM9 11h6M9 15h6"/></svg>
                  <svg *ngSwitchCase="'todo'" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="8"/><path d="M9 12l2 2 4-4"/></svg>
                  <svg *ngSwitchDefault viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="10" rx="1.5"/><rect x="14" y="3" width="7" height="6" rx="1.5"/><rect x="14" y="13" width="7" height="8" rx="1.5"/><rect x="3" y="17" width="7" height="4" rx="1.5"/></svg>
                </span>
                <div class="hit-text">
                  <strong>{{ hit.title }}</strong>
                  <small *ngIf="hit.subtitle">{{ hit.subtitle }}</small>
                </div>
                <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 5l7 7-7 7"/></svg>
              </button>
            </section>
          </div>
        </ng-container>

        <!-- FREE ROOMS TAB -->
        <ng-container *ngIf="tab === 'rooms'">
          <section class="card filter-card">
            <div class="filter-row">
              <label class="date-label">
                <span>{{ text.date }}</span>
                <input type="date" [(ngModel)]="roomDateIso" (ngModelChange)="loadDay()" />
              </label>
              <label class="room-search">
                <span>{{ text.rooms }}</span>
                <input type="search" [(ngModel)]="roomQuery" [placeholder]="text.filterRooms" />
              </label>
              <label class="toggle-chip" [class.on]="freeOnly">
                <input type="checkbox" [(ngModel)]="freeOnly" />
                {{ text.freeOnly }}
              </label>
            </div>
            <div class="period-chips" role="group" [attr.aria-label]="text.period">
              <button type="button" class="chip" [class.on]="selectedSlotStart === null" (click)="selectedSlotStart = null">{{ text.now }}</button>
              <button
                *ngFor="let s of slots"
                type="button"
                class="chip"
                [class.on]="selectedSlotStart === s.startTime"
                (click)="selectedSlotStart = s.startTime"
              >
                <b *ngIf="s.name">{{ s.name }}.</b> {{ fmtTime(s.startTime) }}
              </button>
            </div>
            <div class="rooms-summary">
              <span *ngIf="dayLive?.value">{{ text.freeCount(freeRoomCount, allRoomRows.length) }}</span>
              <small *ngIf="dayLive?.value?.missing as missing">{{ text.missingPlans(missing) }}</small>
              <small *ngIf="!dayLive || dayLive.failure && !dayLive.value">{{ text.derivedHint }}</small>
            </div>
          </section>

          <ng-container *ngTemplateOutlet="loadNote; context: { $implicit: masterLive?.value ? dayLive : masterLive }"></ng-container>
          <p *ngIf="(!masterLive || masterLive.value) && !filteredRoomRows.length" class="card empty-card">{{ text.noRooms }}</p>

          <div *ngIf="filteredRoomRows.length" class="room-grid">
            <button
              *ngFor="let row of filteredRoomRows"
              type="button"
              class="card room-card"
              [class.free]="row.free === true"
              [class.occupied]="row.free === false"
              (click)="openEntity(row.entity)"
            >
              <div class="room-head">
                <div class="room-icon" [class.free]="row.free === true">
                  <svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M13 4h3a2 2 0 0 1 2 2v14M3 20h18M6 20V6a2 2 0 0 1 2-2h5v16"/><circle cx="11" cy="12" r="0.8" fill="currentColor"/></svg>
                </div>
                <div class="room-title">
                  <strong>{{ row.entity.name }}</strong>
                  <small *ngIf="row.entity.longName">{{ row.entity.longName }}</small>
                </div>
                <span class="status-pill" [class.free]="row.free === true">{{ row.free === null ? text.unknown : row.free ? text.free : text.occupied }}</span>
              </div>
              <div *ngIf="row.lesson as l" class="room-lesson">
                <span>{{ l.subjects[0]?.longName || l.subjects[0]?.name || '—' }}</span>
                <small>{{ fmtTime(l.startTime) }}–{{ fmtTime(l.endTime) }}<ng-container *ngIf="l.teachers.length"> · {{ l.teachers[0].name }}</ng-container></small>
              </div>
            </button>
          </div>
        </ng-container>

        <!-- OTHER PLANS TAB -->
        <ng-container *ngIf="tab === 'plans'">
          <div class="period-chips">
            <button type="button" class="chip" [class.on]="planCategory === 2" (click)="planCategory = 2">{{ text.teachers }}</button>
            <button type="button" class="chip" [class.on]="planCategory === 1" (click)="planCategory = 1">{{ text.classes }}</button>
            <button type="button" class="chip" [class.on]="planCategory === 4" (click)="planCategory = 4">{{ text.rooms }}</button>
            <button type="button" class="chip" [class.on]="planCategory === 3" (click)="planCategory = 3">{{ text.subjects }}</button>
          </div>
          <div class="search-box-wrap" style="margin-top: 12px">
            <svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/></svg>
            <input type="search" [(ngModel)]="planQuery" [placeholder]="text.filterPlans" />
          </div>
          <ng-container *ngTemplateOutlet="loadNote; context: { $implicit: masterLive }"></ng-container>
          <p *ngIf="(!masterLive || masterLive.value) && !planEntities.length" class="card empty-card" style="margin-top: 14px">{{ text.noEntries }}</p>
          <section *ngIf="planEntities.length" class="card group-card" style="margin-top: 14px">
            <button *ngFor="let e of planEntities" type="button" class="hit-row" (click)="openEntity(e)">
              <div class="hit-text">
                <strong>{{ e.longName || e.name }}</strong>
                <small *ngIf="e.longName">{{ e.name }}</small>
              </div>
              <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 5l7 7-7 7"/></svg>
            </button>
          </section>
        </ng-container>
      </ng-template>
      <ng-template #loadNote let-shown>
        <ng-container *ngIf="shown">
          <p *ngIf="shown.state === 'firstLoad'" class="muted-hint" role="status">{{ text.loading }}</p>
          <p *ngIf="shown.state === 'forbidden'" class="muted-hint" role="status">{{ text.forbidden }}</p>
          <p *ngIf="shown.state === 'failed'" class="muted-hint" role="alert">
            {{ shown.failure === 'auth' ? text.offline : text.failed }}
            <button *ngIf="shown.failure !== 'auth'" type="button" class="chip" (click)="shown.retry()">{{ retryLabel }}</button>
          </p>
          <p *ngIf="shown.value" class="muted-hint">
            <ng-container *ngIf="shown.failure">{{ text.stale }} · </ng-container>{{ text.asOf }} {{ shown.at | date: "dd.MM. HH:mm" }}
            <button *ngIf="shown.failure" type="button" class="chip" (click)="shown.retry()">{{ retryLabel }}</button>
          </p>
        </ng-container>
      </ng-template>
    </div>
  `,
  styles: `
    :host { display: block; color: var(--ink); }
    * { box-sizing: border-box; }
    .sr-page { max-width: 1280px; margin: 0 auto; }
    .page-heading { display: flex; align-items: flex-start; justify-content: space-between; gap: 16px; margin-bottom: 18px; flex-wrap: wrap; }
    .page-heading h1 { margin: 0; font-size: clamp(26px, 4vw, 32px); line-height: 1.12; letter-spacing: -0.02em; font-weight: 800; }
    .page-heading p { margin: 6px 0 0; color: var(--muted); font-size: 15px; }
    .back-pill { display: inline-flex; align-items: center; gap: 4px; margin-bottom: 8px; padding: 6px 12px 6px 8px; border: 1px solid var(--line); border-radius: 999px; background: var(--panel); color: var(--accent); font-size: 13px; font-weight: 700; cursor: pointer; }
    .week-nav { display: flex; align-items: center; gap: 6px; }
    .icon-pill { display: grid; place-items: center; width: 40px; height: 40px; border: 1px solid var(--line); border-radius: 50%; background: var(--panel); color: var(--ink); cursor: pointer; }
    .icon-pill:hover { background: var(--soft); }

    .tabs-bar { display: flex; gap: 8px; margin-bottom: 18px; overflow-x: auto; padding-bottom: 2px; }
    .tabs-bar button { display: inline-flex; align-items: center; gap: 8px; height: 40px; padding: 0 16px; border: 1px solid var(--line); border-radius: 999px; background: var(--panel); color: var(--muted); font-size: 14px; font-weight: 650; cursor: pointer; white-space: nowrap; }
    .tabs-bar button b { min-width: 22px; padding: 1px 7px; border-radius: 999px; background: var(--soft); color: var(--ink); font-size: 12px; text-align: center; }
    .tabs-bar button.on { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
    .tabs-bar button.on b { background: color-mix(in srgb, var(--on-accent) 22%, transparent); color: inherit; }

    .card { background: var(--panel); border: 1px solid var(--line); border-radius: 24px; padding: 20px; }
    .search-box-wrap { display: flex; align-items: center; gap: 10px; background: var(--panel); border: 1px solid var(--line); border-radius: 18px; padding: 0 16px; min-height: 50px; }
    .search-box-wrap:focus-within { border-color: var(--accent); box-shadow: 0 0 0 3px color-mix(in srgb, var(--accent) 22%, transparent); }
    .search-box-wrap svg { color: var(--muted); flex: none; }
    .search-box-wrap input { flex: 1; border: 0; background: transparent; color: var(--ink); font: inherit; font-size: 15px; outline: none; padding: 12px 0; min-width: 0; }
    .muted-hint { color: var(--muted); font-size: 14px; margin: 14px 4px; }
    .empty-card { text-align: center; color: var(--muted); padding: 32px 20px; margin-top: 14px; }

    .hit-groups { display: grid; gap: 14px; margin-top: 14px; }
    .group-card { padding: 14px 16px; }
    .group-card h2 { margin: 2px 6px 8px; font-size: 12px; text-transform: uppercase; letter-spacing: 0.06em; color: var(--muted); font-weight: 700; }
    .hit-row { display: flex; align-items: center; gap: 12px; width: 100%; padding: 11px 10px; border: 0; border-radius: 14px; background: transparent; color: inherit; text-align: left; cursor: pointer; }
    .hit-row:hover { background: var(--soft); }
    .hit-icon { width: 34px; height: 34px; border-radius: 12px; background: var(--soft); color: var(--muted); display: grid; place-items: center; flex: none; }
    .hit-row:hover .hit-icon { background: var(--accent-soft); color: var(--accent); }
    .hit-row > svg { color: var(--tertiary); flex: none; }
    .hit-text { display: flex; flex-direction: column; gap: 2px; min-width: 0; flex: 1; }
    .hit-text strong { font-size: 15px; font-weight: 650; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .hit-text small { font-size: 13px; color: var(--muted); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }

    .filter-card { display: flex; flex-direction: column; gap: 14px; margin-bottom: 16px; }
    .filter-row { display: flex; flex-wrap: wrap; align-items: flex-end; gap: 12px; }
    .date-label, .room-search { display: flex; flex-direction: column; gap: 5px; font-size: 12px; font-weight: 700; color: var(--muted); }
    .date-label input, .room-search input { font: inherit; font-size: 14px; color: var(--ink); background: var(--panel); border: 1px solid var(--line); border-radius: 14px; padding: 9px 12px; outline: none; }
    .date-label input:focus, .room-search input:focus { border-color: var(--accent); box-shadow: 0 0 0 3px color-mix(in srgb, var(--accent) 22%, transparent); }
    .room-search { flex: 1; min-width: 180px; }
    .toggle-chip { display: inline-flex; align-items: center; gap: 8px; height: 40px; padding: 0 14px; border: 1px solid var(--line); border-radius: 999px; background: var(--panel); color: var(--muted); font-size: 13px; font-weight: 650; cursor: pointer; user-select: none; }
    .toggle-chip input { accent-color: var(--accent); margin: 0; }
    .toggle-chip.on { border-color: var(--accent); background: var(--accent-soft); color: var(--accent); }
    .period-chips { display: flex; flex-wrap: wrap; gap: 8px; }
    .chip { padding: 7px 14px; border: 1px solid var(--line); border-radius: 999px; background: var(--panel); color: var(--muted); font-size: 13px; font-weight: 650; cursor: pointer; white-space: nowrap; }
    .chip.on { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
    .rooms-summary { display: flex; align-items: center; justify-content: space-between; gap: 10px; flex-wrap: wrap; padding-top: 10px; border-top: 1px solid var(--line); font-size: 13px; font-weight: 700; }
    .rooms-summary small { font-weight: 500; color: var(--muted); }

    .room-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 240px), 1fr)); gap: 12px; align-items: start; }
    .room-card { display: flex; flex-direction: column; gap: 10px; text-align: left; padding: 16px; cursor: pointer; color: inherit; transition: border-color 0.15s, background 0.15s; }
    .room-card:hover { border-color: var(--accent); }
    .room-card.free { border-color: color-mix(in srgb, #16a34a 35%, var(--line)); }
    .room-head { display: flex; align-items: center; gap: 12px; width: 100%; }
    .room-icon { display: grid; place-items: center; width: 40px; height: 40px; border-radius: 14px; background: var(--soft); color: var(--muted); flex: none; }
    .room-icon.free { background: color-mix(in srgb, #16a34a 14%, transparent); color: #16a34a; }
    .room-title { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px; }
    .room-title strong { font-size: 16px; font-weight: 800; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .room-title small { font-size: 12px; color: var(--muted); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .status-pill { padding: 4px 10px; border-radius: 999px; font-size: 12px; font-weight: 700; background: var(--soft); color: var(--muted); flex: none; }
    .status-pill.free { background: color-mix(in srgb, #16a34a 14%, transparent); color: #16a34a; }
    .room-lesson { display: flex; flex-direction: column; gap: 2px; padding-top: 8px; border-top: 1px solid var(--line); font-size: 13px; }
    .room-lesson span { font-weight: 650; }
    .room-lesson small { color: var(--muted); }

    .plan-card { padding: 16px; overflow-x: auto; }
    .week-head, .week-body { display: grid; grid-template-columns: 50px repeat(var(--days, 5), minmax(0, 1fr)); column-gap: 6px; min-width: 440px; }
    .week-head { padding-bottom: 10px; border-bottom: 1px solid var(--line); margin-bottom: 8px; }
    .wh { display: flex; flex-direction: column; align-items: center; gap: 3px; }
    .wh small { font-size: 12px; font-weight: 700; text-transform: uppercase; color: var(--tertiary); }
    .wh b { padding: 4px 9px; border-radius: 999px; font-size: 13px; font-weight: 650; }
    .wh.today b { background: var(--accent); color: var(--on-accent); }
    .week-body { grid-template-rows: repeat(var(--rows, 1), minmax(62px, auto)); row-gap: 6px; }
    .empty-slot { border-radius: 12px; background: color-mix(in srgb, var(--soft) 65%, transparent); pointer-events: none; z-index: 0; }
    .slot-time { font-size: 12px; color: var(--tertiary); font-variant-numeric: tabular-nums; padding-top: 2px; }
    .tile { position: relative; z-index: 1; display: flex; flex-direction: column; gap: 2px; padding: 7px 8px; border: 0; border-left: 4px solid var(--stripe); border-radius: 12px; background: color-mix(in srgb, var(--stripe) var(--tint, 10%), var(--panel)); color: var(--ink-subject, var(--ink)); text-align: left; cursor: pointer; min-width: 0; }
    .tile .t-sub { font-size: 14px; font-weight: 800; }
    .tile span { font-size: 12px; opacity: 0.85; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .tile.cancelled { border: 2px solid var(--k-cancelled); background: color-mix(in srgb, var(--k-cancelled) 10%, var(--panel)); }
    .tile.cancelled .t-sub { text-decoration: line-through; }
  `,
})
export class SearchRoomsView implements OnChanges, OnInit {
  @Input({ required: true }) language!: "de" | "en";
  @Input({ required: true }) sources!: SearchSources;
  @Input({ required: true }) lessons: Lesson[] = [];
  @Input() gateway?: SchoolGateway;
  /** Gespeichertes zuerst; jeder Plan und jeder Tag hat seinen eigenen Datensatz. */
  @Input({ required: true }) data!: LiveData;
  @Input({ required: true }) resources!: SchoolResources;
  @Input() retryLabel = "";
  @Input() dark = false;
  @Input() nowDate = new Date();
  @Output() readonly hitSelected = new EventEmitter<SearchHit>();
  @Output() readonly lessonSelected = new EventEmitter<Lesson>();

  tab: "search" | "rooms" | "plans" = "rooms";
  query = "";
  roomDateIso = isoOf(new Date());
  roomQuery = "";
  freeOnly = false;
  selectedSlotStart: number | null = null;
  planCategory: 1 | 2 | 3 | 4 = 2;
  planQuery = "";

  private readonly cdr = inject(ChangeDetectorRef);
  selectedEntity?: MasterEntity;
  planMonday = mondayOf(new Date());

  ngOnInit(): void {
    if (this.tab === "rooms" || this.tab === "plans") void this.loadMaster();
  }

  ngOnChanges(changes: SimpleChanges): void {
    if (changes["nowDate"] && !this.roomDateIso) this.roomDateIso = isoOf(this.nowDate);
  }

  get text() {
    return labels[this.language];
  }
  get masterLive(): Live<MasterData> | undefined {
    return this.gateway?.masterData && this.data.live("master");
  }
  get master(): MasterData | undefined {
    return this.masterLive?.value;
  }
  /** Alle Stunden der Schule am gewählten Tag. */
  get dayLive(): Live<DayPlan> | undefined {
    return this.gateway?.masterData && this.gateway.timetableFor && this.data.live(`day:${this.targetDateStamp}`);
  }
  /** Plan der gewählten Lehrkraft, Klasse oder des Raums; undefined heißt: nur aus dem eigenen Plan. */
  get planLive(): Live<Lesson[]> | undefined {
    const e = this.selectedEntity;
    return e && e.id > 0 && this.gateway?.timetableFor
      ? this.data.live(this.resources.plan(e.type, e.id, stampOf(this.planMonday)).key)
      : undefined;
  }
  get planLessons(): Lesson[] {
    const e = this.selectedEntity;
    if (!e) return [];
    return this.planLive ? (this.planLive.value ?? []) : this.filterLocalLessons(e, stampOf(this.planMonday), stampOf(addDays(this.planMonday, 6)));
  }
  get slots(): TimegridSlot[] {
    if (this.master?.timegrid.length) return this.master.timegrid;
    const seen = new Map<number, number>();
    for (const l of this.lessons) {
      if (l.endTime > l.startTime && !seen.has(l.startTime)) seen.set(l.startTime, l.endTime);
    }
    if (seen.size >= 3) {
      return [...seen.entries()]
        .sort((a, b) => a[0] - b[0])
        .map(([startTime, endTime], idx) => ({ name: String(idx + 1), startTime, endTime }));
    }
    return DEFAULT_SLOTS;
  }

  async selectTab(tab: "search" | "rooms" | "plans"): Promise<void> {
    this.tab = tab;
    if (tab === "rooms" || tab === "plans") await this.loadMaster();
  }

  private async loadMaster(): Promise<void> {
    if (!this.gateway?.masterData) return;
    await this.data.show(this.resources.master());
    this.cdr.markForCheck();
    if (this.tab === "rooms") await this.loadDay();
  }
  async loadDay(): Promise<void> {
    if (!this.master || !this.dayLive) return;
    await this.data.show(this.resources.day(this.master, this.targetDateStamp));
    this.cdr.markForCheck();
  }

  get searchHits(): SearchHit[] {
    return search(this.query, this.sources, stampOf(this.nowDate));
  }
  get searchGroups() {
    return grouped(this.searchHits);
  }

  private derivedEntities(type: 1 | 2 | 3 | 4): MasterEntity[] {
    const seen = new Map<string, MasterEntity>();
    let seq = 0; // Negativ: keine Kennung der Schule, also auch keine Anfrage damit.
    for (const l of this.lessons) {
      const list = type === 4 ? l.rooms : type === 2 ? l.teachers : type === 1 ? (l.classes ?? []) : l.subjects;
      for (const item of list) {
        const key = item.name.trim();
        if (!key || seen.has(key)) continue;
        seen.set(key, { id: --seq, name: key, longName: item.longName && item.longName !== key ? item.longName : undefined, type });
      }
    }
    return [...seen.values()].sort((a, b) => a.name.localeCompare(b.name, this.language));
  }

  private roomsList(): MasterEntity[] {
    return this.master?.rooms.length ? this.master.rooms : this.derivedEntities(4);
  }

  private get targetClock(): number {
    if (this.selectedSlotStart !== null) return this.selectedSlotStart;
    return this.nowDate.getHours() * 100 + this.nowDate.getMinutes();
  }
  private get targetDateStamp(): number {
    return /^\d{4}-\d{2}-\d{2}$/.test(this.roomDateIso) ? Number(this.roomDateIso.replaceAll("-", "")) : stampOf(this.nowDate);
  }

  get allRoomRows(): RoomRow[] {
    const date = this.targetDateStamp;
    const at = this.targetClock;
    const plan = this.dayLive?.value;
    const activeLessons = (plan?.lessons ?? this.lessons).filter(
      (l) => l.code !== "cancelled" && l.date === date && l.startTime <= at && at < l.endTime,
    );
    return this.roomsList().map((entity) => {
      const lesson = activeLessons.find((l) => l.rooms.some((r) => r.name === entity.name));
      return { entity, free: lesson ? false : plan ? true : null, lesson };
    });
  }
  get freeRoomCount(): number {
    return this.allRoomRows.filter((r) => r.free === true).length;
  }
  get filteredRoomRows(): RoomRow[] {
    const q = this.roomQuery.trim().toLowerCase();
    return this.allRoomRows.filter((row) => {
      if (this.freeOnly && !row.free) return false;
      if (!q) return true;
      return row.entity.name.toLowerCase().includes(q) || (row.entity.longName?.toLowerCase().includes(q) ?? false);
    });
  }

  get planEntities(): MasterEntity[] {
    const base =
      this.planCategory === 4 ? (this.master?.rooms.length ? this.master.rooms : this.derivedEntities(4))
      : this.planCategory === 2 ? (this.master?.teachers.length ? this.master.teachers : this.derivedEntities(2))
      : this.planCategory === 1 ? (this.master?.classes.length ? this.master.classes : this.derivedEntities(1))
      : (this.master?.subjects.length ? this.master.subjects : this.derivedEntities(3));
    const q = this.planQuery.trim().toLowerCase();
    return q
      ? base.filter((e) => e.name.toLowerCase().includes(q) || (e.longName?.toLowerCase().includes(q) ?? false))
      : base;
  }

  async openEntity(entity: MasterEntity): Promise<void> {
    this.selectedEntity = entity;
    this.planMonday = mondayOf(this.nowDate);
    await this.loadPlan();
  }
  closePlan(): void {
    this.selectedEntity = undefined;
  }
  async shiftWeek(offset: number): Promise<void> {
    this.planMonday = addDays(this.planMonday, offset * 7);
    await this.loadPlan();
  }
  async goThisWeek(): Promise<void> {
    this.planMonday = mondayOf(this.nowDate);
    await this.loadPlan();
  }
  private async loadPlan(): Promise<void> {
    const e = this.selectedEntity;
    if (e && this.planLive) await this.data.show(this.resources.plan(e.type, e.id, stampOf(this.planMonday)));
    this.cdr.markForCheck();
  }
  private filterLocalLessons(e: MasterEntity, start: number, end: number): Lesson[] {
    return this.lessons.filter((l) => {
      if (l.date < start || l.date > end) return false;
      if (e.type === 4) return l.rooms.some((r) => r.name === e.name);
      if (e.type === 2) return l.teachers.some((t) => t.name === e.name);
      if (e.type === 1) return (l.classes ?? []).some((c) => c.name === e.name);
      return l.subjects.some((s) => s.name === e.name);
    });
  }
  get planDays(): Date[] {
    const saturday = stampOf(addDays(this.planMonday, 5));
    const last = Math.max(0, ...this.planLessons.map((lesson) => lesson.date));
    return Array.from({ length: last > saturday ? 7 : last === saturday ? 6 : 5 }, (_, i) => addDays(this.planMonday, i));
  }
  get planGrid() {
    return layoutWeek(
      this.planDays.map((day) => {
        const key = stampOf(day);
        return this.planLessons.filter((l) => l.date === key).sort((a, b) => a.startTime - b.startTime);
      }),
    );
  }
  get weekSubtitle(): string {
    const fmt = (d: Date, year = false) =>
      new Intl.DateTimeFormat(this.language === "de" ? "de-AT" : "en-GB", {
        day: "numeric",
        month: "short",
        ...(year ? { year: "numeric" as const } : {}),
      }).format(d);
    return this.text.weekHint(isoWeek(this.planMonday), `${fmt(this.planMonday)} – ${fmt(addDays(this.planMonday, 4), true)}`);
  }
  dayLabel(d: Date): string {
    return new Intl.DateTimeFormat(this.language === "de" ? "de-AT" : "en-GB", { weekday: "short" }).format(d);
  }
  isToday(d: Date): boolean {
    return stampOf(d) === stampOf(this.nowDate);
  }
  fmtTime(hhmm: number): string {
    return fmtTime(hhmm);
  }
  tintStyle(lesson: Lesson): Record<string, string> {
    const { stripe, text } = subjectColors(lesson.subjects[0]?.name ?? "", this.dark);
    return { "--stripe": stripe, "--ink-subject": text };
  }
}
