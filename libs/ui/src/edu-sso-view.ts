import { CommonModule, DOCUMENT } from "@angular/common";
import { ChangeDetectorRef, Component, EventEmitter, Input, Output, inject } from "@angular/core";
import { FormsModule } from "@angular/forms";
import { newPassport, ssoLaunchUrl, ssoToken } from "./edu-course";
import { SCHOOL_GATEWAY, type SchoolItem } from "./gateway";
import { openLink } from "./open-link";
import { failureText, superWords, type Lang } from "./super-words";

const labels = {
  de: {
    start: "Über das Bildungsportal im Browser anmelden",
    steps: "Melde dich im neuen Fenster an. Am Ende steht dort ein Link zum Öffnen der App. Klicke ihn mit der rechten Maustaste an (oder halte ihn gedrückt), kopiere die Adresse und füge sie hier ein.",
    link: "Kopierter Link (moodlemobile://…)",
    use: "Mit diesem Link anmelden",
    wrong: "Dieser Link gehört nicht zu dieser Anmeldung. Starte sie bitte neu und kopiere den ganzen Link.",
    session: "Die Anmeldung gilt nur, bis du diese Seite schließt.",
    again: "Browser noch einmal öffnen",
  },
  en: {
    start: "Sign in through the Bildungsportal in the browser",
    steps: "Sign in in the new window. At the end it shows a link that opens the app. Right-click it (or hold it), copy the address and paste it here.",
    link: "Copied link (moodlemobile://…)",
    use: "Sign in with this link",
    wrong: "This link does not belong to this sign-in. Please start again and copy the whole link.",
    session: "The sign-in only lasts until you close this page.",
    again: "Open the browser again",
  },
};

/**
 * Anmeldung im Browser für Schulen mit Bildungsportal. Der Link zurück zählt nur mit gültiger Unterschrift zum eigenen
 * `passport`; beides bleibt im Arbeitsspeicher.
 */
@Component({
  selector: "edu-sso-view",
  standalone: true,
  imports: [CommonModule, FormsModule],
  styleUrl: "./parts.css",
  styles: `
    :host { display: grid; gap: 10px; margin-top: 14px; padding-top: 14px; border-top: 1px solid var(--line); justify-items: start; }
    .edu-subform { width: 100%; padding: 0; border: 0; }
    .secondary { white-space: normal; }
    .alert { margin: 0; }
  `,
  template: `
    <button type="button" class="secondary" [disabled]="busy" (click)="launch()">{{ passport ? t.again : t.start }} ↗</button>
    <div *ngIf="passport" class="edu-subform">
      <p class="muted">{{ t.steps }}<ng-container *ngIf="!gateway.restoreEduvidual"> {{ t.session }}</ng-container></p>
      <label>{{ t.link }}<input type="text" name="ssoLink" [(ngModel)]="link" autocomplete="off" spellcheck="false" autocapitalize="off" [disabled]="busy" (keydown.enter)="$event.preventDefault(); use()" /></label>
      <p *ngIf="error" class="alert" role="alert">{{ error }}</p>
      <div class="edu-actions"><button type="button" class="primary" [disabled]="busy || !link.trim()" (click)="use()">{{ busy ? words[language].loading : t.use }}</button></div>
    </div>
  `,
})
export class EduSsoView {
  @Input() language: Lang = "de";
  @Input() remember = false;
  @Output() connected = new EventEmitter<{ username: string; courses: SchoolItem[] }>();
  protected passport = "";
  protected link = "";
  protected error = "";
  protected busy = false;
  protected readonly words = superWords;
  readonly gateway = inject(SCHOOL_GATEWAY);
  private readonly document = inject(DOCUMENT);
  private readonly changes = inject(ChangeDetectorRef);

  protected get t() {
    return labels[this.language];
  }
  protected launch(): void {
    // Auch beim zweiten Öffnen derselbe: der Link aus dem ersten Fenster gilt weiter.
    this.passport ||= newPassport();
    this.error = "";
    openLink(this.gateway, this.document, ssoLaunchUrl(this.passport));
  }
  protected async use(): Promise<void> {
    const token = ssoToken(this.link.trim(), this.passport);
    if (!token) {
      this.error = this.t.wrong;
      return;
    }
    this.busy = true;
    this.error = "";
    try {
      const result = await this.gateway.connectEduvidualToken!(token, this.remember);
      this.passport = this.link = "";
      this.connected.emit(result);
    } catch (error) {
      this.error = failureText(error, this.language);
    } finally {
      this.link = "";
      this.busy = false;
      this.changes.markForCheck();
    }
  }
}
