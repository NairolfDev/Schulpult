import { CommonModule } from "@angular/common";
import { ChangeDetectionStrategy, ChangeDetectorRef, Component, Input, inject } from "@angular/core";
import { FormsModule } from "@angular/forms";
import { AskBox } from "./ask-box";
import type { Live, LiveData } from "./cached-gateway";
import { callFailure } from "./calls";
import type { Conversation, ConversationMessage } from "./edu-course";
import { SCHOOL_GATEWAY } from "./gateway";
import type { LocalDrafts } from "./local-drafts";
import type { Area, EduExtras } from "./super-resources";
import { failureText, superWords, type Lang } from "./super-words";

const labels = {
  de: {
    empty: "Keine Unterhaltungen. Neue beginnst du auf Eduvidual.",
    noMessages: "Noch keine Nachrichten.",
    you: "Du",
    text: "Nachricht",
    ask: (name: string) => `Diese Nachricht an ${name} senden?`,
    look: "Sieh in der Unterhaltung nach, bevor du es noch einmal versuchst.",
    back: "Alle Unterhaltungen",
  },
  en: {
    empty: "No conversations. Start new ones on Eduvidual.",
    noMessages: "No messages yet.",
    you: "You",
    text: "Message",
    ask: (name: string) => `Send this message to ${name}?`,
    look: "Check the conversation before you try again.",
    back: "All conversations",
  },
};
const SEND = "core_message_send_messages_to_conversation";
const MARK = "core_message_mark_all_conversation_messages_as_read";

/** Direktnachrichten von Eduvidual, nur in Unterhaltungen, die es schon gibt. */
@Component({
  selector: "chat-view",
  standalone: true,
  // Die Datenschicht meldet Neues an die Hülle; diese Ansicht muss dann mitgeprüft werden.
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [CommonModule, FormsModule, AskBox],
  styleUrl: "./parts.css",
  styles: `
    .thread { display: grid; gap: 14px; }
    .bubbles { display: flex; flex-direction: column; gap: 10px; }
    .bubble { max-width: min(82%, 560px); align-self: flex-start; padding: 10px 14px; border-radius: var(--r-control); background: var(--soft); }
    .bubble.mine { align-self: flex-end; background: color-mix(in srgb, var(--accent) 12%, var(--panel)); }
    .alert, .notice { margin: 0; }
    .back-pill { justify-self: start; align-self: flex-start; }
    .load-note { padding: 14px 20px 0; }
  `,
  template: `
    <div *ngIf="!open" class="item-list card">
      <p *ngIf="live.state === 'firstLoad'" class="muted load-note" role="status">{{ words[language].loading }}</p>
      <p *ngIf="live.value && !live.value.released" class="muted load-note" role="status">{{ words[language].denied }}</p>
      <p *ngIf="live.failure" class="muted load-note" role="status">{{ live.failure === 'auth' ? words[language].needsOnline : words[language].offline }} <button *ngIf="online" type="button" class="text-button" (click)="live.retry()">{{ words[language].retry }}</button></p>
      <p *ngIf="live.value?.data?.length === 0" class="empty-state">{{ t.empty }}</p>
      <button *ngFor="let talk of live.value?.data" type="button" class="msg-row" [class.unread]="talk.unread" (click)="show(talk)">
        <span class="msg-dot" [class.unread]="talk.unread" aria-hidden="true"></span>
        <span class="msg-body"><strong>{{ talk.name }}</strong><small>{{ talk.last }}</small></span>
        <time>{{ when(talk.at) }}</time>
      </button>
    </div>
    <section *ngIf="open as talk" class="card thread">
      <button type="button" class="back-pill" [disabled]="busy" (click)="open = undefined">‹ {{ t.back }}</button>
      <h2>{{ talk.name }}</h2>
      <p *ngIf="thread.state === 'firstLoad'" class="muted" role="status">{{ words[language].loading }}</p>
      <p *ngIf="thread.failure" class="muted" role="status">{{ thread.failure === 'auth' ? words[language].needsOnline : words[language].offline }} <button *ngIf="online" type="button" class="text-button" (click)="thread.retry()">{{ words[language].retry }}</button></p>
      <p *ngIf="thread.value?.length === 0" class="muted">{{ t.noMessages }}</p>
      <div class="bubbles">
        <div *ngFor="let message of thread.value" class="bubble" [class.mine]="message.mine">
          <small class="muted">{{ message.mine ? t.you : message.sender || talk.name }} · {{ when(message.at) }}</small>
          <p class="msg-content">{{ message.text }}</p>
        </div>
      </div>
      <p *ngIf="status" [class]="failed ? 'alert' : 'notice'" [attr.role]="failed ? 'alert' : 'status'">{{ status }}</p>
      <form *ngIf="functions?.includes(sendCall)" class="edu-subform" (ngSubmit)="asking = true">
        <label>{{ t.text }}<textarea name="chat" rows="3" maxlength="4096" required [(ngModel)]="text" (ngModelChange)="keep()" [disabled]="busy"></textarea></label>
        <p *ngIf="text" class="muted">{{ draftFailed ? words[language].draftFailed : words[language].draftKept }}</p>
        <ask-box *ngIf="asking" [language]="language" [action]="words[language].send" [busy]="busy" (yes)="send(talk)" (no)="asking = false">{{ t.ask(talk.name) }}</ask-box>
        <div *ngIf="!asking" class="edu-actions"><button type="submit" class="primary" [disabled]="busy || !online || !text.trim()">{{ words[language].send }}</button></div>
      </form>
    </section>
  `,
})
export class ChatView {
  @Input({ required: true }) data!: LiveData;
  @Input({ required: true }) resources!: EduExtras;
  @Input({ required: true }) drafts!: LocalDrafts;
  @Input() language: Lang = "de";
  @Input() online = false;
  @Input() functions?: string[];
  protected open?: Conversation;
  protected text = "";
  protected asking = false;
  protected busy = false;
  protected status = "";
  protected failed = false;
  protected draftFailed = false;
  protected readonly sendCall = SEND;
  protected readonly words = superWords;
  private readonly gateway = inject(SCHOOL_GATEWAY);
  private readonly changes = inject(ChangeDetectorRef);

  protected get t() {
    return labels[this.language];
  }
  protected get live(): Live<Area<Conversation[]>> {
    return this.data.live("conversations");
  }
  protected get thread(): Live<ConversationMessage[]> {
    return this.data.live(`conversation:${this.open?.id}`);
  }
  private key = () => `chat:${this.open?.id}`;

  protected async show(talk: Conversation): Promise<void> {
    this.open = talk;
    this.status = "";
    this.asking = false;
    this.text = this.drafts.get<string>(this.key()) ?? "";
    const scope = this.data.scope;
    const live = await this.data.show(this.resources.conversation(talk.id));
    if (!talk.unread || !live.value || live.failure || !this.online || !this.functions?.includes(MARK)) return;
    try {
      await this.gateway.eduSend!(MARK, { userid: (await this.gateway.eduSite!()).userId, conversationid: talk.id });
    } catch {
      return; // Bleibt ungelesen; beim nächsten Öffnen noch einmal.
    }
    if (scope !== this.data.scope) return;
    this.data.update<Area<Conversation[]>>("conversations", (area) => ({ ...area, data: area.data?.map((c) => (c.id === talk.id ? { ...c, unread: 0 } : c)) }));
    this.data.update<Area<number>>("conversations-unread", (area) => ({ ...area, data: Math.max(0, (area.data ?? 0) - 1) }));
  }
  protected keep(): void {
    this.asking = false;
    this.draftFailed = !this.drafts.set(this.key(), this.text || null);
  }
  protected async send(talk: Conversation): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.status = "";
    const key = this.key();
    let unclear = false;
    try {
      // Format 2: reiner Text, Moodle macht daraus selbst sicheres HTML.
      await this.gateway.eduSend!(SEND, { conversationid: talk.id, "messages[0][text]": this.text.trim(), "messages[0][textformat]": 2 });
      this.drafts.set(key, null);
      this.text = "";
      this.failed = false;
      this.status = superWords[this.language].sent;
    } catch (error) {
      unclear = callFailure(error).kind === "uncertain";
      this.failed = true;
      this.status = failureText(error, this.language) + (unclear ? ` ${this.t.look}` : "");
      if (!unclear) return;
    } finally {
      this.busy = this.asking = false;
      this.changes.markForCheck();
    }
    await this.data.show(this.resources.conversation(talk.id), { afterWrite: true });
    void this.data.show(this.resources.conversations(), { afterWrite: true });
  }
  protected when(at: number): string {
    return at ? new Intl.DateTimeFormat(this.language, { dateStyle: "short", timeStyle: "short" }).format(at) : "";
  }
}
