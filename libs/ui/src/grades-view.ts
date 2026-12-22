import { CommonModule } from "@angular/common";
import { Component, EventEmitter, HostListener, Input, OnChanges, Output, SimpleChanges } from "@angular/core";
import { FormsModule } from "@angular/forms";
import { CHART, gradeScatter, gradeTrend, recentComparisons } from "./grade-charts";
import {
  PersonalWorkspace,
  assessmentStatistics,
  categoryAverages,
  gradeCategories,
  gradeValue,
  requiredGrade,
  roundedGrade,
  selfAssessment,
  subjectGrades,
  type Grade,
  type GradeCategory,
  type GradeWeights,
} from "./personal-workspace";

const STOPS = ["--success", "--success", "--k-roomChange", "--k-substitution", "--k-cancelled"];

/** Green (1) -> red (5) for Austrian grades, from the status roles of the look. Zero purple. */
export function gradeColor(grade: number | null | undefined): string {
  if (grade == null || !Number.isFinite(grade)) return "var(--muted)";
  const g = Math.max(1, Math.min(5, grade)) - 1;
  const i = Math.min(3, Math.floor(g));
  return `color-mix(in srgb, var(${STOPS[i + 1]}) ${Math.round((g - i) * 100)}%, var(${STOPS[i]}))`;
}

const labels = {
  de: {
    title: "Noten",
    overall: "Gesamtschnitt",
    count: (n: number) => `${n} ${n === 1 ? "Note" : "Noten"}`,
    pending: (n: number) => `${n} offen`,
    tabOverview: "Übersicht",
    tabEntries: "Einträge",
    tabStats: "Statistik",
    addGrade: "Note hinzufügen",
    addForSubject: "Note eintragen",
    config: "Notenschlüssel",
    csv: "CSV",
    back: "Alle Fächer",
    gradeWord: "Note",
    rounded: "Gerundet",
    noGrades: "Noch keine Noten erfasst",
    noGradesHint: "Trage deine erste Note oder Schularbeit ein, um Schnitt, Verlauf und Zielnote zu sehen.",
    allSubjects: "Alle",
    subject: "Fach",
    subjectCodeHint: "z. B. AM, D, DBI",
    entryTitle: "Bezeichnung",
    date: "Datum",
    category: "Kategorie",
    result: "Ergebnis",
    percent: "Prozent (%)",
    derivedHint: (g: string) => `Entspricht Note ${g}`,
    estimate: "Einschätzung (optional)",
    estimateGrade: "Geschätzte Note",
    estimatePercent: "Geschätzte %",
    note: "Notiz",
    save: "Speichern",
    cancel: "Abbrechen",
    edit: "Bearbeiten",
    remove: "Löschen",
    undo: "Rückgängig",
    invalid: "Bitte prüfe Fach, Datum und Werte (Note 1–5 oder 0–100 %).",
    trend: "Notenverlauf",
    trendSingle: "Füge eine zweite Note in diesem Fach hinzu, um die Verlaufskurve zu sehen.",
    trendEmpty: "Noch keine gewerteten Noten in diesem Fach.",
    targetTitle: "Zielnote berechnen",
    targetGoal: "Gewünschte Zeugnisnote",
    targetNext: "Nächste Leistungsfeststellung",
    required: (g: string, p: number) => `Benötigt: ${g} (ca. ${p} %)`,
    safe: "Die Zielnote ist auch mit einer 5 erreichbar.",
    unreachable: "Mit der nächsten Note allein nicht erreichbar.",
    entriesTitle: "Einträge",
    weightsTitle: "Notenschlüssel und Gewichte",
    defaultScope: "Standard für alle Fächer",
    minimum: (n: number) => `Mindestprozent für ${n}`,
    statsTitle: "Selbst­einschätzung & Statistik",
    accuracy: "Treffsicherheit",
    spotOn: "Deine Einschätzungen sind im Schnitt genau richtig.",
    pessimistic: (v: string) => `Du schätzt dich im Schnitt um ${v} Noten zu schlecht ein.`,
    optimistic: (v: string) => `Du schätzt dich im Schnitt um ${v} Noten zu gut ein.`,
    deviation: "Mittlere Abweichung",
    hitRate: "Trefferquote",
    byCategory: "Schnitt je Kategorie",
    recent: "Letzte Vergleiche",
    scatter: "Einschätzung vs. Ergebnis",
    scatterHint: "Punkte auf der Linie = perfekt eingeschätzt",
    estimateAxis: "Einschätzung",
    resultAxis: "Ergebnis",
    buckets: "Einschätzung minus Ergebnis",
    tooOptimistic: "← zu optimistisch",
    tooPessimistic: "zu pessimistisch →",
    best: "Beste",
    worst: "Schwächste",
    schoolwork: "Schularbeit",
    test: "Test",
    oral: "Mündlich",
    participation: "Mitarbeit",
    homework: "Hausübung",
    project: "Projekt",
    other: "Sonstiges",
    searchOpen: "Suche öffnen",
    refresh: "Aktualisieren",
  },
  en: {
    title: "Grades",
    overall: "Overall average",
    count: (n: number) => `${n} ${n === 1 ? "grade" : "grades"}`,
    pending: (n: number) => `${n} pending`,
    tabOverview: "Overview",
    tabEntries: "Entries",
    tabStats: "Statistics",
    addGrade: "Add grade",
    addForSubject: "Add entry",
    config: "Thresholds",
    csv: "CSV",
    back: "All subjects",
    gradeWord: "Grade",
    rounded: "Rounded",
    noGrades: "No grades recorded yet",
    noGradesHint: "Add your first exam or grade to track averages, trends, and target scores.",
    allSubjects: "All",
    subject: "Subject",
    subjectCodeHint: "e.g. AM, D, DBI",
    entryTitle: "Title",
    date: "Date",
    category: "Category",
    result: "Result",
    percent: "Percent (%)",
    derivedHint: (g: string) => `Corresponds to grade ${g}`,
    estimate: "Self-estimate (optional)",
    estimateGrade: "Estimated grade",
    estimatePercent: "Estimated %",
    note: "Note",
    save: "Save",
    cancel: "Cancel",
    edit: "Edit",
    remove: "Delete",
    undo: "Undo",
    invalid: "Please check subject, date and values (grade 1–5 or 0–100%).",
    trend: "Grade trend",
    trendSingle: "Add a second grade in this subject to display the trend chart.",
    trendEmpty: "No graded entries in this subject yet.",
    targetTitle: "Target grade calculator",
    targetGoal: "Target report grade",
    targetNext: "Next assessment",
    required: (g: string, p: number) => `Required: ${g} (approx. ${p}%)`,
    safe: "Target grade is reachable even with a 5.",
    unreachable: "Not reachable with the next grade alone.",
    entriesTitle: "Entries",
    weightsTitle: "Grade thresholds & weights",
    defaultScope: "Default for all subjects",
    minimum: (n: number) => `Minimum % for ${n}`,
    statsTitle: "Self-assessment & statistics",
    accuracy: "Accuracy",
    spotOn: "Your estimates are spot on average.",
    pessimistic: (v: string) => `You rate yourself ${v} grades too low on average.`,
    optimistic: (v: string) => `You rate yourself ${v} grades too high on average.`,
    deviation: "Mean deviation",
    hitRate: "Hit rate",
    byCategory: "Average by category",
    recent: "Recent comparisons",
    scatter: "Estimate vs. result",
    scatterHint: "Dots on the line = perfect estimate",
    estimateAxis: "Estimate",
    resultAxis: "Result",
    buckets: "Estimate minus result",
    tooOptimistic: "← too optimistic",
    tooPessimistic: "too pessimistic →",
    best: "Best",
    worst: "Lowest",
    schoolwork: "Written exam",
    test: "Test",
    oral: "Oral",
    participation: "Participation",
    homework: "Homework",
    project: "Project",
    other: "Other",
    searchOpen: "Open search",
    refresh: "Refresh",
  },
};

function todayIso(): string {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}

@Component({
  selector: "grades-view",
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="grades-page">
      <div class="page-heading">
        <div>
          <button *ngIf="selectedSubject" type="button" class="back-pill" (click)="selectedSubject = ''">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M15 5l-7 7 7 7"/></svg>
            {{ text.back }}
          </button>
          <h1>{{ selectedSubject ? subjectTitle(selectedSubject) : text.title }}</h1>
          <p *ngIf="!selectedSubject">{{ subtitle }}</p>
          <p *ngIf="selectedSubject">{{ selectedSubject }} · {{ text.count(selectedSubjectStats?.gradedCount ?? 0) }}<ng-container *ngIf="(selectedSubjectStats?.pendingCount ?? 0) > 0"> · {{ text.pending(selectedSubjectStats!.pendingCount) }}</ng-container></p>
        </div>
        <div class="header-actions">
          <button type="button" class="primary-pill" (click)="openGradeEditor(undefined, selectedSubject || '')">
            <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg>
            <span>{{ selectedSubject ? text.addForSubject : text.addGrade }}</span>
          </button>
          <button type="button" class="icon-pill" (click)="openConfig(selectedSubject || '')" [attr.aria-label]="text.config" [title]="text.config">
            <svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3M1 14h6M9 8h6M17 16h6"/></svg>
          </button>
          <button *ngIf="grades.length" type="button" class="icon-pill" (click)="exportCsv()" [attr.aria-label]="text.csv" [title]="text.csv">
            <svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4M7 10l5 5 5-5M12 15V3"/></svg>
          </button>
        </div>
      </div>
      <ng-content></ng-content>

      <div *ngIf="undoFn" class="undo-bar" role="status">
        <span>{{ text.remove }}</span>
        <button type="button" class="text-btn" (click)="restore()">{{ text.undo }}</button>
      </div>

      <!-- SUBJECT DETAIL VIEW -->
      <ng-container *ngIf="selectedSubject && selectedSubjectStats as detail; else mainTabs">
        <div class="detail-grid">
          <div class="detail-col">
            <section class="card hero-card">
              <div class="hero-main">
                <div class="grade-badge large" [style.--gc]="badgeColor(detail.average)">
                  {{ detail.average !== null ? fmt(detail.average) : '–' }}
                </div>
                <div class="hero-meta">
                  <div class="hero-label">{{ text.overall }}</div>
                  <strong class="hero-rounded" *ngIf="rounded(detail.average) as rg">{{ text.rounded }}: {{ rg }}</strong>
                  <div class="cat-pills" *ngIf="detail.categories.length">
                    <span *ngFor="let c of detail.categories" class="cat-pill">
                      <i [style.background]="badgeColor(c.average)"></i>
                      {{ text[c.category] }} <b>{{ fmt(c.average) }}</b>
                    </span>
                  </div>
                </div>
              </div>
              <div class="mini-stats" *ngIf="subjectMinMax as mm">
                <div><small>{{ text.best }}</small><strong [style.color]="badgeColor(mm.best)">{{ fmt(mm.best) }}</strong></div>
                <div><small>{{ text.worst }}</small><strong [style.color]="badgeColor(mm.worst)">{{ fmt(mm.worst) }}</strong></div>
                <div><small>{{ text.count(detail.gradedCount) }}</small><strong>{{ detail.gradedCount }}</strong></div>
              </div>
            </section>

            <section class="card chart-card">
              <h2>{{ text.trend }}</h2>
              <ng-container *ngIf="subjectTrend as tc; else noSubjectTrend">
                <svg class="trend-svg" [attr.viewBox]="'0 0 ' + chartW + ' ' + chartH" role="img" [attr.aria-label]="text.trend">
                  <defs>
                    <linearGradient id="subj-trend-fill" x1="0" y1="0" x2="0" y2="1">
                      <stop offset="0%" stop-color="var(--accent)" stop-opacity="0.22" />
                      <stop offset="100%" stop-color="var(--accent)" stop-opacity="0.01" />
                    </linearGradient>
                  </defs>
                  <g class="grid-lines">
                    <line *ngFor="let tk of tc.ticks" x1="34" [attr.x2]="chartW - 16" [attr.y1]="tk.y" [attr.y2]="tk.y" />
                  </g>
                  <text *ngFor="let tk of tc.ticks" class="axis-tick" text-anchor="end" x="26" [attr.y]="tk.y + 4">{{ tk.label }}</text>
                  <path class="trend-area" [attr.d]="tc.area" fill="url(#subj-trend-fill)" />
                  <polyline class="trend-line" [attr.points]="tc.line" />
                  <g *ngFor="let d of tc.dots">
                    <circle class="trend-dot" [attr.cx]="d.x" [attr.cy]="d.y" r="5.5" [attr.fill]="d.color">
                      <title>{{ d.label }}</title>
                    </circle>
                  </g>
                  <text *ngFor="let xl of tc.xLabels" class="axis-tick" [attr.text-anchor]="xl.anchor" [attr.x]="xl.x" [attr.y]="chartH - 6">{{ xl.label }}</text>
                </svg>
              </ng-container>
              <ng-template #noSubjectTrend>
                <p class="empty-inline">{{ detail.gradedCount === 1 ? text.trendSingle : text.trendEmpty }}</p>
              </ng-template>
            </section>
          </div>

          <div class="detail-col">
            <section class="card target-card">
              <h2>{{ text.targetTitle }}</h2>
              <label class="field-label">{{ text.targetGoal }}</label>
              <div class="goal-pills" role="group" [attr.aria-label]="text.targetGoal">
                <button
                  *ngFor="let g of [1,2,3,4,5]"
                  type="button"
                  class="goal-pill"
                  [class.on]="targetValue === g"
                  [style.--gc]="badgeColor(g)"
                  (click)="setTarget(selectedSubject, g)"
                >{{ g }}</button>
              </div>
              <label class="field-label" style="margin-top: 14px">
                {{ text.targetNext }}
                <select [(ngModel)]="targetCategory">
                  <option *ngFor="let c of categories" [ngValue]="c">{{ text[c] }}</option>
                </select>
              </label>
              <div *ngIf="targetResult as res" class="target-result" [attr.data-state]="res.state" role="status">
                {{ res.state === 'safe' ? text.safe : res.state === 'unreachable' ? text.unreachable : text.required(fmt(res.grade), res.percent) }}
              </div>
            </section>

            <section class="card list-card">
              <h2>{{ text.entriesTitle }}</h2>
              <div *ngIf="!selectedSubjectEntries.length" class="empty-inline">{{ text.noGrades }}</div>
              <div class="entry-list">
                <article *ngFor="let entry of selectedSubjectEntries" class="entry-row">
                  <div class="grade-badge" [style.--gc]="badgeColor(resultOf(entry))">
                    {{ resultOf(entry) !== undefined ? fmtShort(resultOf(entry)!) : '–' }}
                  </div>
                  <div class="entry-body">
                    <strong>{{ entry.title || text[entry.category] }}</strong>
                    <div class="entry-meta">
                      <span>{{ formatDate(entry.date) }}</span>
                      <span>· {{ text[entry.category] }}</span>
                      <span *ngIf="entry.actualPercent != null">· {{ fmtPercent(entry.actualPercent) }} %</span>
                    </div>
                    <div *ngIf="entry.estimateGrade != null && resultOf(entry) !== undefined" class="est-pill">
                      {{ fmtShort(entry.estimateGrade) }} → {{ fmtShort(resultOf(entry)!) }}
                    </div>
                    <p *ngIf="entry.note" class="entry-note">{{ entry.note }}</p>
                  </div>
                  <div class="entry-actions">
                    <button type="button" class="mini-icon" (click)="openGradeEditor(entry)" [attr.aria-label]="text.edit" [title]="text.edit">
                      <svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 20h9M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/></svg>
                    </button>
                    <button type="button" class="mini-icon danger" (click)="removeGrade(entry)" [attr.aria-label]="text.remove" [title]="text.remove">
                      <svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6"/></svg>
                    </button>
                  </div>
                </article>
              </div>
            </section>
          </div>
        </div>
      </ng-container>

      <!-- MAIN TABS -->
      <ng-template #mainTabs>
        <div class="tabs-bar" role="tablist">
          <button type="button" role="tab" [attr.aria-selected]="tab === 'overview'" [class.on]="tab === 'overview'" (click)="tab = 'overview'">
            {{ text.tabOverview }}
            <b *ngIf="subjectAverages.length">{{ subjectAverages.length }}</b>
          </button>
          <button type="button" role="tab" [attr.aria-selected]="tab === 'entries'" [class.on]="tab === 'entries'" (click)="tab = 'entries'">
            {{ text.tabEntries }}
            <b>{{ grades.length }}</b>
          </button>
          <button type="button" role="tab" [attr.aria-selected]="tab === 'stats'" [class.on]="tab === 'stats'" (click)="tab = 'stats'">
            {{ text.tabStats }}
          </button>
        </div>

        <!-- OVERVIEW TAB -->
        <ng-container *ngIf="tab === 'overview'">
          <div *ngIf="!subjectAverages.length" class="card empty-card">
            <div class="empty-icon" aria-hidden="true">
              <svg viewBox="0 0 24 24" width="32" height="32" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M2 9l10-5 10 5-10 5z"/><path d="M6 11v5c0 1.5 3 3 6 3s6-1.5 6-3v-5"/></svg>
            </div>
            <h2>{{ text.noGrades }}</h2>
            <p>{{ text.noGradesHint }}</p>
            <button type="button" class="primary-pill" (click)="openGradeEditor()">
              {{ text.addGrade }}
            </button>
          </div>

          <div *ngIf="subjectAverages.length" class="subject-grid">
            <button
              *ngFor="let row of subjectAverages"
              type="button"
              class="card subject-card"
              (click)="openSubject(row.subject)"
            >
              <div class="subject-head">
                <div class="grade-badge" [style.--gc]="badgeColor(row.average)">
                  {{ row.average !== null ? fmt(row.average) : '–' }}
                </div>
                <div class="subject-title-wrap">
                  <strong>{{ subjectTitle(row.subject) }}</strong>
                  <small>
                    <ng-container *ngIf="subjectTitle(row.subject) !== row.subject">{{ row.subject }} · </ng-container>{{ text.count(row.gradedCount) }}<ng-container *ngIf="row.pendingCount > 0"> · {{ text.pending(row.pendingCount) }}</ng-container>
                  </small>
                </div>
                <div class="rounded-col" *ngIf="rounded(row.average) as rg">
                  <b>{{ rg }}</b>
                  <span>{{ text.gradeWord }}</span>
                </div>
              </div>
              <div class="cat-pills" *ngIf="row.categories.length">
                <span *ngFor="let c of row.categories" class="cat-pill">
                  <i [style.background]="badgeColor(c.average)"></i>
                  {{ text[c.category] }} <b>{{ fmt(c.average) }}</b>
                </span>
              </div>
            </button>
          </div>
        </ng-container>

        <!-- ALL ENTRIES TAB -->
        <ng-container *ngIf="tab === 'entries'">
          <div *ngIf="subjects.length > 1" class="filter-chips">
            <button type="button" class="chip" [class.on]="!entryFilter" (click)="entryFilter = ''">{{ text.allSubjects }}</button>
            <button *ngFor="let s of subjects" type="button" class="chip" [class.on]="entryFilter === s" (click)="entryFilter = s">{{ s }}</button>
          </div>
          <div *ngIf="!filteredEntries.length" class="card empty-card">
            <h2>{{ text.noGrades }}</h2>
            <p>{{ text.noGradesHint }}</p>
          </div>
          <section *ngIf="filteredEntries.length" class="card list-card">
            <div class="entry-list">
              <article *ngFor="let entry of filteredEntries" class="entry-row">
                <div class="grade-badge" [style.--gc]="badgeColor(resultOf(entry))">
                  {{ resultOf(entry) !== undefined ? fmtShort(resultOf(entry)!) : '–' }}
                </div>
                <div class="entry-body">
                  <strong>{{ entry.subject }} · {{ entry.title || text[entry.category] }}</strong>
                  <div class="entry-meta">
                    <span>{{ formatDate(entry.date) }}</span>
                    <span>· {{ text[entry.category] }}</span>
                    <span *ngIf="entry.actualPercent != null">· {{ fmtPercent(entry.actualPercent) }} %</span>
                  </div>
                  <p *ngIf="entry.note" class="entry-note">{{ entry.note }}</p>
                </div>
                <div class="entry-actions">
                  <button type="button" class="mini-icon" (click)="openGradeEditor(entry)" [attr.aria-label]="text.edit" [title]="text.edit">
                    <svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 20h9M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/></svg>
                  </button>
                  <button type="button" class="mini-icon danger" (click)="removeGrade(entry)" [attr.aria-label]="text.remove" [title]="text.remove">
                    <svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6"/></svg>
                  </button>
                </div>
              </article>
            </div>
          </section>
        </ng-container>

        <!-- STATS TAB -->
        <ng-container *ngIf="tab === 'stats'">
          <div *ngIf="!grades.length" class="card empty-card">
            <h2>{{ text.noGrades }}</h2>
            <p>{{ text.noGradesHint }}</p>
          </div>
          <div *ngIf="grades.length" class="detail-grid">
            <div class="detail-col">
              <section class="card hero-card">
                <div class="hero-main">
                  <div class="grade-badge large" [style.--gc]="badgeColor(overall)">
                    {{ overall !== null ? fmt(overall) : '–' }}
                  </div>
                  <div class="hero-meta">
                    <div class="hero-label">{{ text.overall }}</div>
                    <strong class="hero-rounded">{{ text.count(gradedCount) }}</strong>
                    <div *ngIf="categoryRows.length" class="cat-pills">
                      <span *ngFor="let r of categoryRows" class="cat-pill">
                        <i [style.background]="badgeColor(r.average)"></i>
                        {{ text[r.category] }} <b>{{ fmt(r.average) }}</b> ({{ r.count }})
                      </span>
                    </div>
                  </div>
                </div>
              </section>

              <section class="card chart-card" *ngIf="overallTrend as tc">
                <h2>{{ text.trend }}</h2>
                <svg class="trend-svg" [attr.viewBox]="'0 0 ' + chart.w + ' ' + chart.h" role="img" [attr.aria-label]="text.trend">
                  <g class="grid-lines">
                    <line *ngFor="let tk of tc.ticks" [attr.x1]="chart.left" [attr.x2]="chart.w - chart.right" [attr.y1]="tk.y" [attr.y2]="tk.y" />
                  </g>
                  <text *ngFor="let tk of tc.ticks" class="axis-tick" text-anchor="end" [attr.x]="chart.left - 5" [attr.y]="tk.y + 3">{{ tk.label }}</text>
                  <text class="axis-tick" [attr.x]="chart.left" [attr.y]="chart.h - 6">{{ formatDate(tc.from) }}</text>
                  <text class="axis-tick" text-anchor="end" [attr.x]="chart.w - chart.right" [attr.y]="chart.h - 6">{{ formatDate(tc.to) }}</text>
                  <polyline class="trend-line" [attr.points]="tc.line" />
                  <circle *ngFor="let d of tc.dots" class="trend-dot" [attr.cx]="d.x" [attr.cy]="d.y" r="4.5" fill="var(--accent)"><title>{{ d.label }}</title></circle>
                </svg>
              </section>
            </div>

            <div class="detail-col">
              <section class="card chart-card" *ngIf="assessment as stats">
                <h2>{{ text.accuracy }}: {{ stats.accuracyScore | number:'1.0-0' }} %</h2>
                <p class="muted-text">{{ biasText(stats) }}</p>
                <div class="metrics-row" *ngIf="statsSummary as ss">
                  <span>{{ text.deviation }}: <b>{{ fmt(ss.deviation) }}</b></span>
                  <span>{{ text.hitRate }}: <b>{{ fmtHitRate(ss.hitRate) }}</b></span>
                </div>
                <div class="buckets" role="img" [attr.aria-label]="text.buckets">
                  <div *ngFor="let count of stats.buckets; let i = index" class="bucket" [class.low]="i < 3" [class.high]="i > 3">
                    <i [style.height.px]="Math.max(4, count * 16)"></i>
                    <small>{{ bucketLabel(i) }}</small>
                    <b>{{ count }}</b>
                  </div>
                </div>
                <div class="bucket-legend">
                  <span class="low">{{ text.tooOptimistic }}</span>
                  <span class="high">{{ text.tooPessimistic }}</span>
                </div>
              </section>

              <section class="card chart-card" *ngIf="scatterChart as sc">
                <h2>{{ text.scatter }}</h2>
                <p class="muted-text">{{ text.scatterHint }}</p>
                <svg class="trend-svg" [attr.viewBox]="'0 0 ' + chart.w + ' ' + chart.h" role="img" [attr.aria-label]="text.scatter">
                  <g class="grid-lines">
                    <line *ngFor="let tk of sc.yTicks" [attr.x1]="chart.left" [attr.x2]="chart.w - chart.right" [attr.y1]="tk.y" [attr.y2]="tk.y" />
                    <line *ngFor="let tk of sc.xTicks" [attr.y1]="chart.top" [attr.y2]="chart.h - chart.bottom" [attr.x1]="tk.x" [attr.x2]="tk.x" />
                  </g>
                  <line class="diag-line" [attr.x1]="sc.diagonal.x1" [attr.y1]="sc.diagonal.y1" [attr.x2]="sc.diagonal.x2" [attr.y2]="sc.diagonal.y2" />
                  <text *ngFor="let tk of sc.yTicks" class="axis-tick" text-anchor="end" [attr.x]="chart.left - 5" [attr.y]="tk.y + 3">{{ tk.label }}</text>
                  <text *ngFor="let tk of sc.xTicks" class="axis-tick" text-anchor="middle" [attr.x]="tk.x" [attr.y]="chart.h - chart.bottom + 12">{{ tk.label }}</text>
                  <text class="axis-tick" text-anchor="middle" [attr.x]="chart.w / 2" [attr.y]="chart.h - 2">{{ text.estimateAxis }}</text>
                  <text class="axis-tick" text-anchor="middle" transform="rotate(-90)" [attr.x]="-chart.h / 2 + 8" y="9">{{ text.resultAxis }}</text>
                  <circle *ngFor="let d of sc.dots" class="trend-dot" [attr.cx]="d.x" [attr.cy]="d.y" [attr.r]="d.r" fill="var(--accent)"><title>{{ d.label }}</title></circle>
                </svg>
              </section>

              <section class="card list-card" *ngIf="recentPairs.length">
                <h2>{{ text.recent }}</h2>
                <div *ngFor="let pair of recentPairs" class="recent-row">
                  <span>{{ pair.entry.subject }} · {{ pair.entry.title || text[pair.entry.category] }}</span>
                  <b class="mini-badge">{{ fmtShort(pair.estimate) }}</b>
                  <span class="arrow">→</span>
                  <b class="mini-badge" [style.color]="badgeColor(pair.actual)">{{ fmtShort(pair.actual) }}</b>
                </div>
              </section>
            </div>
          </div>
        </ng-container>
      </ng-template>

      <!-- ADD / EDIT GRADE DIALOG -->
      <div *ngIf="editor as form" class="dialog-scrim" (click)="closeEditors()">
        <form class="dialog card" role="dialog" aria-modal="true" (click)="$event.stopPropagation()" (ngSubmit)="saveGrade()">
          <h2>{{ form.original ? text.edit : text.addGrade }}</h2>
          <p *ngIf="invalid" class="form-error" role="alert">{{ text.invalid }}</p>
          <div class="form-grid">
            <label>
              {{ text.subject }}
              <input name="gSubject" required maxlength="48" list="schulpult-subjects" [(ngModel)]="form.subject" [placeholder]="text.subjectCodeHint" />
              <datalist id="schulpult-subjects">
                <option *ngFor="let s of knownSubjectCodes" [value]="s"></option>
              </datalist>
            </label>
            <label>
              {{ text.date }}
              <input name="gDate" required type="date" [(ngModel)]="form.date" />
            </label>
          </div>
          <label>
            {{ text.entryTitle }}
            <input name="gTitle" maxlength="250" [(ngModel)]="form.title" />
          </label>
          <label>
            {{ text.category }}
            <select name="gCategory" [(ngModel)]="form.category">
              <option *ngFor="let c of categories" [ngValue]="c">{{ text[c] }}</option>
            </select>
          </label>
          <div>
            <span class="field-label">{{ text.result }}</span>
            <div class="goal-pills wide">
              <button
                *ngFor="let g of [1,2,3,4,5]"
                type="button"
                class="goal-pill"
                [class.on]="form.actualGrade === g"
                [style.--gc]="badgeColor(g)"
                (click)="form.actualGrade = form.actualGrade === g ? null : g"
              >{{ g }}</button>
            </div>
          </div>
          <label>
            {{ text.percent }}
            <input name="gPercent" type="number" min="0" max="100" step="any" [(ngModel)]="form.actualPercent" />
            <small *ngIf="derivedFromPercent(form.subject, form.actualPercent) as dg" [style.color]="badgeColor(dg)">{{ text.derivedHint(fmt(dg)) }}</small>
          </label>
          <div class="form-grid">
            <label>
              {{ text.estimateGrade }}
              <input name="gEstGrade" type="number" min="1" max="5" step="0.25" [(ngModel)]="form.estimateGrade" />
            </label>
            <label>
              {{ text.estimatePercent }}
              <input name="gEstPercent" type="number" min="0" max="100" step="any" [(ngModel)]="form.estimatePercent" />
            </label>
          </div>
          <label>
            {{ text.note }}
            <textarea name="gNote" rows="2" maxlength="12000" [(ngModel)]="form.note"></textarea>
          </label>
          <div class="dialog-actions">
            <button type="button" class="secondary-pill" (click)="closeEditors()">{{ text.cancel }}</button>
            <button type="submit" class="primary-pill">{{ text.save }}</button>
          </div>
        </form>
      </div>

      <!-- CONFIG WEIGHTS & THRESHOLDS DIALOG -->
      <div *ngIf="configWeights as w" class="dialog-scrim" (click)="closeEditors()">
        <form class="dialog card" role="dialog" aria-modal="true" (click)="$event.stopPropagation()" (ngSubmit)="saveConfig()">
          <h2>{{ text.weightsTitle }}</h2>
          <p *ngIf="invalid" class="form-error" role="alert">{{ text.invalid }}</p>
          <label>
            {{ text.subject }}
            <select name="cfgSubject" [ngModel]="configSubject" (ngModelChange)="openConfig($event)">
              <option value="">{{ text.defaultScope }}</option>
              <option *ngFor="let s of subjects" [value]="s">{{ subjectTitle(s) }}</option>
            </select>
          </label>
          <div class="form-grid">
            <label *ngFor="let i of [0,1,2,3]">
              {{ text.minimum(i + 1) }}
              <input type="number" min="0" max="100" step="any" [name]="'gk' + i" [(ngModel)]="configKey[i]" />
            </label>
          </div>
          <div class="form-grid">
            <label *ngFor="let c of categories">
              {{ text[c] }} (%)
              <input type="number" min="0" max="100" step="any" [name]="'cw' + c" [(ngModel)]="w[c]" />
            </label>
          </div>
          <div class="dialog-actions">
            <button type="button" class="secondary-pill" (click)="closeEditors()">{{ text.cancel }}</button>
            <button type="submit" class="primary-pill">{{ text.save }}</button>
          </div>
        </form>
      </div>
    </div>
  `,
  styles: `
    :host { display: block; color: var(--ink); }
    * { box-sizing: border-box; }
    .grades-page { max-width: 1280px; margin: 0 auto; }
    .header-actions { display: flex; align-items: center; gap: 8px; flex-wrap: wrap; }
    .back-pill { display: inline-flex; align-items: center; gap: 4px; margin-bottom: 8px; padding: 6px 12px 6px 8px; border: 1px solid var(--line); border-radius: var(--r-control); background: var(--panel); color: var(--accent); font-size: 0.8125rem; font-weight: var(--w-strong); cursor: pointer; }
    .back-pill:hover { background: var(--soft); }
    .primary-pill { display: inline-flex; align-items: center; gap: 6px; padding: 10px 18px; border: 0; border-radius: var(--r-control); background: var(--accent); color: var(--on-accent); font-size: 0.875rem; font-weight: var(--w-strong); cursor: pointer; white-space: nowrap; }
    .primary-pill:hover { filter: brightness(0.94); }
    .secondary-pill { display: inline-flex; align-items: center; gap: 6px; padding: 10px 18px; border: 1px solid var(--line); border-radius: var(--r-control); background: var(--panel); color: var(--ink); font-size: 0.875rem; font-weight: 600; cursor: pointer; }
    .secondary-pill:hover { background: var(--soft); }
    .icon-pill { display: grid; place-items: center; width: 42px; height: 42px; border: 1px solid var(--line); border-radius: var(--r-control); background: var(--panel); color: var(--ink); cursor: pointer; }
    .icon-pill:hover { background: var(--soft); }
    .text-btn { border: 0; background: none; color: var(--accent); font-weight: var(--w-strong); cursor: pointer; padding: 4px 8px; }
    .undo-bar { display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 10px 16px; margin-bottom: 14px; background: var(--accent-soft); border: 1px solid color-mix(in srgb, var(--accent) 30%, var(--line)); border-radius: var(--r-control); font-size: 0.875rem; }

    .tabs-bar { display: flex; gap: 8px; margin-bottom: 18px; overflow-x: auto; padding-bottom: 2px; }
    .tabs-bar button { display: inline-flex; align-items: center; gap: 6px; padding: 0 14px; border: 1px solid var(--line); border-radius: var(--r-control); background: var(--panel); color: var(--muted); font-size: 0.8125rem; font-weight: 600; cursor: pointer; white-space: nowrap; }
    .tabs-bar button b { min-width: 20px; padding: 1px 6px; border-radius: var(--r-control); background: var(--soft); color: var(--ink); font-size: 0.8125rem; text-align: center; }
    .tabs-bar button.on { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
    .tabs-bar button.on b { background: color-mix(in srgb, var(--on-accent) 8%, transparent); color: inherit; }

    .card { background: var(--panel); border: 1px solid var(--line); border-radius: var(--r-card); padding: 20px; }
    .card h2 { margin: 0 0 12px; font-size: 1.125rem; font-weight: var(--w-strong); }
    .subject-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 300px), 1fr)); gap: 14px; align-items: stretch; }
    .subject-card { display: flex; flex-direction: column; justify-content: space-between; height: 100%; gap: 12px; text-align: left; color: inherit; cursor: pointer; transition: border-color 0.15s, background 0.15s; padding: 16px 18px; }
    .subject-card:hover { border-color: color-mix(in srgb, var(--accent) 45%, var(--line)); background: color-mix(in srgb, var(--soft) 45%, var(--panel)); }
    .subject-head { display: flex; align-items: center; gap: 14px; width: 100%; }
    .subject-title-wrap { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 3px; }
    .subject-title-wrap strong { font-size: 1rem; font-weight: var(--w-strong); line-height: 1.2; overflow: hidden; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; }
    .subject-title-wrap small { font-size: 0.8125rem; color: var(--muted); }
    .rounded-col { display: flex; flex-direction: column; align-items: flex-end; flex: none; }
    .rounded-col b { font-size: 1.375rem; font-weight: var(--w-strong); line-height: 1; font-variant-numeric: tabular-nums; }
    .rounded-col span { font-size: 0.8125rem; color: var(--tertiary); margin-top: 2px; }

    .grade-badge {
      display: grid; place-items: center; flex: none; width: 56px; height: 56px;
      border-radius: var(--r-control); font-size: 1rem; font-weight: var(--w-strong); font-variant-numeric: tabular-nums;
      color: var(--gc, var(--tertiary));
      background: color-mix(in srgb, var(--gc, var(--tertiary)) 6%, var(--bg));
      border: 1.5px solid color-mix(in srgb, var(--gc, var(--tertiary)) 42%, transparent);
    }
    .grade-badge.large { width: 68px; height: 68px; border-radius: var(--r-card); font-size: 1.375rem; }

    .cat-pills { display: flex; flex-wrap: wrap; gap: 6px; }
    .cat-pill { display: inline-flex; align-items: center; gap: 6px; padding: 4px 10px; border-radius: var(--r-control); background: var(--soft); color: var(--muted); font-size: 0.8125rem; }
    .cat-pill i { width: 8px; height: 8px; border-radius: 50%; flex: none; }
    .cat-pill b { color: var(--ink); font-variant-numeric: tabular-nums; }

    .detail-grid { display: grid; gap: 16px; align-items: start; }
    .detail-col { display: flex; flex-direction: column; gap: 16px; min-width: 0; }
    @media (min-width: 960px) { .detail-grid { grid-template-columns: minmax(0, 1.1fr) minmax(0, 1fr); } }

    .hero-main { display: flex; align-items: center; gap: 18px; }
    .hero-meta { display: flex; flex-direction: column; gap: 6px; min-width: 0; flex: 1; }
    .hero-label { font-size: 0.8125rem; font-weight: var(--w-strong); letter-spacing: 0.06em; text-transform: uppercase; color: var(--muted); }
    .hero-rounded { font-size: 1.25rem; font-weight: var(--w-strong); }
    .mini-stats { display: grid; grid-template-columns: repeat(3, 1fr); gap: 8px; margin-top: 16px; padding-top: 14px; border-top: 1px solid var(--line); }
    .mini-stats small { display: block; font-size: 0.8125rem; color: var(--muted); }
    .mini-stats strong { font-size: 1.25rem; font-weight: var(--w-strong); font-variant-numeric: tabular-nums; }

    .chart-card p.muted-text { margin: -4px 0 12px; font-size: 0.8125rem; color: var(--muted); }
    .trend-svg { display: block; width: 100%; max-width: 520px; height: auto; margin-top: 4px; }
    .grid-lines line { stroke: var(--line); stroke-width: 1; stroke-dasharray: 4 4; }
    .trend-line { fill: none; stroke: var(--accent); stroke-width: 2.5; stroke-linecap: round; stroke-linejoin: round; }
    .diag-line { stroke: var(--muted); stroke-width: 1.5; stroke-dasharray: 5 5; }
    .trend-dot { stroke: var(--panel); stroke-width: 2.5; }
    .axis-tick { font-size: 0.8125rem; fill: var(--muted); font-variant-numeric: tabular-nums; }
    .empty-inline { color: var(--muted); font-size: 0.875rem; padding: 14px 0 4px; margin: 0; }

    .field-label { display: flex; flex-direction: column; gap: 6px; font-size: 0.8125rem; font-weight: 600; color: var(--muted); margin-bottom: 8px; }
    .field-label select, .target-card select {
      font: inherit; font-size: 0.875rem; color: var(--ink); background: var(--panel);
      border: 1px solid var(--line); border-radius: var(--r-control); padding: 11px 13px; outline: none; width: 100%;
    }
    .field-label select:focus, .target-card select:focus {
      border-color: var(--accent); box-shadow: 0 0 0 3px color-mix(in srgb, var(--accent) 22%, transparent);
    }
    .goal-pills { display: grid; grid-template-columns: repeat(5, 1fr); gap: 8px; }
    .goal-pill { height: 46px; border: 1.5px solid var(--line); border-radius: var(--r-control); background: var(--soft); color: var(--gc, var(--ink)); font-size: 1.125rem; font-weight: var(--w-strong); cursor: pointer; }
    .goal-pill.on { background: var(--gc, var(--accent)); border-color: var(--gc, var(--accent)); color: var(--bg); }
    .target-result { margin-top: 12px; padding: 12px 14px; border-radius: var(--r-control); font-size: 0.875rem; font-weight: 600; background: var(--accent-soft); color: var(--accent); }
    .target-result[data-state="safe"] { background: color-mix(in srgb, var(--success) 6%, var(--bg)); color: var(--success); }
    .target-result[data-state="unreachable"] { background: color-mix(in srgb, var(--k-cancelled) 6%, var(--bg)); color: var(--k-cancelled); }

    .list-card { padding: 18px 20px; }
    .entry-list { display: flex; flex-direction: column; }
    .entry-row { display: flex; align-items: flex-start; gap: 14px; padding: 14px 0; border-top: 1px solid var(--line); }
    .entry-row:first-child { border-top: 0; padding-top: 4px; }
    .entry-row:last-child { padding-bottom: 2px; }
    .entry-body { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 4px; }
    .entry-body strong { font-size: 0.9375rem; font-weight: var(--w-strong); overflow-wrap: anywhere; }
    .entry-meta { display: flex; flex-wrap: wrap; gap: 4px; font-size: 0.8125rem; color: var(--muted); }
    .est-pill { display: inline-block; align-self: flex-start; padding: 2px 9px; border-radius: var(--r-control); background: var(--soft); font-size: 0.8125rem; font-weight: var(--w-strong); color: var(--ink); font-variant-numeric: tabular-nums; }
    .entry-note { margin: 4px 0 0; font-size: 0.8125rem; color: var(--muted); white-space: pre-wrap; overflow-wrap: anywhere; }
    .entry-actions { display: flex; gap: 4px; flex: none; }
    .mini-icon { display: grid; place-items: center; width: 34px; height: 34px; border: 1px solid transparent; border-radius: 50%; background: transparent; color: var(--muted); cursor: pointer; }
    .mini-icon:hover { background: var(--soft); color: var(--ink); }
    .mini-icon.danger:hover { color: var(--k-cancelled); background: color-mix(in srgb, var(--k-cancelled) 6%, var(--bg)); }

    .filter-chips { display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 14px; }
    .chip { padding: 7px 14px; border: 1px solid var(--line); border-radius: var(--r-control); background: var(--panel); color: var(--muted); font-size: 0.8125rem; font-weight: 600; cursor: pointer; }
    .chip.on { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }

    .metrics-row { display: flex; flex-wrap: wrap; gap: 14px; margin-bottom: 14px; font-size: 0.875rem; }
    .buckets { display: grid; grid-template-columns: repeat(7, 1fr); gap: 8px; align-items: end; padding-top: 8px; }
    .bucket { display: flex; flex-direction: column; align-items: center; gap: 4px; font-size: 0.8125rem; }
    .bucket i { display: block; width: 100%; max-width: 28px; border-radius: var(--r-control) var(--r-control) 2px 2px; background: var(--tertiary); }
    .bucket.low i { background: var(--k-roomChange); }
    .bucket.high i { background: var(--accent); }
    .bucket-legend { display: flex; justify-content: space-between; margin-top: 8px; font-size: 0.8125rem; }
    .bucket-legend .low { color: var(--k-roomChange); }
    .bucket-legend .high { color: var(--accent); }
    .recent-row { display: flex; align-items: center; gap: 8px; padding: 8px 0; border-top: 1px solid var(--line); font-size: 0.875rem; }
    .recent-row:first-of-type { border-top: 0; }
    .recent-row span:first-child { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .mini-badge { padding: 2px 8px; border-radius: var(--r-control); background: var(--soft); font-size: 0.8125rem; font-variant-numeric: tabular-nums; }
    .arrow { color: var(--tertiary); }

    .empty-card { display: flex; flex-direction: column; align-items: center; text-align: center; gap: 10px; padding: 44px 24px; }
    .empty-icon { width: 64px; height: 64px; border-radius: var(--r-card); display: grid; place-items: center; background: var(--accent-soft); color: var(--accent); }
    .empty-card p { margin: 0 0 8px; color: var(--muted); max-width: 420px; line-height: 1.5; }

    .dialog-scrim { position: fixed; inset: 0; z-index: 45; display: flex; align-items: flex-end; justify-content: center; background: rgb(0 0 0 / 0.55); }
    .dialog { width: min(560px, 100%); max-height: 90vh; overflow: auto; border-radius: var(--r-card) var(--r-card) 0 0; padding: 24px 22px calc(24px + env(safe-area-inset-bottom)); display: flex; flex-direction: column; gap: 12px; }
    .dialog h2 { margin: 0; font-size: 1.25rem; font-weight: var(--w-strong); }
    .dialog label { display: flex; flex-direction: column; gap: 5px; font-size: 0.8125rem; font-weight: 600; color: var(--muted); }
    .dialog input, .dialog select, .dialog textarea { font: inherit; color: var(--ink); background: var(--panel); border: 1px solid var(--line); border-radius: var(--r-control); padding: 11px 13px; outline: none; width: 100%; }
    .dialog input:focus, .dialog select:focus, .dialog textarea:focus { border-color: var(--accent); box-shadow: 0 0 0 3px color-mix(in srgb, var(--accent) 22%, transparent); }
    .form-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
    .form-error { margin: 0; padding: 10px 14px; border-radius: var(--r-control); background: color-mix(in srgb, var(--k-cancelled) 6%, var(--bg)); color: var(--k-cancelled); font-size: 0.8125rem; }
    .dialog-actions { display: flex; justify-content: flex-end; gap: 8px; margin-top: 6px; }
    @media (min-width: 840px) {
      .dialog-scrim { align-items: center; }
      .dialog { border-radius: var(--r-card); padding: 26px; }
    }
    @media (max-width: 520px) {
      .primary-pill span { display: inline; }
      .form-grid { grid-template-columns: 1fr; }
    }
  `,
})
export class GradesView implements OnChanges {
  @Input({ required: true }) workspace!: PersonalWorkspace;
  @Input({ required: true }) language!: "de" | "en";
  @Input() subjectsHint: { name: string; longName?: string }[] = [];
  @Input() revision = 0;
  @Output() readonly changed = new EventEmitter<void>();

  readonly Math = Math;
  readonly categories = gradeCategories;
  readonly chart = CHART;
  readonly chartW = 360;
  readonly chartH = 190;

  tab: "overview" | "entries" | "stats" = "overview";
  selectedSubject = "";
  entryFilter = "";
  targetCategory: GradeCategory = "test";
  targetValue = 2;
  invalid = false;
  undoFn?: () => void;

  editor?: {
    original?: Grade;
    subject: string;
    title: string;
    date: string;
    category: GradeCategory;
    actualGrade: number | null;
    actualPercent: number | null;
    estimateGrade: number | null;
    estimatePercent: number | null;
    note: string;
  };
  configSubject = "";
  configKey: number[] = [];
  configWeights?: GradeWeights;

  @HostListener("document:keydown.escape")
  onEscape(): void {
    if (this.editor || this.configWeights) this.closeEditors();
  }

  ngOnChanges(changes: SimpleChanges): void {
    if (changes["workspace"]) {
      this.selectedSubject = "";
      this.entryFilter = "";
      this.editor = undefined;
      this.configWeights = undefined;
      this.undoFn = undefined;
      this.invalid = false;
    }
  }

  get text() {
    return labels[this.language];
  }
  get grades(): Grade[] {
    return [...this.workspace.grades()].sort((a, b) => b.date.localeCompare(a.date));
  }
  get gradedCount(): number {
    return this.grades.filter((g) => this.resultOf(g) !== undefined).length;
  }
  get subjects(): string[] {
    return [...new Set(this.grades.map((g) => g.subject))].sort((a, b) => a.localeCompare(b, this.language));
  }
  get knownSubjectCodes(): string[] {
    const all = new Set([...this.subjects, ...this.subjectsHint.map((s) => s.name.trim().toUpperCase()).filter(Boolean)]);
    return [...all].sort((a, b) => a.localeCompare(b, this.language));
  }
  subjectTitle(code: string): string {
    const fromGrade = this.grades.find((g) => g.subject === code && g.subjectLongName)?.subjectLongName;
    if (fromGrade) return fromGrade;
    const fromPlan = this.subjectsHint.find((s) => s.name.trim().toUpperCase() === code && s.longName)?.longName;
    return fromPlan || code;
  }
  get subjectAverages() {
    return this.subjects
      .map((subject) => {
        const stats = subjectGrades(this.workspace, subject);
        const entries = this.grades.filter((g) => g.subject === subject);
        const graded = entries.filter((g) => this.resultOf(g) !== undefined).length;
        return { subject, ...stats, gradedCount: graded, pendingCount: entries.length - graded };
      })
      .sort((a, b) => this.subjectTitle(a.subject).localeCompare(this.subjectTitle(b.subject), this.language));
  }
  get overall(): number | null {
    const avgs = this.subjectAverages.flatMap((row) => (row.average === null ? [] : [row.average]));
    return avgs.length ? avgs.reduce((acc, v) => acc + v, 0) / avgs.length : null;
  }
  get subtitle(): string {
    return this.overall !== null
      ? `${this.text.overall} ${this.fmt(this.overall)} · ${this.text.count(this.gradedCount)}`
      : this.text.count(this.gradedCount);
  }
  get selectedSubjectStats() {
    return this.subjectAverages.find((r) => r.subject === this.selectedSubject) ?? null;
  }
  get selectedSubjectEntries(): Grade[] {
    return this.grades.filter((g) => g.subject === this.selectedSubject);
  }
  get subjectMinMax(): { best: number; worst: number } | null {
    const values = this.selectedSubjectEntries
      .map((g) => this.resultOf(g))
      .filter((v): v is number => v !== undefined);
    if (!values.length) return null;
    return { best: Math.min(...values), worst: Math.max(...values) };
  }
  get filteredEntries(): Grade[] {
    return this.entryFilter ? this.grades.filter((g) => g.subject === this.entryFilter) : this.grades;
  }
  get subjectTrend() {
    const results = this.selectedSubjectEntries
      .flatMap((entry) => {
        const grade = entry.status === "skipped" ? undefined : this.resultOf(entry);
        const ms = new Date(entry.date).getTime();
        return grade === undefined || Number.isNaN(ms) ? [] : [{ entry, grade, ms }];
      })
      .sort((a, b) => a.ms - b.ms);
    if (results.length < 2) return null;
    const left = 34;
    const right = 16;
    const top = 12;
    const bottom = 28;
    const w = this.chartW - left - right;
    const h = this.chartH - top - bottom;
    const first = results[0].ms;
    const span = Math.max(86_400_000, results[results.length - 1].ms - first);
    const px = (ms: number) => left + ((ms - first) / span) * w;
    const py = (g: number) => top + ((g - 0.6) / 4.8) * h;
    const dots = results.map(({ entry, grade, ms }) => ({
      x: px(ms),
      y: py(grade),
      color: gradeColor(grade),
      label: `${entry.title || this.text[entry.category]} · ${this.fmt(grade)}`,
    }));
    const line = dots.map((d) => `${d.x.toFixed(1)},${d.y.toFixed(1)}`).join(" ");
    const baseY = top + h;
    const area = `M ${dots[0].x.toFixed(1)} ${baseY} L ${dots.map((d) => `${d.x.toFixed(1)} ${d.y.toFixed(1)}`).join(" L ")} L ${dots[dots.length - 1].x.toFixed(1)} ${baseY} Z`;
    const labelIndices =
      results.length <= 5
        ? results.map((_, idx) => idx)
        : [0, Math.floor((results.length - 1) / 2), results.length - 1];
    const fmtShortDate = (iso: string) => {
      const parsed = new Date(iso);
      return Number.isNaN(parsed.getTime())
        ? "–"
        : new Intl.DateTimeFormat(this.language, { day: "2-digit", month: "2-digit" }).format(parsed);
    };
    const xLabels = labelIndices.map((idx, pos) => ({
      x: dots[idx].x,
      anchor: pos === 0 ? "start" : pos === labelIndices.length - 1 ? "end" : "middle",
      label: fmtShortDate(results[idx].entry.date),
    }));
    return {
      dots,
      line,
      area,
      xLabels,
      ticks: [1, 2, 3, 4, 5].map((g) => ({ label: g, y: py(g) })),
      from: results[0].entry.date,
      to: results[results.length - 1].entry.date,
    };
  }
  get overallTrend() {
    return gradeTrend(this.workspace);
  }
  get scatterChart() {
    return gradeScatter(this.workspace);
  }
  get assessment() {
    const stats = selfAssessment(this.workspace);
    return stats.count ? stats : null;
  }
  get statsSummary() {
    return assessmentStatistics(this.workspace);
  }
  get recentPairs() {
    return recentComparisons(this.workspace);
  }
  get categoryRows() {
    return categoryAverages(this.workspace);
  }
  get targetResult() {
    return this.selectedSubject
      ? requiredGrade(this.workspace, this.selectedSubject, this.targetValue, this.targetCategory)
      : null;
  }

  openSubject(subject: string): void {
    this.selectedSubject = subject;
    this.targetValue = this.workspace.target(subject) ?? 2;
  }
  setTarget(subject: string, value: number): void {
    this.targetValue = value;
    this.workspace.setTarget(subject, value);
    this.changed.emit();
  }
  badgeColor(grade: number | null | undefined): string {
    return gradeColor(grade);
  }
  resultOf(grade: Grade): number | undefined {
    return gradeValue(this.workspace, grade);
  }
  rounded(value: number | null): number | null {
    return roundedGrade(value);
  }
  derivedFromPercent(subject: string, percent: number | null): number | null {
    if (percent === null || !Number.isFinite(percent) || percent < 0 || percent > 100) return null;
    const key = this.workspace.gradeKey(subject.trim().toUpperCase());
    if (percent >= key[0]) return 1;
    if (percent >= key[1]) return 2;
    if (percent >= key[2]) return 3;
    if (percent >= key[3]) return 4;
    return 5;
  }
  fmt(value: number): string {
    return new Intl.NumberFormat(this.language, { minimumFractionDigits: 2, maximumFractionDigits: 2 }).format(value);
  }
  fmtShort(value: number): string {
    return new Intl.NumberFormat(this.language, { minimumFractionDigits: 0, maximumFractionDigits: 2 }).format(value);
  }
  fmtPercent(value: number): string {
    return new Intl.NumberFormat(this.language, { maximumFractionDigits: 1 }).format(value);
  }
  fmtHitRate(value: number): string {
    return new Intl.NumberFormat(this.language, { style: "percent", maximumFractionDigits: 0 }).format(value);
  }
  formatDate(date: string): string {
    const parsed = new Date(date);
    return Number.isNaN(parsed.getTime()) ? "–" : new Intl.DateTimeFormat(this.language, { dateStyle: "medium" }).format(parsed);
  }
  bucketLabel(index: number): string {
    const v = index - 3;
    return v === 0 ? "0" : `${v > 0 ? "+" : "−"}${Math.abs(v)}${Math.abs(v) === 3 ? "+" : ""}`;
  }
  biasText(stats: { bias: "spotOn" | "pessimistic" | "optimistic"; meanError: number }): string {
    if (stats.bias === "spotOn") return this.text.spotOn;
    const v = new Intl.NumberFormat(this.language, { maximumFractionDigits: 1 }).format(Math.abs(stats.meanError));
    return stats.bias === "pessimistic" ? this.text.pessimistic(v) : this.text.optimistic(v);
  }

  openGradeEditor(original?: Grade, prefillSubject = ""): void {
    this.invalid = false;
    this.configWeights = undefined;
    this.editor = {
      original,
      subject: original?.subject ?? prefillSubject,
      title: original?.title ?? "",
      date: original?.date.slice(0, 10) ?? todayIso(),
      category: original?.category ?? "test",
      actualGrade: original?.actualGrade ?? null,
      actualPercent: original?.actualPercent ?? null,
      estimateGrade: original?.estimateGrade ?? null,
      estimatePercent: original?.estimatePercent ?? null,
      note: original?.note ?? "",
    };
  }
  openConfig(subject: string): void {
    this.editor = undefined;
    this.invalid = false;
    this.configSubject = subject;
    this.configKey = [...this.workspace.gradeKey(subject)];
    this.configWeights = this.workspace.weights(subject);
  }
  closeEditors(): void {
    this.editor = undefined;
    this.configWeights = undefined;
    this.invalid = false;
  }
  saveGrade(): void {
    const form = this.editor;
    const inRange = (value: number | null, min: number, max: number) =>
      value === null || (Number.isFinite(value) && value >= min && value <= max);
    if (
      !form?.subject.trim() ||
      !form.date ||
      !inRange(form.actualGrade, 1, 5) ||
      !inRange(form.estimateGrade, 1, 5) ||
      !inRange(form.actualPercent, 0, 100) ||
      !inRange(form.estimatePercent, 0, 100) ||
      [form.actualGrade, form.actualPercent, form.estimateGrade, form.estimatePercent].every((v) => v === null)
    ) {
      this.invalid = true;
      return;
    }
    const existing = form.original;
    const code = form.subject.trim().toUpperCase();
    const date = existing?.date.startsWith(form.date) ? existing.date : `${form.date}T00:00:00.000`;
    this.workspace.saveGrade({
      ...existing,
      id: existing?.id ?? crypto.randomUUID(),
      subject: code,
      subjectLongName: existing?.subjectLongName || this.subjectsHint.find((s) => s.name.toUpperCase() === code)?.longName || "",
      title: form.title.trim(),
      category: form.category,
      date,
      status: form.actualGrade !== null || form.actualPercent !== null ? "done" : "awaitingResult",
      source: existing?.source ?? "manual",
      examId: existing?.examId ?? null,
      lastResultPromptDate: existing?.lastResultPromptDate ?? null,
      note: form.note.trim(),
      actualGrade: form.actualGrade,
      actualPercent: form.actualPercent,
      estimateGrade: form.estimateGrade,
      estimatePercent: form.estimatePercent,
    });
    this.editor = undefined;
    this.invalid = false;
    this.changed.emit();
  }
  saveConfig(): void {
    const w = this.configWeights;
    if (!w || Object.values(w).some((v) => !Number.isFinite(v) || v < 0 || v > 100)) {
      this.invalid = true;
      return;
    }
    try {
      this.workspace.saveGradeKey(this.configKey, this.configSubject);
    } catch {
      this.invalid = true;
      return;
    }
    this.workspace.saveWeights(w, this.configSubject);
    this.configWeights = undefined;
    this.invalid = false;
    this.changed.emit();
  }
  removeGrade(grade: Grade): void {
    this.workspace.removeGrade(grade.id);
    this.undoFn = () => this.workspace.saveGrade(grade);
    if (this.selectedSubject && !this.selectedSubjectEntries.length) this.selectedSubject = "";
    this.changed.emit();
  }
  restore(): void {
    this.undoFn?.();
    this.undoFn = undefined;
    this.changed.emit();
  }
  exportCsv(): void {
    const cell = (value: unknown) =>
      `"${String(value ?? "")
        .replace(/^\s*[=+\-@\t\r]/u, (m) => `'${m}`)
        .replaceAll('"', '""')}"`;
    const rows = [
      [this.text.date, this.text.subject, this.text.category, this.text.entryTitle, this.text.gradeWord, this.text.percent, this.text.note],
      ...this.grades.map((g) => [g.date, g.subject, this.text[g.category], g.title, g.actualGrade, g.actualPercent, g.note]),
    ];
    const url = URL.createObjectURL(
      new Blob(["\ufeff", rows.map((r) => r.map(cell).join(";")).join("\r\n")], { type: "text/csv;charset=utf-8" }),
    );
    const link = document.createElement("a");
    link.href = url;
    link.download = "schulpult-noten.csv";
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }
}
