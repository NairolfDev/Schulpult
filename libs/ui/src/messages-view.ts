import { CommonModule, DOCUMENT } from "@angular/common";
import { ChangeDetectionStrategy, ChangeDetectorRef, Component, EventEmitter, Input, OnInit, Output, TemplateRef, inject } from "@angular/core";
import { FormsModule } from "@angular/forms";
import { AskBox } from "./ask-box";
import type { Live, LiveData, SchoolResources } from "./cached-gateway";
import { callFailure } from "./calls";
import { ChatView } from "./chat-view";
import { SCHOOL_GATEWAY, type EduFileAdd } from "./gateway";
import type { LocalDrafts } from "./local-drafts";
import { saveFile } from "./open-link";
import type { Area, EduExtras, UntisExtras } from "./super-resources";
import { failureText, superWords, type Lang } from "./super-words";
import { CONFIRM_PATH, REPLY_PATH, SEND_PATH, replyBody, sendBody, type UntisMessage, type UntisMessageDetail, type UntisPermissions, type UntisRecipient } from "./untis-extras";

const labels = {
  de: {
    school: "Schule",
    inbox: "Eingang",
    sentTab: "Gesendet",
    compose: "Neue Nachricht",
    empty: "Keine Nachrichten.",
    untitled: "Ohne Titel",
    from: "Von",
    to: "An",
    noText: "Kein Text.",
    files: "Anhänge",
    fileWeb: "nur in WebUntis",
    fileFailed: "Der Anhang lässt sich hier nicht laden. In WebUntis geht er auf.",
    needsConfirm: "Lesebestätigung nötig",
    confirm: "Lesebestätigung senden",
    confirmed: "Lesebestätigung gesendet.",
    history: "Verlauf",
    reply: "Antworten",
    close: "Schließen",
    recipients: "Empfänger",
    find: "Lehrkraft suchen …",
    noHit: "Niemand gefunden.",
    remove: (name: string) => `${name} entfernen`,
    subject: "Betreff",
    text: "Text",
    attach: (count: number, size: string) => `Anhänge (höchstens ${count}, je bis ${size})`,
    tooMany: "Zu viele oder zu große Anhänge.",
    ask: (names: string) => `Diese Nachricht an ${names} senden?`,
    askReply: (name: string) => `Diese Antwort an ${name} senden?`,
    sentOk: "Nachricht gesendet.",
    look: "Sieh unter „Gesendet“ nach, bevor du es noch einmal versuchst.",
    lookReply: "Sieh im Verlauf nach, bevor du es noch einmal versuchst.",
    filesNotKept: "Anhänge bleiben nicht im Entwurf.",
  },
  en: {
    school: "School",
    inbox: "Inbox",
    sentTab: "Sent",
    compose: "New message",
    empty: "No messages.",
    untitled: "Untitled",
    from: "From",
    to: "To",
    noText: "No text.",
    files: "Attachments",
    fileWeb: "only in WebUntis",
    fileFailed: "The attachment cannot be loaded here. It opens in WebUntis.",
    needsConfirm: "Read confirmation required",
    confirm: "Send read confirmation",
    confirmed: "Read confirmation sent.",
    history: "History",
    reply: "Reply",
    close: "Close",
    recipients: "Recipients",
    find: "Find a teacher …",
    noHit: "Nobody found.",
    remove: (name: string) => `Remove ${name}`,
    subject: "Subject",
    text: "Text",
    attach: (count: number, size: string) => `Attachments (at most ${count}, up to ${size} each)`,
    tooMany: "Too many or too large attachments.",
    ask: (names: string) => `Send this message to ${names}?`,
    askReply: (name: string) => `Send this reply to ${name}?`,
    sentOk: "Message sent.",
    look: "Check “Sent” before you try again.",
    lookReply: "Check the history before you try again.",
    filesNotKept: "Attachments are not kept in the draft.",
  },
};

interface Draft {
  to: { id: number; name: string }[];
  subject: string;
  content: string;
}
const NEW = "untis:new";

/** Nachrichten mit den Reitern Schule (WebUntis) und Eduvidual (Direktnachrichten). */
@Component({
  selector: "messages-view",
  standalone: true,
  // Die Datenschicht meldet Neues an die Hülle; diese Ansicht muss dann mitgeprüft werden.
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [CommonModule, FormsModule, AskBox, ChatView],
  host: { "(document:keydown.escape)": "escape($event)" },
  styleUrl: "./parts.css",
  styles: `
    .top { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 10px; margin-bottom: 14px; }
    .task-tabs { margin: 0; }
    .marks { display: flex; flex-wrap: wrap; gap: 6px; }
    .alert, .notice { margin: 0 0 14px; }
    .dialog .alert, .dialog .notice, .compose .alert { margin: 0; }
    .compose { margin-bottom: 16px; }
    .compose .edu-subform { padding: 0; border: 0; }
    .chips, .hits { display: flex; flex-wrap: wrap; gap: 8px; }
    .hits { max-height: 232px; overflow: auto; }
    .hits button { flex: 1 1 200px; text-align: left; justify-content: flex-start; white-space: normal; }
    .hits small { color: var(--muted); font-size: 0.8125rem; font-weight: 400; }
    .reply-row { padding: 10px 0; border-top: 1px solid var(--line); }
    .reply-row p { margin-top: 4px; }
    .load-note { padding: 14px 20px 0; }
    h3 { font-size: 0.9375rem; }
  `,
  template: `
    <div class="top">
      <div *ngIf="chats" class="task-tabs" role="group">
        <button type="button" [class.on]="tab === 'school'" [attr.aria-pressed]="tab === 'school'" (click)="show('school')">{{ t.school }}<b *ngIf="schoolUnread">{{ schoolUnread }}</b></button>
        <button type="button" [class.on]="tab === 'edu'" [attr.aria-pressed]="tab === 'edu'" (click)="show('edu')">Eduvidual<b *ngIf="eduUnread">{{ eduUnread }}</b></button>
      </div>
      <ng-container *ngIf="tab === 'school'">
        <div *ngIf="allowed?.showSent" class="segmented" role="group">
          <button type="button" [class.on]="box === 'inbox'" [attr.aria-pressed]="box === 'inbox'" (click)="openBox('inbox')">{{ t.inbox }}</button>
          <button type="button" [class.on]="box === 'sent'" [attr.aria-pressed]="box === 'sent'" (click)="openBox('sent')">{{ t.sentTab }}</button>
        </div>
        <button *ngIf="allowed?.canWrite && !composing" type="button" class="primary" [disabled]="!online" (click)="compose()">{{ t.compose }}</button>
      </ng-container>
    </div>

    <chat-view *ngIf="tab === 'edu' && chats && edu && eduExtras && drafts" [data]="edu" [resources]="eduExtras" [drafts]="drafts" [language]="language" [online]="eduOnline" [functions]="functions" />

    <ng-container *ngIf="tab === 'school'">
      <p *ngIf="status && !detail" [class]="failed ? 'alert' : 'notice'" [attr.role]="failed ? 'alert' : 'status'">{{ status }}</p>
      <section *ngIf="composing" class="card compose">
        <form class="edu-subform" (ngSubmit)="ask()">
          <h2>{{ t.compose }}</h2>
          <div *ngIf="draft.to.length" class="chips">
            <button *ngFor="let person of draft.to" type="button" class="secondary" [disabled]="busy" [attr.aria-label]="t.remove(person.name)" (click)="toggle(person.id, person.name)">{{ person.name }} ✕</button>
          </div>
          <label>{{ t.recipients }}<input type="search" name="find" [placeholder]="t.find" [(ngModel)]="query" [disabled]="busy" autocomplete="off" /></label>
          <p *ngIf="recipients.state === 'firstLoad'" class="muted" role="status">{{ words[language].loading }}</p>
          <p *ngIf="recipients.state === 'failed'" class="alert" role="alert">{{ recipients.failure === 'auth' ? words[language].needsOnline : words[language].offline }} <button type="button" class="text-button" (click)="recipients.retry()">{{ words[language].retry }}</button></p>
          <p *ngIf="recipients.value && !recipients.value.released" class="muted">{{ words[language].denied }}</p>
          <div *ngIf="recipients.value?.data" class="hits">
            <button *ngFor="let person of hits" type="button" class="secondary" [disabled]="busy" (click)="toggle(person.userId, person.name)">
              <span>{{ person.name }}<small *ngIf="person.detail"> · {{ person.detail }}</small></span>
            </button>
            <p *ngIf="!hits.length" class="muted">{{ t.noHit }}</p>
          </div>
          <label>{{ t.subject }}<input name="subject" maxlength="255" required [(ngModel)]="draft.subject" (ngModelChange)="keep()" [disabled]="busy" /></label>
          <label>{{ t.text }}<textarea name="content" rows="7" required [(ngModel)]="draft.content" (ngModelChange)="keep()" [disabled]="busy"></textarea></label>
          <label *ngIf="allowed!.maxFileCount && allowed!.maxFileSize">{{ t.attach(allowed!.maxFileCount, size(allowed!.maxFileSize)) }}
            <input type="file" multiple [disabled]="busy" (change)="pick($any($event.target))" />
          </label>
          <p class="muted">{{ draftFailed ? words[language].draftFailed : words[language].draftKept }}<ng-container *ngIf="files.length">. {{ t.filesNotKept }}</ng-container></p>
          <ask-box *ngIf="asking" [language]="language" [action]="words[language].send" [busy]="busy" (yes)="send()" (no)="asking = false">{{ t.ask(names) }}</ask-box>
          <div *ngIf="!asking" class="edu-actions">
            <button type="submit" class="primary" [disabled]="busy || !online || !draft.to.length || !draft.subject.trim() || !draft.content.trim() || filesBad">{{ words[language].send }}</button>
            <button type="button" class="secondary" [disabled]="busy" (click)="composing = false">{{ t.close }}</button>
          </div>
        </form>
      </section>

      <div class="item-list card">
        <p *ngIf="shown.state === 'firstLoad'" class="muted load-note" role="status">{{ words[language].loading }}</p>
        <p *ngIf="denied" class="muted load-note" role="status">{{ words[language].denied }}</p>
        <p *ngIf="shown.state === 'failed'" class="alert load-note" role="alert">
          {{ shown.failure === 'auth' ? words[language].needsOnline : words[language].offline }}
          <button *ngIf="online" type="button" class="text-button" (click)="shown.retry()">{{ words[language].retry }}</button>
        </p>
        <p *ngIf="shown.state === 'contentStale' && online" class="muted load-note" role="status">
          {{ words[language].unsaved }} <button type="button" class="text-button" (click)="shown.retry()">{{ words[language].retry }}</button>
        </p>
        <div *ngIf="list && !list.length" class="empty-state">
          <div class="empty-ico" aria-hidden="true"><ng-container *ngTemplateOutlet="ico; context: { $implicit: 'mail' }"></ng-container></div>
          <p>{{ t.empty }}</p>
        </div>
        <button *ngFor="let item of list; trackBy: byId" type="button" class="msg-row" [class.unread]="item.isRead === false" (click)="open(item)">
          <span class="msg-dot" [class.unread]="item.isRead === false" aria-hidden="true"></span>
          <span class="msg-body">
            <strong>{{ item.title || t.untitled }}</strong>
            <small *ngIf="item.sender">{{ box === 'sent' ? t.to + ' ' : '' }}{{ item.sender }}</small>
            <small *ngIf="item.description">{{ plain(item.description) }}</small>
            <span *ngIf="item.needsConfirmation || item.hasFiles" class="marks">
              <span *ngIf="item.needsConfirmation" class="status-pill" data-state="open">{{ t.needsConfirm }}</span>
              <span *ngIf="item.hasFiles" class="status-pill">{{ t.files }}</span>
            </span>
          </span>
          <time>{{ date(item.date) }}</time>
        </button>
      </div>

      <div *ngIf="detail as msg" class="dialog-scrim" (click)="close()">
        <section class="dialog card msg-detail" role="dialog" aria-modal="true" [attr.aria-label]="msg.title || t.untitled" (click)="$event.stopPropagation()">
          <h2>{{ msg.title || t.untitled }}</h2>
          <p class="muted"><ng-container *ngIf="full.value?.sender || msg.sender as sender">{{ box === 'sent' ? t.to : t.from }} {{ box === 'sent' ? msg.sender : sender }} · </ng-container>{{ date(msg.date) }}</p>
          <div class="msg-content">{{ plain(full.value?.text || msg.description, true) || (full.state === 'firstLoad' ? '' : t.noText) }}</div>
          <p *ngIf="full.loading && !full.value" class="muted" role="status">{{ words[language].loading }}</p>
          <p *ngIf="full.failure" class="muted" role="status">
            {{ full.failure === 'forbidden' ? words[language].denied : full.failure === 'auth' ? words[language].needsOnline : words[language].offline }}
            <button *ngIf="online" type="button" class="text-button" (click)="full.retry()">{{ words[language].retry }}</button>
          </p>
          <div *ngIf="full.value?.attachments?.length" class="edu-actions">
            <small class="muted">{{ t.files }}:</small>
            <ng-container *ngFor="let file of filesOf(full.value!)">
              <button *ngIf="file.id && gateway.untisAttachment; else named" type="button" class="secondary" [disabled]="!online || !!loadingFile" (click)="download(file.id, file.name)">{{ file.name }}</button>
              <ng-template #named><span class="muted">{{ file.name }} ({{ t.fileWeb }})</span></ng-template>
            </ng-container>
          </div>
          <p *ngIf="status" [class]="failed ? 'alert' : 'notice'" [attr.role]="failed ? 'alert' : 'status'">{{ status }}</p>
          <div *ngIf="full.value?.replies?.length">
            <h3>{{ t.history }}</h3>
            <div *ngFor="let reply of full.value!.replies" class="reply-row">
              <small class="muted">{{ reply.sender }} · {{ date(reply.date) }}</small>
              <p class="msg-content">{{ plain(reply.text, true) }}</p>
            </div>
          </div>
          <form *ngIf="replying" class="edu-subform" (ngSubmit)="asking = true">
            <label>{{ t.reply }}<textarea name="reply" rows="5" required [(ngModel)]="replyText" (ngModelChange)="keepReply()" [disabled]="busy"></textarea></label>
            <p class="muted">{{ draftFailed ? words[language].draftFailed : words[language].draftKept }}</p>
            <ask-box *ngIf="asking" [language]="language" [action]="words[language].send" [busy]="busy" (yes)="sendReply()" (no)="asking = false">{{ t.askReply(full.value?.sender || msg.sender || t.school) }}</ask-box>
            <div *ngIf="!asking" class="edu-actions">
              <button type="submit" class="primary" [disabled]="busy || !online || !replyText.trim()">{{ words[language].send }}</button>
              <button type="button" class="secondary" [disabled]="busy" (click)="replying = false">{{ words[language].cancel }}</button>
            </div>
          </form>
          <div *ngIf="!replying" class="edu-actions">
            <button *ngIf="msg.needsConfirmation && gateway.untisSend" type="button" class="primary" [disabled]="!online || busy" (click)="confirm(msg)">{{ t.confirm }}</button>
            <button *ngIf="full.value?.canReply && gateway.untisSend && box === 'inbox'" type="button" class="secondary" [disabled]="!online || busy" (click)="reply(msg)">{{ t.reply }}</button>
            <button type="button" class="secondary" (click)="close()">{{ t.close }}</button>
          </div>
        </section>
      </div>
    </ng-container>
  `,
})
export class MessagesView implements OnInit {
  @Input({ required: true }) data!: LiveData;
  @Input({ required: true }) resources!: SchoolResources;
  @Input({ required: true }) extras!: UntisExtras;
  @Input() edu?: LiveData;
  @Input() eduExtras?: EduExtras;
  @Input() functions?: string[];
  @Input() drafts?: LocalDrafts;
  @Input() language: Lang = "de";
  @Input() online = false;
  @Input() eduOnline = false;
  @Input() schoolUnread = 0;
  @Input() eduUnread = 0;
  @Input() ico!: TemplateRef<unknown>;
  @Input() date: (value: unknown) => string = String;
  @Input() plain: (html: unknown, lines?: boolean) => string = String;
  @Input() size: (bytes: number) => string = String;
  @Output() read = new EventEmitter<UntisMessage>();
  protected tab: "school" | "edu" = "school";
  protected box: "inbox" | "sent" = "inbox";
  protected detail?: UntisMessage;
  protected composing = false;
  protected replying = false;
  protected asking = false;
  protected busy = false;
  protected status = "";
  protected failed = false;
  protected draftFailed = false;
  protected query = "";
  protected draft: Draft = { to: [], subject: "", content: "" };
  protected files: File[] = [];
  protected filesBad = false;
  protected replyText = "";
  protected loadingFile = "";
  protected readonly words = superWords;
  readonly gateway = inject(SCHOOL_GATEWAY);
  private readonly document = inject(DOCUMENT);
  private readonly changes = inject(ChangeDetectorRef);

  protected get t() {
    return labels[this.language];
  }
  ngOnInit(): void {
    // Ein begonnener Entwurf liegt noch da: gleich wieder zeigen.
    if (this.drafts?.get<Draft>(NEW) && this.allowed?.canWrite) this.compose();
  }
  /** Direktnachrichten gibt es, sobald Eduvidual sie einmal beantwortet hat. */
  protected get chats(): boolean {
    return !!this.edu?.live<Area<unknown>>("conversations").value?.released;
  }
  protected show(tab: "school" | "edu"): void {
    this.tab = tab;
    this.status = "";
    if (tab === "edu" && this.edu && this.eduExtras) void this.edu.show(this.eduExtras.conversations());
  }

  // --- Listen
  protected get allowed(): UntisPermissions | undefined {
    return this.data.live<Area<UntisPermissions>>("message-permissions").value?.data;
  }
  private get inbox(): Live<UntisMessage[]> {
    return this.data.live("messages");
  }
  private get sentLive(): Live<Area<UntisMessage[]>> {
    return this.data.live("messages-sent");
  }
  protected get shown(): Live<unknown> {
    return this.box === "sent" ? this.sentLive : this.inbox;
  }
  protected get denied(): boolean {
    return this.box === "sent" ? this.sentLive.value?.released === false : this.inbox.state === "forbidden";
  }
  protected get list(): UntisMessage[] | undefined {
    return this.box === "sent" ? this.sentLive.value?.data : this.inbox.value;
  }
  protected byId = (_: number, item: UntisMessage) => item.id;
  protected openBox(box: "inbox" | "sent"): void {
    this.box = box;
    if (box === "sent") void this.data.show(this.extras.sent());
  }

  // --- Eine Nachricht
  protected get full(): Live<UntisMessageDetail> {
    return this.data.live(`message:${this.detail?.id}`);
  }
  protected filesOf = (message: UntisMessageDetail) => message.files ?? message.attachments.map((name): { id?: string; name: string } => ({ name }));
  /** Zeigt sofort die Vorschau und lädt den vollen Text; der Abruf markiert die Nachricht an der Schule als gelesen. */
  protected async open(item: UntisMessage): Promise<void> {
    this.detail = item;
    this.status = "";
    this.replying = this.asking = false;
    const id = Number(item.id), scope = this.data.scope;
    if (!(this.gateway.untisRead || this.gateway.messageDetail) || !Number.isSafeInteger(id) || id <= 0) return;
    const live = await this.data.show(this.resources.message(id));
    if (live.value && !live.failure && this.online && scope === this.data.scope && item.isRead === false) this.read.emit(item);
  }
  protected close(): void {
    if (this.busy) return;
    this.detail = undefined;
    this.status = "";
    this.replying = this.asking = false;
  }
  protected escape(event: Event): void {
    if (!this.detail || event.defaultPrevented) return;
    event.preventDefault();
    this.close();
  }
  /** Ein Schreibaufruf, nie automatisch wiederholt; unklar heißt: der Stand am Server zählt. */
  private async write(work: () => Promise<unknown>, done: string, hint: string): Promise<"sent" | "unclear" | "failed"> {
    this.busy = true;
    this.status = "";
    try {
      await work();
      this.failed = false;
      this.status = done;
      return "sent";
    } catch (error) {
      const unclear = callFailure(error).kind === "uncertain";
      this.failed = true;
      this.status = failureText(error, this.language) + (unclear && hint ? ` ${hint}` : "");
      return unclear ? "unclear" : "failed";
    } finally {
      this.busy = this.asking = false;
      this.changes.markForCheck();
    }
  }
  protected async confirm(item: UntisMessage): Promise<void> {
    const result = await this.write(() => this.gateway.untisSend!(CONFIRM_PATH(Number(item.id)), {}), this.t.confirmed, "");
    if (result === "failed") return;
    if (result === "sent") {
      this.detail = { ...item, needsConfirmation: false };
      this.data.update<UntisMessage[]>("messages", (all) => all.map((m) => (m.id === item.id ? { ...m, needsConfirmation: false } : m)));
    }
    void this.data.show(this.resources.messages(), { afterWrite: true });
  }
  protected async download(id: string, name: string): Promise<void> {
    this.loadingFile = id;
    this.status = "";
    try {
      saveFile(this.document, name, "", await this.gateway.untisAttachment!(id));
    } catch {
      this.failed = true;
      this.status = this.t.fileFailed;
    } finally {
      this.loadingFile = "";
      this.changes.markForCheck();
    }
  }
  private replyKey = () => `untis:reply:${this.detail?.id}`;
  protected reply(_: UntisMessage): void {
    this.replying = true;
    this.status = "";
    this.replyText = this.drafts?.get<string>(this.replyKey()) ?? "";
  }
  protected keepReply(): void {
    this.asking = false;
    this.draftFailed = !this.drafts?.set(this.replyKey(), this.replyText || null);
  }
  protected async sendReply(): Promise<void> {
    const msg = this.detail;
    if (!msg || this.busy) return;
    const id = Number(msg.id), key = this.replyKey();
    const result = await this.write(() => this.gateway.untisSend!(REPLY_PATH(id), replyBody(msg.title, this.replyText.trim())), this.words[this.language].sent, this.t.lookReply);
    if (result === "failed") return;
    if (result === "sent") {
      this.drafts?.set(key, null);
      this.replyText = "";
      this.replying = false;
    }
    void this.data.show(this.resources.message(id), { afterWrite: true });
  }

  // --- Neue Nachricht
  protected get recipients(): Live<Area<UntisRecipient[]>> {
    return this.data.live("message-recipients");
  }
  protected get hits(): UntisRecipient[] {
    const words = this.query.trim().toLowerCase().split(/\s+/);
    const chosen = new Set(this.draft.to.map((person) => person.id));
    return (this.recipients.value?.data ?? [])
      .filter((p) => !chosen.has(p.userId) && words.every((word) => `${p.name} ${p.detail}`.toLowerCase().includes(word)))
      .slice(0, 40);
  }
  protected get names(): string {
    return this.draft.to.map((person) => person.name).join(", ");
  }
  protected compose(): void {
    this.composing = true;
    this.status = this.query = "";
    this.files = [];
    this.filesBad = false;
    const saved = this.drafts?.get<Partial<Draft>>(NEW);
    this.draft = { to: Array.isArray(saved?.to) ? saved.to : [], subject: String(saved?.subject ?? ""), content: String(saved?.content ?? "") };
    void this.data.show(this.extras.recipients());
  }
  protected toggle(id: number, name: string): void {
    const rest = this.draft.to.filter((person) => person.id !== id);
    this.draft.to = rest.length < this.draft.to.length ? rest : [...rest, { id, name }];
    this.query = "";
    this.keep();
  }
  protected keep(): void {
    this.asking = false;
    const { to, subject, content } = this.draft;
    this.draftFailed = !this.drafts?.set(NEW, to.length || subject || content ? this.draft : null);
  }
  protected pick(input: HTMLInputElement): void {
    const { maxFileCount, maxFileSize } = this.allowed!;
    this.asking = false;
    this.files = [...(input.files ?? [])];
    this.filesBad = this.files.length > maxFileCount || this.files.some((file) => file.size > maxFileSize || !file.size);
    this.failed = this.filesBad;
    this.status = this.filesBad ? this.t.tooMany : "";
  }
  protected ask(): void {
    if (this.draft.to.length && this.draft.subject.trim() && this.draft.content.trim() && !this.filesBad) this.asking = true;
  }
  protected async send(): Promise<void> {
    if (this.busy) return;
    const { to, subject, content } = this.draft;
    const result = await this.write(async () => {
      const files: EduFileAdd[] = await Promise.all(this.files.map(async (file) => ({ name: file.name, bytes: [...new Uint8Array(await file.arrayBuffer())] })));
      await this.gateway.untisSend!(SEND_PATH, sendBody(subject.trim(), content.trim(), to.map((person) => person.id)), files);
    }, this.t.sentOk, this.allowed?.showSent ? this.t.look : "");
    if (result === "failed") return;
    if (result === "sent") {
      this.drafts?.set(NEW, null);
      this.composing = false;
    }
    if (this.allowed?.showSent) void this.data.show(this.extras.sent(), { afterWrite: true });
  }
}
