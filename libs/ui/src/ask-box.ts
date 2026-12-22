import { AfterViewInit, Component, ElementRef, EventEmitter, Input, Output, ViewChild } from "@angular/core";
import { superWords, type Lang } from "./super-words";

/** Rückfrage vor jedem Abgeben und Senden; der Text nennt Empfänger oder Test. */
@Component({
  selector: "ask-box",
  standalone: true,
  styleUrl: "./parts.css",
  styles: `
    .ask { display: grid; gap: 12px; padding: 16px; border: 2px solid var(--accent); border-radius: var(--r-control); background: var(--panel); }
    .ask p { font-size: 0.9375rem; line-height: 1.5; overflow-wrap: anywhere; }
    .edu-actions { margin: 0; }
  `,
  template: `
    <div class="ask" role="alertdialog" aria-describedby="ask-text" (keydown.escape)="$event.stopPropagation(); no.emit()">
      <p id="ask-text"><ng-content /></p>
      <div class="edu-actions">
        <button #first type="button" class="primary" [disabled]="busy" (click)="yes.emit()">{{ action }}</button>
        <button type="button" class="secondary" [disabled]="busy" (click)="no.emit()">{{ words[language].cancel }}</button>
      </div>
    </div>
  `,
})
export class AskBox implements AfterViewInit {
  @Input() language: Lang = "de";
  @Input() action = "";
  @Input() busy = false;
  @Output() yes = new EventEmitter<void>();
  @Output() no = new EventEmitter<void>();
  @ViewChild("first") private first!: ElementRef<HTMLElement>;
  protected readonly words = superWords;
  ngAfterViewInit(): void {
    this.first.nativeElement.focus();
  }
}
