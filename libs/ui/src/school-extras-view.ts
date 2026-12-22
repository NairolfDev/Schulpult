import { CommonModule } from "@angular/common";
import { ChangeDetectionStrategy, Component, EventEmitter, Input, OnChanges, Output, SimpleChanges } from "@angular/core";
import { FormsModule } from "@angular/forms";
import { shiftDay, type Live, type LiveData } from "./cached-gateway";
import type { Area, UntisExtras } from "./super-resources";
import { superWords, type Lang } from "./super-words";
import type { DateRow, OfficeHour } from "./untis-extras";

const labels = {
  de: {
    klass: "Klasse",
    week: "Woche",
    previous: "Vorherige Woche",
    next: "Nächste Woche",
    noHours: "Für diese Woche sind keine Sprechstunden eingetragen.",
    room: "Raum",
    services: "Klassendienste",
    exemptions: "Befreiungen",
    asOf: "Stand",
  },
  en: {
    klass: "Class",
    week: "Week",
    previous: "Previous week",
    next: "Next week",
    noHours: "No office hours are listed for this week.",
    room: "Room",
    services: "Class duties",
    exemptions: "Exemptions",
    asOf: "Updated",
  },
};

/** Sprechstunden und Dienste, nur zum Ansehen. */
@Component({
  selector: "school-extras-view",
  standalone: true,
  // Die Datenschicht meldet Neues an die Hülle; diese Ansicht muss dann mitgeprüft werden.
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [CommonModule, FormsModule],
  styleUrl: "./parts.css",
  styles: `
    :host { display: grid; gap: 16px; }
    .week-controls { margin: 0; flex-wrap: wrap; }
    .inline-field select { min-width: 9rem; }
    .hour { display: grid; grid-template-columns: 1fr auto; gap: 4px 14px; }
    .hour time { font-weight: 600; font-variant-numeric: tabular-nums; }
    .hour a { color: var(--accent); font-size: 0.875rem; overflow-wrap: anywhere; display: inline-flex; align-items: center; min-height: 44px; }
  `,
  template: `
    <ng-container *ngIf="kind === 'officehours'; else duties">
      <div class="week-controls">
        <label class="inline-field">{{ t.klass }}
          <select [ngModel]="classId" (ngModelChange)="choose($event)"><option *ngFor="let c of classes.value?.data?.classes" [ngValue]="c.id">{{ c.name }}</option></select>
        </label>
        <div><small>{{ t.week }}</small><strong>{{ day(monday) }} – {{ day(last) }}</strong></div>
        <div class="control-buttons">
          <button type="button" class="secondary" [attr.aria-label]="t.previous" (click)="turn(-7)">‹</button>
          <button type="button" class="secondary" [attr.aria-label]="t.next" (click)="turn(7)">›</button>
        </div>
      </div>
      <section class="card edu-card">
        <ng-container *ngTemplateOutlet="note; context: { $implicit: hours }"></ng-container>
        <p *ngIf="hours.value?.data?.length === 0" class="muted">{{ t.noHours }}</p>
        <div class="edu-stack">
          <article *ngFor="let row of hours.value?.data" class="edu-row hour">
            <strong>{{ row.teacher }}</strong>
            <time>{{ row.start }}{{ row.end ? '–' + row.end : '' }}</time>
            <span class="muted">{{ weekday(row.when) }}<ng-container *ngIf="row.room">{{ row.when ? ' · ' : '' }}{{ t.room }} {{ row.room }}</ng-container></span>
            <a *ngIf="mail(row.email) as address" [href]="'mailto:' + address">{{ address }}</a>
          </article>
        </div>
      </section>
    </ng-container>
    <ng-template #duties>
      <section *ngFor="let part of parts" class="card edu-card">
        <h2>{{ part.title }}</h2>
        <ng-container *ngTemplateOutlet="note; context: { $implicit: part.live }"></ng-container>
        <div class="edu-stack">
          <article *ngFor="let row of part.live.value?.data" class="edu-row">
            <strong>{{ row.title }}</strong>
            <span class="muted">{{ day(row.from) }}{{ row.to ? ' – ' + day(row.to) : '' }}</span>
            <p *ngIf="row.text" class="muted">{{ row.text }}</p>
          </article>
        </div>
      </section>
    </ng-template>
    <ng-template #note let-live>
      <p *ngIf="live.state === 'firstLoad'" class="muted load-note" role="status">{{ words[language].loading }}</p>
      <p *ngIf="live.value && !live.value.released" class="muted load-note" role="status">{{ words[language].denied }}</p>
      <p *ngIf="live.state === 'failed'" class="alert load-note" role="alert">
        {{ live.failure === 'auth' ? words[language].needsOnline : words[language].offline }}
        <button *ngIf="online" type="button" class="text-button" (click)="live.retry()">{{ words[language].retry }}</button>
      </p>
      <p *ngIf="live.state === 'contentStale' || (live.value && !online)" class="muted load-note" role="status">
        {{ words[language].unsaved }} · {{ t.asOf }} {{ when(live.at) }}
        <button *ngIf="online" type="button" class="text-button" (click)="live.retry()">{{ words[language].retry }}</button>
      </p>
    </ng-template>
  `,
})
export class SchoolExtrasView implements OnChanges {
  @Input({ required: true }) kind: "officehours" | "services" = "officehours";
  @Input({ required: true }) data!: LiveData;
  @Input({ required: true }) extras!: UntisExtras;
  /** Montag der laufenden Woche. */
  @Input({ required: true }) thisWeek = 0;
  @Input() language: Lang = "de";
  @Input() online = false;
  /** Schlüssel der gezeigten Woche. */
  @Output() shown = new EventEmitter<string>();
  protected monday = 0;
  private chosen = 0;
  protected readonly words = superWords;

  protected get t() {
    return labels[this.language];
  }
  ngOnChanges(changed: SimpleChanges): void {
    if (changed["thisWeek"] && !this.monday) this.monday = this.thisWeek;
    if (changed["kind"] || changed["online"]) void this.load();
  }
  protected get classes(): Live<Area<{ classes: { id: number; name: string }[]; own: number }>> {
    return this.data.live("office-classes");
  }
  /** Die eigene Klasse ist vorausgewählt. */
  protected get classId(): number {
    const area = this.classes.value?.data;
    return this.chosen || area?.classes.find((c) => c.id === area.own)?.id || area?.classes[0]?.id || 0;
  }
  private get hoursKey(): string {
    return `office-hours:${this.classId}:${this.monday}`;
  }
  protected get hours(): Live<Area<OfficeHour[]>> {
    return this.data.live(this.hoursKey);
  }
  protected get last(): number {
    return shiftDay(this.monday, 4);
  }
  /** Nur Bereiche mit erkannten Zeilen; das Format ist nicht bestätigt. */
  protected get parts(): { title: string; live: Live<Area<DateRow[]>> }[] {
    return [
      { title: this.t.services, live: this.data.live<Area<DateRow[]>>("class-services") },
      { title: this.t.exemptions, live: this.data.live<Area<DateRow[]>>("class-exemptions") },
    ].filter((part) => part.live.value?.data?.length);
  }
  private async load(): Promise<void> {
    if (this.kind !== "officehours") return;
    await this.data.show(this.extras.officeClasses());
    this.shown.emit(this.hoursKey);
    if (this.classId) await this.data.show(this.extras.officeHours(this.classId, this.monday));
  }
  protected choose(id: number): void {
    this.chosen = id;
    void this.load();
  }
  protected turn(days: number): void {
    this.monday = shiftDay(this.monday, days);
    void this.load();
  }
  protected mail = (address?: string) => (address && /^[^\s@<>"?&]+@[^\s@<>"?&]+$/.test(address) ? address : "");
  private format(date: Date, options: Intl.DateTimeFormatOptions): string {
    return new Intl.DateTimeFormat(this.language === "de" ? "de-AT" : "en-GB", options).format(date);
  }
  protected day(stamp: number): string {
    return this.format(new Date(Math.floor(stamp / 10000), (Math.floor(stamp / 100) % 100) - 1, stamp % 100), { weekday: "short", day: "numeric", month: "numeric" });
  }
  /** Der Server nennt den Wochentag oder ein Datum. */
  protected weekday(when: string): string {
    const [y, m, d] = when.split("-").map(Number);
    return y && m && d ? this.format(new Date(y, m - 1, d), { weekday: "long", day: "numeric", month: "numeric" }) : when;
  }
  protected when(at?: number): string {
    return at ? this.format(new Date(at), { dateStyle: "short", timeStyle: "short" }) : "";
  }
}
