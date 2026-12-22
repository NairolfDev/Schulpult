import { CommonModule } from "@angular/common";
import { ChangeDetectionStrategy, ChangeDetectorRef, Component, EventEmitter, Input, Output, inject } from "@angular/core";
import type { LiveData } from "./cached-gateway";
import { callFailure } from "./calls";
import { oldItems, type CourseItem, type CourseSectionItems } from "./edu-course";
import type { EduCourse } from "./edu-resources";
import { ForeignHtml } from "./foreign-html";
import { SCHOOL_GATEWAY, type EduMaterial } from "./gateway";
import { opensHere } from "./super-resources";
import { failureText, superWords, type Lang } from "./super-words";

const labels = {
  de: {
    kinds: {
      assign: "Abgabe", forum: "Forum", quiz: "Test", page: "Seite", book: "Buch", glossary: "Glossar", wiki: "Wiki", choice: "Umfrage",
      feedback: "Feedback", files: "Dateien", link: "Link", text: "", web: "Nur im Browser", locked: "Gesperrt",
    },
    locked: "Diese Aktivität ist noch gesperrt.",
    section: "Dieser Abschnitt ist noch gesperrt.",
    emptySection: "Hier ist noch nichts sichtbar.",
    empty: "Dieser Kurs hat keine sichtbaren Inhalte.",
    done: "Erledigt",
    auto: "Wird automatisch abgehakt",
    noFiles: "Keine Dateien sichtbar.",
    saved: "Offline gespeichert",
    open: "Öffnen",
    save: "Offline speichern",
    remove: "Offline-Kopie entfernen",
    untitled: "Ohne Titel",
  },
  en: {
    kinds: {
      assign: "Assignment", forum: "Forum", quiz: "Quiz", page: "Page", book: "Book", glossary: "Glossary", wiki: "Wiki", choice: "Poll",
      feedback: "Feedback", files: "Files", link: "Link", text: "", web: "Browser only", locked: "Locked",
    },
    locked: "This activity is still locked.",
    section: "This section is still locked.",
    emptySection: "Nothing is visible here yet.",
    empty: "This course has no visible contents.",
    done: "Done",
    auto: "Ticked automatically",
    noFiles: "No files visible.",
    saved: "Saved offline",
    open: "Open",
    save: "Save offline",
    remove: "Remove offline copy",
    untitled: "Untitled",
  },
};

/** Sieht nach Formatierung aus, die als reiner Text verloren ginge. */
const RICH = /<(img|table|a|ul|ol|h\d|iframe|video|audio|pre)\b/i;

/** Alle Abschnitte und Aktivitäten eines Kurses in der Reihenfolge von Eduvidual. */
@Component({
  selector: "course-view",
  standalone: true,
  // Die Datenschicht meldet Neues an die Hülle; diese Ansicht muss dann mitgeprüft werden.
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [CommonModule, ForeignHtml],
  styleUrl: "./parts.css",
  styles: `
    :host { display: grid; gap: 14px; }
    summary { display: flex; align-items: center; gap: 10px; min-height: 44px; cursor: pointer; font-weight: var(--w-strong); list-style: none; }
    summary::-webkit-details-marker { display: none; }
    summary::before { content: ""; width: 9px; height: 9px; margin: 0 4px; flex: none; border: solid var(--muted); border-width: 0 2px 2px 0; rotate: -45deg; }
    details[open] > summary::before { rotate: 45deg; }
    .edu-subcard { gap: 0; padding: 6px 18px; }
    .plain { white-space: pre-wrap; overflow-wrap: anywhere; font-size: 0.875rem; line-height: 1.55; }
    .item { display: flex; align-items: flex-start; gap: 8px; }
    .item-main { flex: 1; min-width: 0; display: grid; gap: 4px; padding: 10px 0; }
    .item-open { display: flex; align-items: center; gap: 10px; width: 100%; min-height: 44px; padding: 10px 0; border: 0; background: none; text-align: left; font-weight: 600; font-size: 0.9375rem; }
    .item-open:hover .name { text-decoration: underline; text-underline-offset: 3px; }
    .name { flex: 1; min-width: 0; overflow-wrap: anywhere; }
    .arrow { color: var(--tertiary); font-size: 1.25rem; }
    .tick { display: grid; place-items: center; width: 44px; min-width: 44px; height: 44px; margin: 0 -8px 0 0; flex: none; cursor: pointer; }
    .tick input { width: 22px; height: 22px; margin: 0; accent-color: var(--accent); cursor: inherit; }
    .tick:has(:disabled) { cursor: default; }
    .edu-row { padding: 4px 0; gap: 0; }
    .extra { display: grid; gap: 8px; padding-bottom: 12px; }
    .file { display: grid; gap: 4px; }
    .file strong { font-size: 0.875rem; font-weight: 600; overflow-wrap: anywhere; }
  `,
  template: `
    <p *ngIf="error" class="alert" role="alert">{{ error }}</p>
    <p *ngIf="!sections.length" class="muted">{{ t.empty }}</p>
    <details *ngFor="let section of sections; trackBy: byId" class="edu-subcard" open>
      <summary>{{ section.title || t.untitled }}</summary>
      <p *ngIf="section.hint" class="muted">{{ section.hint === '-' ? t.section : section.hint }}</p>
      <ng-container *ngTemplateOutlet="rich; context: { html: section.html, label: section.title }"></ng-container>
      <p *ngIf="!section.items.length" class="muted">{{ t.emptySection }}</p>
      <div class="edu-stack">
        <article *ngFor="let item of section.items; trackBy: byId" class="edu-row">
          <div class="item" *ngIf="opens(item) as opens">
            <ng-container *ngIf="opens !== 'text' && opens !== 'files' && opens !== 'locked'; else still">
              <button type="button" class="item-open" (click)="open(item)">
                <span class="name">{{ item.title || t.untitled }}</span>
                <span class="status-pill">{{ t.kinds[opens] }}</span>
                <span class="arrow" aria-hidden="true">{{ opens === 'web' || opens === 'link' ? '↗' : '›' }}</span>
              </button>
            </ng-container>
            <ng-template #still>
              <div class="item-main">
                <strong *ngIf="opens !== 'text' || !item.html" class="name">{{ item.title || t.untitled }}</strong>
                <span *ngIf="opens === 'locked'"><span class="status-pill">{{ t.kinds.locked }}</span></span>
              </div>
            </ng-template>
            <label *ngIf="item.tick !== 'none'" class="tick" [title]="item.tick === 'auto' ? t.auto : t.done">
              <input
                type="checkbox"
                [attr.aria-label]="t.done + ': ' + item.title + (item.tick === 'auto' ? ' (' + t.auto + ')' : '')"
                [checked]="item.done"
                [disabled]="item.tick === 'auto' || !online || ticking.has(item.id)"
                (change)="tick(item, $any($event.target))"
              />
            </label>
          </div>
          <div class="extra" *ngIf="item.hint || item.html || item.opens === 'files' || item.opens === 'locked'">
            <p *ngIf="item.hint || item.opens === 'locked'" class="muted">{{ item.hint || t.locked }}</p>
            <ng-container *ngTemplateOutlet="rich; context: { html: item.html, label: item.title }"></ng-container>
            <ng-container *ngIf="item.opens === 'files'">
              <p *ngIf="!filesOf(item).length" class="muted">{{ t.noFiles }}</p>
              <div *ngFor="let file of filesOf(item)" class="file">
                <strong>{{ file.name }}</strong>
                <span class="muted">{{ size(file.size) }}<ng-container *ngIf="isSaved(file)"> · {{ t.saved }}</ng-container></span>
                <div class="edu-actions">
                  <button type="button" class="secondary" [disabled]="fileBusy" (click)="fileOpen.emit(file)">{{ t.open }}</button>
                  <button *ngIf="!isSaved(file)" type="button" class="secondary" [disabled]="fileBusy" (click)="fileSave.emit(file)">{{ t.save }}</button>
                  <button *ngIf="isSaved(file)" type="button" class="secondary" [disabled]="fileBusy" (click)="fileRemove.emit(file)">{{ t.remove }}</button>
                </div>
              </div>
            </ng-container>
          </div>
        </article>
      </div>
    </details>
    <ng-template #rich let-html="html" let-label="label">
      <foreign-html *ngIf="html && isRich(html); else plainText" [html]="html" [label]="label" [language]="language" [look]="look" [dark]="dark" />
      <ng-template #plainText><p *ngIf="html" class="plain">{{ plain(html) }}</p></ng-template>
    </ng-template>
  `,
})
export class CourseView {
  @Input({ required: true }) courseId = 0;
  @Input({ required: true }) course!: EduCourse;
  @Input({ required: true }) data!: LiveData;
  /** Lädt den Kurs nach einer unklaren Änderung neu. */
  @Input({ required: true }) reload!: () => void;
  @Input() language: Lang = "de";
  @Input() look?: unknown;
  @Input() dark?: unknown;
  @Input() online = false;
  @Input() functions?: string[];
  @Input() saved: ReadonlySet<string> = new Set();
  @Input() fileBusy = false;
  @Output() opened = new EventEmitter<CourseItem>();
  @Output() fileOpen = new EventEmitter<EduMaterial>();
  @Output() fileSave = new EventEmitter<EduMaterial>();
  @Output() fileRemove = new EventEmitter<EduMaterial>();
  @Input() size: (bytes: number) => string = String;
  @Input() plain: (html: string) => string = String;
  protected error = "";
  protected readonly ticking = new Set<number>();
  private readonly gateway = inject(SCHOOL_GATEWAY);
  private readonly changes = inject(ChangeDetectorRef);

  protected get t() {
    return labels[this.language];
  }
  private known?: { course: EduCourse; sections: CourseSectionItems[] };
  protected get sections(): CourseSectionItems[] {
    if (this.known?.course !== this.course) this.known = { course: this.course, sections: this.course.items ?? oldItems(this.course.sections, this.course.files) };
    return this.known!.sections;
  }
  protected byId = (_: number, row: { id: number }) => row.id;
  protected isRich = (html: string) => RICH.test(html);
  protected opens = (item: CourseItem) => opensHere(item, this.functions);
  protected isSaved = (file: EduMaterial) => this.saved.has(`${file.moduleId}:${file.index}`);
  protected filesOf = (item: CourseItem) => this.course.files.filter((file) => file.moduleId === item.id);
  protected open(item: CourseItem): void {
    this.opened.emit(item);
  }

  /** Sofort sichtbar; lehnt Eduvidual ab, springt der Haken zurück. */
  protected async tick(item: CourseItem, box: HTMLInputElement): Promise<void> {
    const done = box.checked, key = `course:${this.courseId}`, data = this.data, scope = data.scope;
    const set = (value: boolean) => {
      if (scope !== data.scope) return;
      data.update<EduCourse>(key, (course) => ({
        ...course,
        items: course.items?.map((section) => ({ ...section, items: section.items.map((other) => (other.id === item.id ? { ...other, done: value } : other)) })),
      }));
    };
    this.error = "";
    this.ticking.add(item.id);
    set(done);
    try {
      if (!this.gateway.eduSend) throw new Error("permission");
      await this.gateway.eduSend("core_completion_update_activity_completion_status_manually", { cmid: item.id, completed: done ? 1 : 0 });
    } catch (error) {
      set(!done);
      box.checked = !done;
      this.error = failureText(error, this.language);
      if (callFailure(error).kind === "uncertain") this.reload();
    } finally {
      this.ticking.delete(item.id);
      this.changes.markForCheck();
    }
  }
  protected readonly words = superWords;
}
