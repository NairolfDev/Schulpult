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
    fileInvalid: "Wähle eine nicht leere Datei bis 5 MB.",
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
    fileInvalid: "Choose a non-empty file up to 5 MB.",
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
      <p *ngIf="!busy && !loaded && !notice" role="alert">
        {{ t.unavailable }}
      </p>
      <p *ngIf="loaded && !canEdit">{{ t.locked }}</p>
      <ng-container *ngIf="loaded && canEdit">
        <p>{{ t.formatting }}</p>
        <label
          >{{ t.text
          }}<textarea
            rows="8"
            [(ngModel)]="text"
            [disabled]="busy || uncertain"
          ></textarea>
        </label>
        <button
          type="button"
          (click)="save()"
          [disabled]="busy || uncertain || !!selectedFile || text === savedText"
        >
          {{ t.save }}
        </button>
      </ng-container>
      <ng-container *ngIf="loaded && gateway.eduAddFirstFile">
        <p *ngIf="!canAddFile">{{ t.fileUnavailable }}</p>
        <div *ngIf="canAddFile">
          <label>{{ t.file }} <input #fileInput type="file" (change)="selectFile($event)" [disabled]="busy || uncertain || text !== savedText" /></label>
          <button type="button" (click)="saveFile()" [disabled]="busy || uncertain || text !== savedText || !selectedFile">{{ t.fileSave }}</button>
          <button *ngIf="selectedFile" type="button" (click)="selectedFile = null; fileInput.value = ''" [disabled]="busy">{{ t.cancel }}</button>
        </div>
      </ng-container>
      <ng-container *ngIf="loaded && canSubmit">
        <p *ngIf="text !== savedText">{{ t.unsaved }}</p>
        <p *ngIf="requiresStatement && !statementText" role="alert">
          {{ t.statementUnavailable }}
        </p>
        <div *ngIf="statementText" id="edu-school-statement" style="white-space: pre-line">
          {{ statementText }}
        </div>
        <label *ngIf="statementText"
          ><input
            type="checkbox"
            [(ngModel)]="statement"
            aria-describedby="edu-school-statement"
            [disabled]="busy || uncertain"
          />{{ t.statement }}</label
        >
        <button
          *ngIf="!confirming"
          type="button"
          (click)="confirming = true"
          [disabled]="
            busy ||
            uncertain ||
            text !== savedText ||
            selectedFile ||
            !statementAccepted
          "
        >
          {{ t.submit }}
        </button>
        <div *ngIf="confirming" role="group" [attr.aria-label]="t.confirm">
          <p>{{ t.confirm }}</p>
          <button
            type="button"
            (click)="submit()"
            [disabled]="
              busy ||
              uncertain ||
              text !== savedText ||
              selectedFile ||
              !statementAccepted
            "
          >
            {{ t.confirmSubmit }}
          </button>
          <button type="button" (click)="confirming = false" [disabled]="busy">
            {{ t.cancel }}
          </button>
        </div>
      </ng-container>
      <button
        *ngIf="!busy"
        type="button"
        (click)="load()"
        [disabled]="!uncertain && loaded && (text !== savedText || !!selectedFile)"
      >
        {{ t.reload }}
      </button>
    </section>
  `,
})
export class EduSubmissionEditor implements OnChanges {
  @Input({ required: true }) courseId = 0;
  @Input({ required: true }) assignmentId = 0;
  @Input() locale: "de" | "en" = "de";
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
      this.canSubmit = drafts && last["cansubmit"] === true;
      this.requiresStatement = one(assignment["requiresubmissionstatement"]);
      const rawStatement = assignment["submissionstatement"];
      if (this.requiresStatement && typeof rawStatement === "string") {
        this.statementText = plainText(this.document, rawStatement).trim();
        if (this.statementText) this.rawStatement = rawStatement;
      }
      this.loaded = true;
    } catch {
      if (request === this.request) this.notice = this.t.unavailable;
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
