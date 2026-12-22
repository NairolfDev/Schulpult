import { CommonModule, DOCUMENT } from "@angular/common";
import {
  Component,
  EventEmitter,
  Input,
  OnChanges,
  Output,
  SimpleChanges,
  inject,
} from "@angular/core";
import { FormsModule } from "@angular/forms";
import { SCHOOL_GATEWAY } from "./gateway";
import type { EduDraftStore } from "./edu-drafts";

const messages = {
  de: {
    title: "Online-Text",
    loading: "Abgabe wird geladen …",
    unavailable: "Die Abgabe konnte nicht geladen werden.",
    locked:
      "Online-Text oder separate Entwürfe sind für diese Aufgabe nicht verfügbar oder die Bearbeitung ist gesperrt.",
    formatting:
      "Formatierter Text wird beim Speichern als einfacher Text übernommen.",
    text: "Dein Text",
    save: "Entwurf speichern",
    submit: "Endgültig abgeben",
    saved: "Entwurf gespeichert.",
    submitted: "Abgabe bestätigt.",
    statement: "Ich akzeptiere die Erklärung zur Abgabe.",
    statementUnavailable: "Die erforderliche Erklärung zur Abgabe konnte nicht geladen werden.",
    confirm: "Endgültige Abgabe bestätigen?",
    confirmSubmit: "Abgabe bestätigen",
    cancel: "Abbrechen",
    unsaved: "Speichere zuerst deine Änderungen.",
    denied: "Diese Aktion ist derzeit nicht erlaubt. Lade den Status erneut.",
    uncertain:
      "Das Ergebnis ist unklar. Prüfe den Status in Eduvidual, bevor du es erneut versuchst.",
    reload: "Status erneut laden",
    file: "Erste Datei hinzufügen (max. 5 MB)",
    fileUnavailable: "Datei-Upload ist nur für Aufgaben ohne vorhandene Dateien verfügbar.",
    fileSave: "Datei als Entwurf speichern",
    fileInvalid: "Wähle nicht leere Dateien bis 5 MB.",
    files: "Dateien",
    filesAdd: "Dateien hinzufügen (max. 5 MB je Datei)",
    fileReplace: "Ersetzen",
    fileRemove: "Entfernen",
    fileKeep: "Behalten",
    fileNew: "neu",
    fileRemoved: "wird entfernt",
    fileLast: "Mindestens eine Datei muss bleiben. Ersetze sie stattdessen.",
    fileTooMany: "Zu viele Dateien für diese Aufgabe.",
    filesSave: "Dateien als Entwurf speichern",
    filesDiscard: "Änderungen verwerfen",
    restored: "Lokaler Entwurf wiederhergestellt. Er ist noch nicht in Eduvidual gespeichert.",
    offline:
      "Eduvidual ist nicht erreichbar. Dein Text bleibt als Entwurf nur auf diesem Gerät und ist weder gespeichert noch abgegeben.",
    filesNone: "Noch keine Dateien abgegeben. Die Dateien werden erst nach „Endgültig abgeben“ eingereicht.",
  },
  en: {
    title: "Online text",
    loading: "Loading submission…",
    unavailable: "Could not load the submission.",
    locked:
      "Online text or separate drafts are unavailable for this assignment, or editing is locked.",
    formatting: "Formatting will be converted to plain text when you save.",
    text: "Your text",
    save: "Save draft",
    submit: "Submit for grading",
    saved: "Draft saved.",
    submitted: "Submission confirmed.",
    statement: "I accept the submission statement.",
    statementUnavailable: "The required submission statement could not be loaded.",
    confirm: "Confirm final submission?",
    confirmSubmit: "Confirm submission",
    cancel: "Cancel",
    unsaved: "Save your changes first.",
    denied: "This action is not currently allowed. Reload the status.",
    uncertain:
      "The result is uncertain. Check the status in Eduvidual before trying again.",
    reload: "Reload status",
    file: "Add the first file (max 5 MB)",
    fileUnavailable: "File upload is available only for assignments without existing files.",
    fileSave: "Save file as draft",
    fileInvalid: "Choose non-empty files up to 5 MB.",
    files: "Files",
    filesAdd: "Add files (max 5 MB each)",
    fileReplace: "Replace",
    fileRemove: "Remove",
    fileKeep: "Keep",
    fileNew: "new",
    fileRemoved: "will be removed",
    fileLast: "At least one file must remain. Replace it instead.",
    fileTooMany: "Too many files for this assignment.",
    filesSave: "Save files as draft",
    filesDiscard: "Discard changes",
    restored: "Local draft restored. It is not saved in Eduvidual yet.",
    offline:
      "Eduvidual is unreachable. Your text stays as a draft on this device only; it is neither saved nor submitted.",
    filesNone: "No files submitted yet. Files are only submitted after \"Submit for grading\".",
  },
} as const;

function object(value: unknown): Record<string, unknown> {
  return value && typeof value === "object" && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {};
}
function list(value: unknown): Record<string, unknown>[] {
  return Array.isArray(value) ? value.map(object) : [];
}
function one(value: unknown): boolean {
  return value === 1 || value === "1";
}

function plainText(document: Document, html: string): string {
  const template = document.createElement("template");
  template.innerHTML = html;
  template.content
    .querySelectorAll("script,style,template")
    .forEach((element) => element.remove());
  template.content
    .querySelectorAll("br")
    .forEach((element) => element.replaceWith("\n"));
  template.content
    .querySelectorAll("p,div,li")
    .forEach((element) => element.append("\n"));
  return (template.content.textContent ?? "").replace(/\n+$/, "");
}

/** Mount with courseId and the assignment instance id (not the course-module id). */
@Component({
  selector: "schulpult-edu-submission-editor",
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <section aria-labelledby="edu-editor-heading">
      <h3 id="edu-editor-heading">{{ t.title }}</h3>
      <p *ngIf="busy" aria-live="polite">{{ t.loading }}</p>
      <p *ngIf="notice" role="status">{{ notice }}</p>
      <p *ngIf="!busy && !loaded && !notice && !offlineDraft" role="alert">
        {{ t.unavailable }}
      </p>
      <ng-container *ngIf="offlineDraft && !loaded">
        <p role="status">{{ t.offline }}</p>
        <label
          >{{ t.text
          }}<textarea rows="8" [ngModel]="text" (ngModelChange)="onText($event)"></textarea>
        </label>
      </ng-container>
      <p *ngIf="loaded && !canEdit">{{ t.locked }}</p>
      <ng-container *ngIf="loaded && canEdit">
        <p class="muted">{{ t.formatting }}</p>
        <label
          >{{ t.text
          }}<textarea
            rows="8"
            [ngModel]="text"
            (ngModelChange)="onText($event)"
            [disabled]="busy || uncertain"
          ></textarea>
        </label>
        <div class="btn-row">
          <button
            type="button"
            class="primary"
            (click)="save()"
            [disabled]="busy || uncertain || !!selectedFile || text === savedText"
          >
            {{ t.save }}
          </button>
        </div>
      </ng-container>
      <ng-container *ngIf="loaded && gateway.eduAddFirstFile && !gateway.eduSetFiles">
        <p *ngIf="!canAddFile" class="muted">{{ t.fileUnavailable }}</p>
        <div *ngIf="canAddFile" class="file-block">
          <label>{{ t.file }} <input #fileInput type="file" (change)="selectFile($event)" [disabled]="busy || uncertain || text !== savedText" /></label>
          <div class="btn-row">
            <button type="button" class="primary" (click)="saveFile()" [disabled]="busy || uncertain || text !== savedText || !selectedFile">{{ t.fileSave }}</button>
            <button *ngIf="selectedFile" type="button" (click)="selectedFile = null; fileInput.value = ''" [disabled]="busy">{{ t.cancel }}</button>
          </div>
        </div>
      </ng-container>
      <ng-container *ngIf="loaded && gateway.eduSetFiles">
        <h4>{{ t.files }}</h4>
        <p *ngIf="!canEditFiles" class="muted">{{ t.fileUnavailable }}</p>
        <ng-container *ngIf="canEditFiles">
          <p *ngIf="!existing.length && !pending.length" class="muted">{{ t.filesNone }}</p>
          <ul class="file-list" *ngIf="existing.length || pending.length">
            <li *ngFor="let file of existing" class="file-row">
              <div class="file-meta">
                <span [style.text-decoration]="isRemoved(file.name) ? 'line-through' : 'none'">{{ file.name }} ({{ file.size }} B)</span>
                <span *ngIf="isRemoved(file.name)" class="muted"> – {{ t.fileRemoved }}</span>
              </div>
              <div class="btn-row">
                <button type="button" (click)="toggleRemove(file.name)" [disabled]="busy || uncertain">{{ isRemoved(file.name) ? t.fileKeep : t.fileRemove }}</button>
              </div>
              <label>{{ t.fileReplace }} <input type="file" (change)="replaceFile($event, file.name)" [disabled]="busy || uncertain || text !== savedText" /></label>
            </li>
            <li *ngFor="let file of pending; let i = index" class="file-row">
              <div class="file-meta">{{ file.name }} ({{ file.file.size }} B) – <b>{{ t.fileNew }}</b></div>
              <button type="button" (click)="pending.splice(i, 1)" [disabled]="busy">{{ t.cancel }}</button>
            </li>
          </ul>
          <label>{{ t.filesAdd }} <input type="file" multiple (change)="addFiles($event)" [disabled]="busy || uncertain || text !== savedText" /></label>
          <p *ngIf="filesError" class="err-msg" role="alert">{{ filesError }}</p>
          <div class="btn-row">
            <button type="button" class="primary" (click)="saveFiles()" [disabled]="busy || uncertain || text !== savedText || !filesDirty || !!filesError">{{ t.filesSave }}</button>
            <button type="button" (click)="discardFiles()" [disabled]="busy || !filesDirty">{{ t.filesDiscard }}</button>
          </div>
        </ng-container>
      </ng-container>
      <ng-container *ngIf="loaded && canSubmit">
        <p *ngIf="text !== savedText" class="muted">{{ t.unsaved }}</p>
        <p *ngIf="requiresStatement && !statementText" class="err-msg" role="alert">
          {{ t.statementUnavailable }}
        </p>
        <div *ngIf="statementText" id="edu-school-statement" class="statement-box">
          {{ statementText }}
        </div>
        <label *ngIf="statementText" class="check-label"
          ><input
            type="checkbox"
            [(ngModel)]="statement"
            aria-describedby="edu-school-statement"
            [disabled]="busy || uncertain"
          />{{ t.statement }}</label
        >
        <div class="btn-row" *ngIf="!confirming">
          <button
            type="button"
            class="primary"
            (click)="confirming = true"
            [disabled]="
              busy ||
              uncertain ||
              text !== savedText ||
              filesDirty ||
              !statementAccepted
            "
          >
            {{ t.submit }}
          </button>
        </div>
        <div *ngIf="confirming" class="confirm-box" role="group" [attr.aria-label]="t.confirm">
          <p><strong>{{ t.confirm }}</strong></p>
          <div class="btn-row">
            <button
              type="button"
              class="primary"
              (click)="submit()"
              [disabled]="
                busy ||
                uncertain ||
                text !== savedText ||
                filesDirty ||
                !statementAccepted
              "
            >
              {{ t.confirmSubmit }}
            </button>
            <button type="button" (click)="confirming = false" [disabled]="busy">
              {{ t.cancel }}
            </button>
          </div>
        </div>
      </ng-container>
      <div class="btn-row" *ngIf="!busy">
        <button
          type="button"
          (click)="load()"
          [disabled]="!uncertain && loaded && (text !== savedText || !!selectedFile || filesDirty)"
        >
          {{ t.reload }}
        </button>
      </div>
    </section>
  `,
  styles: `
    :host { display: block; margin-top: 14px; color: var(--ink); }
    * { box-sizing: border-box; }
    section { background: var(--soft); border: 1px solid var(--line); border-radius: var(--r-card); padding: 18px; display: grid; gap: 12px; }
    h3, h4, p { margin: 0; }
    h3 { font-size: 1rem; font-weight: var(--w-strong); }
    h4 { font-size: 0.875rem; font-weight: var(--w-strong); color: var(--muted); }
    .muted { color: var(--muted); font-size: 0.8125rem; }
    .err-msg { color: var(--k-cancelled); font-size: 0.8125rem; font-weight: 600; }
    label { display: grid; gap: 6px; font-size: 0.8125rem; font-weight: 600; color: var(--muted); }
    .check-label { display: flex; align-items: center; gap: 10px; color: var(--ink); font-weight: 400; cursor: pointer; }
    .check-label input { width: 18px; height: 18px; accent-color: var(--accent); margin: 0; }
    textarea, input[type="file"] { font: inherit; color: var(--ink); background: var(--panel); border: 1px solid var(--line); border-radius: var(--r-control); padding: 10px 12px; width: 100%; outline: none; }
    textarea:focus { border-color: var(--accent); box-shadow: 0 0 0 3px color-mix(in srgb, var(--accent) 22%, transparent); }
    input[type="file"]::file-selector-button {
      margin-right: 10px; padding: 6px 14px; border: 1px solid var(--line); border-radius: var(--r-control);
      background: var(--soft); color: var(--ink); font: inherit; font-size: 0.8125rem; font-weight: 600; cursor: pointer;
    }
    input[type="file"]::file-selector-button:hover { border-color: var(--accent); color: var(--accent); }
    .btn-row { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; }
    .file-block { display: grid; gap: 10px; }
    .file-list { list-style: none; margin: 0; padding: 0; display: grid; gap: 8px; }
    .file-row { background: var(--panel); border: 1px solid var(--line); border-radius: var(--r-control); padding: 12px; display: grid; gap: 8px; }
    .file-meta { font-size: 0.875rem; overflow-wrap: anywhere; }
    .statement-box { white-space: pre-line; background: var(--panel); border: 1px solid var(--line); border-radius: var(--r-control); padding: 12px 14px; font-size: 0.8125rem; color: var(--muted); }
    .confirm-box { background: var(--panel); border: 1px solid color-mix(in srgb, var(--accent) 45%, var(--line)); border-radius: var(--r-control); padding: 14px; display: grid; gap: 10px; }
    button { padding: 9px 16px; border: 1px solid var(--line); border-radius: var(--r-control); background: var(--panel); color: var(--ink); font-size: 0.8125rem; font-weight: 600; cursor: pointer; }
    button:hover:not(:disabled) { background: var(--accent-soft); border-color: var(--accent); color: var(--accent); }
    button.primary { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
    button.primary:hover:not(:disabled) { filter: brightness(0.94); background: var(--accent); color: var(--on-accent); }
    button:disabled { opacity: 0.55; cursor: default; }
  `,
})
export class EduSubmissionEditor implements OnChanges {
  @Input({ required: true }) courseId = 0;
  @Input({ required: true }) assignmentId = 0;
  @Input() locale: "de" | "en" = "de";
  /** Optional local draft store and the Eduvidual account that scopes it. */
  @Input() drafts?: EduDraftStore;
  @Input() account = "";
  @Output() changed = new EventEmitter<void>();
  readonly gateway = inject(SCHOOL_GATEWAY);
  private readonly document = inject(DOCUMENT);
  private request = 0;
  private rawStatement: string | null = null;
  busy = false;
  loaded = false;
  uncertain = false;
  canEdit = false;
  canAddFile = false;
  selectedFile: File | null = null;
  canEditFiles = false;
  offlineDraft = false;
  existing: { name: string; size: number }[] = [];
  removed = new Set<string>();
  pending: { name: string; file: File }[] = [];
  maxFiles = 20;
  canSubmit = false;
  requiresStatement = false;
  statement = false;
  statementText = "";
  text = "";
  savedText = "";
  notice = "";
  confirming = false;
  get t() {
    return messages[this.locale];
  }
  onText(value: string) {
    this.text = value;
    this.keepDraft();
  }
  private keepDraft() {
    if (!this.drafts || !this.account) return;
    this.drafts.set(this.account, this.courseId, this.assignmentId, this.text === this.savedText ? "" : this.text);
  }
  private dropDraft() {
    if (this.drafts && this.account) this.drafts.remove(this.account, this.courseId, this.assignmentId);
  }
  get filesDirty(): boolean {
    return this.removed.size > 0 || this.pending.length > 0;
  }
  /** Existing files that stay: not removed and not overwritten by a new file. */
  get keptNames(): string[] {
    const over = new Set(this.pending.map((p) => p.name));
    return this.existing.map((f) => f.name).filter((n) => !this.removed.has(n) && !over.has(n));
  }
  get filesError(): string {
    if (!this.filesDirty) return "";
    const total = this.keptNames.length + this.pending.length;
    if (total === 0) return this.gateway.eduClearFiles ? "" : this.t.fileLast;
    return total > this.maxFiles ? this.t.fileTooMany : "";
  }
  isRemoved(name: string): boolean {
    return this.removed.has(name);
  }
  toggleRemove(name: string) {
    if (!this.removed.delete(name)) this.removed.add(name);
    this.notice = "";
  }
  private takeFiles(event: Event, rename?: string) {
    const input = event.target as HTMLInputElement;
    const picked = Array.from(input.files ?? []);
    input.value = "";
    const valid = picked.filter((f) => f.size > 0 && f.size <= 5 * 1024 * 1024);
    this.notice = valid.length !== picked.length ? this.t.fileInvalid : "";
    for (const file of valid) {
      const name = rename ?? file.name;
      this.pending = this.pending.filter((p) => p.name !== name);
      this.pending.push({ name, file });
    }
  }
  addFiles(event: Event) {
    this.takeFiles(event);
  }
  replaceFile(event: Event, name: string) {
    this.removed.delete(name);
    this.takeFiles(event, name);
  }
  discardFiles() {
    this.removed.clear();
    this.pending = [];
    this.notice = "";
  }
  async saveFiles() {
    const clearing = this.keptNames.length + this.pending.length === 0;
    const upload = clearing ? undefined : this.gateway.eduSetFiles;
    if ((!upload && !(clearing && this.gateway.eduClearFiles)) || !this.loaded || !this.canEditFiles || this.busy || this.uncertain || this.text !== this.savedText || !this.filesDirty || this.filesError) return;
    const request = this.request;
    const keep = this.keptNames;
    this.busy = true;
    this.notice = "";
    try {
      const added = [];
      for (const { name, file } of this.pending)
        added.push({ name, bytes: Array.from(new Uint8Array(await file.arrayBuffer())) });
      if (request !== this.request) return;
      if (upload) await upload.call(this.gateway, this.courseId, this.assignmentId, keep, added);
      else await this.gateway.eduClearFiles!(this.courseId, this.assignmentId);
      if (request !== this.request) return;
      await this.load();
      if (this.request !== request + 1) return;
      if (!this.loaded) { this.uncertain = true; this.notice = this.t.uncertain; return; }
      this.notice = this.t.saved;
      this.changed.emit();
    } catch (error) {
      if (request === this.request) this.handleWriteError(error);
    } finally {
      if (request === this.request) this.busy = false;
    }
  }
  get statementAccepted(): boolean {
    return !this.requiresStatement || (this.statement && Boolean(this.statementText));
  }
  ngOnChanges(changes: SimpleChanges) {
    if (changes["courseId"] || changes["assignmentId"]) void this.load();
  }
  async load() {
    const request = ++this.request;
    this.busy = true;
    this.loaded = false;
    this.notice = "";
    this.statement = false;
    this.statementText = "";
    this.rawStatement = null;
    this.uncertain = false;
    this.confirming = false;
    this.selectedFile = null;
    this.removed.clear();
    this.pending = [];
    this.existing = [];
    this.canEditFiles = false;
    this.offlineDraft = false;
    try {
      const [data, status] = await Promise.all([
        this.gateway.eduDetail("assignments", this.courseId),
        this.gateway.eduDetail("submission", this.assignmentId),
      ]);
      if (request !== this.request) return;
      const course = list(object(data)["courses"]).find(
        (c) => Number(c["id"]) === this.courseId,
      );
      const assignment = list(course?.["assignments"]).find(
        (a) => Number(a["id"]) === this.assignmentId,
      );
      if (
        !assignment ||
        !Object.hasOwn(assignment, "submissiondrafts") ||
        !Object.hasOwn(assignment, "requiresubmissionstatement")
      )
        throw new Error("schema");
      const last = object(object(status)["lastattempt"]);
      const submission = object(last["submission"] ?? last["teamsubmission"]);
      const configs = list(assignment["configs"]);
      const enabled = configs.some(
        (c) =>
          c["subtype"] === "assignsubmission" &&
          c["plugin"] === "onlinetext" &&
          c["name"] === "enabled" &&
          one(c["value"]),
      );
      const plugin = list(submission["plugins"]).find(
        (p) => p["type"] === "onlinetext",
      );
      const field = list(plugin?.["editorfields"]).find(
        (f) => f["name"] === "onlinetext",
      );
      this.text = plainText(
        this.document,
        typeof field?.["text"] === "string" ? field["text"] : "",
      );
      this.savedText = this.text;
      const drafts = one(assignment["submissiondrafts"]);
      this.canEdit = drafts && enabled && last["canedit"] === true;
      const fileEnabled = configs.some((c) => c["subtype"] === "assignsubmission" && c["plugin"] === "file" && c["name"] === "enabled" && one(c["value"]));
      const filePlugin = list(submission["plugins"]).find((p) => p["type"] === "file");
      const fileArea = list(filePlugin?.["fileareas"]).find((a) => a["area"] === "submission_files");
      this.canAddFile = drafts && fileEnabled && last["canedit"] === true && Array.isArray(fileArea?.["files"]) && fileArea["files"].length === 0;
      const fileList = Array.isArray(fileArea?.["files"]) ? list(fileArea["files"]) : null;
      this.canEditFiles = drafts && fileEnabled && last["canedit"] === true && fileList !== null;
      this.existing = (fileList ?? []).map((f) => ({ name: String(f["filename"] ?? ""), size: Number(f["filesize"]) || 0 }));
      const maxConfig = Number(configs.find((c) => c["subtype"] === "assignsubmission" && c["plugin"] === "file" && c["name"] === "maxfilesubmissions")?.["value"]);
      this.maxFiles = maxConfig > 0 ? Math.min(maxConfig, 20) : 20;
      this.canSubmit = drafts && last["cansubmit"] === true;
      this.requiresStatement = one(assignment["requiresubmissionstatement"]);
      const rawStatement = assignment["submissionstatement"];
      if (this.requiresStatement && typeof rawStatement === "string") {
        this.statementText = plainText(this.document, rawStatement).trim();
        if (this.statementText) this.rawStatement = rawStatement;
      }
      this.loaded = true;
      const local = this.drafts && this.account ? this.drafts.get(this.account, this.courseId, this.assignmentId) : undefined;
      if (local === this.savedText) this.dropDraft();
      else if (local !== undefined && this.canEdit) {
        this.text = local;
        this.notice = this.t.restored;
      }
    } catch {
      if (request === this.request) {
        const local = this.drafts && this.account ? this.drafts.get(this.account, this.courseId, this.assignmentId) : undefined;
        this.offlineDraft = !!this.drafts && !!this.account;
        this.text = local ?? "";
        this.savedText = "";
        this.notice = this.offlineDraft ? "" : this.t.unavailable;
      }
    } finally {
      if (request === this.request) this.busy = false;
    }
  }
  async save() {
    if (
      !this.loaded ||
      !this.canEdit ||
      this.busy ||
      this.uncertain ||
      this.selectedFile !== null ||
      this.text === this.savedText
    )
      return;
    const text = this.text,
      request = this.request;
    this.busy = true;
    this.notice = "";
    try {
      await this.gateway.eduSaveDraft(this.courseId, this.assignmentId, text);
      if (request !== this.request) return;
      await this.load();
      if (this.request !== request + 1) return;
      // A successful write response alone does not prove that Moodle stored
      // the draft. Reload and compare before reporting success.
      if (!this.loaded || this.savedText !== text) {
        this.uncertain = true;
        this.notice = this.t.uncertain;
        return;
      }
      this.dropDraft();
      this.notice = this.t.saved;
      this.changed.emit();
    } catch (error) {
      if (request === this.request) this.handleWriteError(error);
    } finally {
      if (request === this.request) this.busy = false;
    }
  }
  selectFile(event: Event) {
    const file = (event.target as HTMLInputElement).files?.[0] ?? null;
    this.selectedFile = file && file.size > 0 && file.size <= 5 * 1024 * 1024 ? file : null;
    this.notice = file && !this.selectedFile ? this.t.fileInvalid : "";
  }
  async saveFile() {
    const file = this.selectedFile;
    const upload = this.gateway.eduAddFirstFile;
    if (!file || !upload || !this.loaded || !this.canAddFile || this.busy || this.uncertain || this.text !== this.savedText) return;
    const request = this.request;
    this.busy = true;
    this.notice = "";
    try {
      const bytes = Array.from(new Uint8Array(await file.arrayBuffer()));
      if (request !== this.request) return;
      await upload.call(this.gateway, this.courseId, this.assignmentId, file.name, bytes);
      if (request !== this.request) return;
      await this.load();
      if (this.request !== request + 1) return;
      if (!this.loaded) { this.uncertain = true; this.notice = this.t.uncertain; return; }
      this.notice = this.t.saved;
      this.changed.emit();
    } catch (error) {
      if (request === this.request) this.handleWriteError(error);
    } finally {
      if (request === this.request) this.busy = false;
    }
  }
  async submit() {
    if (
      !this.loaded ||
      !this.canSubmit ||
      !this.confirming ||
      this.busy ||
      this.uncertain ||
      this.text !== this.savedText ||
      this.selectedFile !== null ||
      this.filesDirty ||
      !this.statementAccepted
    )
      return;
    this.confirming = false;
    const request = this.request;
    this.busy = true;
    this.notice = "";
    try {
      await this.gateway.eduSubmit(
        this.courseId,
        this.assignmentId,
        this.rawStatement,
      );
      if (request !== this.request) return;
      this.canEdit = false;
      this.canSubmit = false;
      this.dropDraft();
      this.notice = this.t.submitted;
      this.changed.emit();
    } catch (error) {
      if (request === this.request) this.handleWriteError(error);
    } finally {
      if (request === this.request) this.busy = false;
    }
  }
  private handleWriteError(error: unknown) {
    this.statement = false;
    const message =
      typeof error === "string"
        ? error
        : error instanceof Error
          ? error.message
          : "";
    this.uncertain =
      message !== "permission" && message !== "input" && message !== "auth";
    this.notice = this.uncertain ? this.t.uncertain : this.t.denied;
  }
}
