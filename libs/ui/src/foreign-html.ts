import { CommonModule, DOCUMENT } from "@angular/common";
import { ChangeDetectorRef, Component, ElementRef, EventEmitter, Input, OnChanges, OnDestroy, Output, SimpleChanges, ViewChild, inject } from "@angular/core";
import { cleanHtml, imageType, MAX_IMAGE_BYTES } from "./foreign-html-clean";
import { SCHOOL_GATEWAY } from "./gateway";
import { openLink } from "./open-link";
import { limiter } from "./school-cache";
import { superWords, type Lang } from "./super-words";

const VARS = [
  "--bg", "--panel", "--soft", "--ink", "--muted", "--line", "--accent", "--on-accent", "--success", "--k-cancelled", "--r-control", "--font-title", "--font-body", "--w-title", "--w-strong",
];
const CSP = "default-src 'none'; img-src data:; style-src 'unsafe-inline'; font-src 'self'";
/** Grundstil in den Rollen des Looks; Moodle bringt nur seine Klassennamen mit. */
const STYLE = `
*{box-sizing:border-box}
html{overflow:auto hidden;-webkit-text-size-adjust:100%;text-size-adjust:100%}
body{margin:0;background:transparent;color:var(--ink);font:400 1rem/1.55 var(--font-body);overflow-wrap:anywhere}
main{display:flow-root;padding:2px}
main>:first-child{margin-top:0}main>:last-child{margin-bottom:0}
h1,h2,h3,h4,h5,h6{font:var(--w-title) 1.0625rem/1.3 var(--font-title);margin:1.1em 0 .4em}
p,ul,ol,table,blockquote,pre{margin:0 0 .75em}
ul,ol{padding-left:1.4em}
a{color:var(--accent);text-underline-offset:3px}
img{max-width:100%;height:auto;border-radius:var(--r-control)}
img[data-src]{min-width:2.5rem;min-height:2.5rem;background:var(--soft);color:var(--muted);font-size:.8125rem}
table{display:block;border:0;max-width:100%;overflow-x:auto;border-collapse:collapse}
td,th{padding:6px 10px;border:1px solid var(--line);text-align:left;vertical-align:top}
pre,code{font-size:.875rem}pre{overflow-x:auto;background:var(--soft);border-radius:var(--r-control);padding:10px 12px}
hr{border:0;border-top:1px solid var(--line)}
.accesshide,.sr-only,.visually-hidden,.questionflag,.editquestion,.im-controls,.icon{display:none!important}
input,select,textarea{font:inherit;color:var(--ink);accent-color:var(--accent)}
input:not([type=radio],[type=checkbox],[type=hidden]),select,textarea{max-width:100%;min-height:44px;padding:8px 12px;background:var(--panel);border:1px solid var(--line);border-radius:var(--r-control)}
textarea{width:100%;min-height:9rem}
input[type=radio],input[type=checkbox]{width:1.25rem;height:1.25rem;margin:0;flex:none}
:focus-visible{outline:3px solid var(--accent);outline-offset:2px}
.que{padding:16px 0;border-top:1px solid var(--line)}
section:first-child .que{border-top:0;padding-top:2px}
.que .info{display:flex;flex-wrap:wrap;gap:2px 14px;color:var(--muted);font-size:.8125rem;margin-bottom:8px}
.que .info>*{margin:0}.que .info h4{font:var(--w-strong) .8125rem/1.5 var(--font-body);color:var(--ink)}
.que .answer>div{display:flex;align-items:center;gap:12px;min-height:44px;padding:6px 0}
.que .answer>div label,.que .answer>div>div{flex:1;min-width:0}
.que .answer>div p{margin:0}
.que table.answer td{border:0;padding:6px 10px 6px 0}
.que .outcome,.que .comment{margin-top:10px;padding:12px 14px;background:var(--soft);border-radius:var(--r-control)}
.que .correct{border-color:var(--success)}.que .incorrect{border-color:var(--k-cancelled)}
.only-browser{padding:14px;background:var(--soft);border-radius:var(--r-control)}
`;

/**
 * Fremdes HTML in einem Rahmen ohne Skripte. Bilder holt die App, Links öffnen den Browser, die Farben folgen dem Look.
 */
@Component({
  selector: "foreign-html",
  standalone: true,
  imports: [CommonModule],
  template: `
    <iframe #frame sandbox="allow-same-origin" referrerpolicy="no-referrer" scrolling="no" [attr.title]="label" (load)="loaded()"></iframe>
    <p *ngIf="links.length" class="links">
      {{ words[language].links }}:
      <button *ngFor="let link of links" type="button" (click)="open(link.href)">{{ link.text }}</button>
    </p>
  `,
  styles: `
    :host { display: block; }
    iframe { display: block; width: 100%; height: 0; border: 0; background: transparent; }
    .links { margin: 8px 0 0; display: flex; flex-wrap: wrap; gap: 6px; align-items: center; font-size: 0.8125rem; color: var(--muted); }
    .links button { border: 1px solid var(--line); border-radius: var(--r-control); background: var(--panel); color: var(--accent); font: inherit; padding: 6px 12px; }
  `,
})
export class ForeignHtml implements OnChanges, OnDestroy {
  @Input() html = "";
  @Input() label = "";
  @Input() language: Lang = "de";
  /** Nur damit sich die Farben mit Look und Dunkelmodus ändern. */
  @Input() look?: unknown;
  @Input() dark?: unknown;
  /** Bilder mit relativer Adresse, z. B. aus einem Buch. */
  @Input() localImage?: (name: string) => Promise<Uint8Array>;
  @Output() ready = new EventEmitter<Document>();
  @ViewChild("frame", { static: true }) private frame!: ElementRef<HTMLIFrameElement>;
  protected readonly words = superWords;
  protected links: { href: string; text: string }[] = [];
  private readonly gateway = inject(SCHOOL_GATEWAY);
  private readonly document = inject(DOCUMENT);
  private readonly host = inject<ElementRef<HTMLElement>>(ElementRef);
  private readonly changes = inject(ChangeDetectorRef);
  private observer?: ResizeObserver;
  private run = 0;

  ngOnChanges(changed: SimpleChanges): void {
    if (changed["html"]) this.build();
    // Die Werte des Looks stehen erst nach diesem Durchgang im Dokument.
    else setTimeout(() => this.paint());
  }
  ngOnDestroy(): void {
    this.run++;
    this.observer?.disconnect();
  }

  private build(): void {
    this.run++;
    this.observer?.disconnect();
    this.links = [];
    const Parser = this.document.defaultView!.DOMParser;
    const body = cleanHtml(new Parser(), this.html);
    this.frame.nativeElement.srcdoc = `<!doctype html><html lang="${this.language}"><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="${CSP}"><style>${this.fonts()}${STYLE}</style></head><body><main>${body}</main></body></html>`;
  }

  /** Die Schriften der App; ihre Adressen gelten auch im Rahmen. */
  private fonts(): string {
    return [...this.document.styleSheets]
      .flatMap((sheet) => {
        try {
          return [...sheet.cssRules].filter((rule) => rule.cssText.startsWith("@font-face")).map((rule) => rule.cssText);
        } catch {
          return [];
        }
      })
      .join("\n")
      .replaceAll("</", "");
  }

  private get inner(): Document | null {
    return this.frame.nativeElement.contentDocument;
  }

  private paint(): void {
    const root = this.inner?.documentElement;
    if (!root) return;
    const style = getComputedStyle(this.host.nativeElement);
    for (const name of VARS) root.style.setProperty(name, style.getPropertyValue(name));
    // Gleiches Farbschema wie außen, sonst malt der Browser den Rahmen deckend weiß.
    root.style.colorScheme = getComputedStyle(this.document.documentElement).colorScheme;
    root.style.fontSize = getComputedStyle(this.document.documentElement).fontSize;
    this.fit();
  }
  private fit(): void {
    const main = this.inner?.querySelector("main");
    if (main) this.frame.nativeElement.style.height = `${Math.ceil(main.getBoundingClientRect().height) + 2}px`;
  }

  protected loaded(): void {
    const doc = this.inner, main = doc?.querySelector("main");
    if (!doc || !main) return;
    this.paint();
    this.observer = new ResizeObserver(() => this.fit());
    this.observer.observe(main);
    // Manche WebKit-Fassungen rufen in Rahmen ohne Skripte keine Zuhörer auf; dann stehen die Links darunter.
    let heard = false;
    doc.addEventListener("schulpult", () => (heard = true));
    doc.dispatchEvent(new Event("schulpult"));
    this.ready.emit(doc);
    const anchors = [...doc.querySelectorAll<HTMLAnchorElement>("a[href]")];
    if (heard)
      doc.addEventListener("click", (event) => {
        const anchor = (event.target as Element | null)?.closest?.("a[href]");
        if (!anchor) return;
        event.preventDefault();
        this.open(anchor.getAttribute("href")!);
      }, true);
    else {
      this.links = anchors.map((a) => ({ href: a.getAttribute("href")!, text: a.textContent?.trim() || new URL(a.href).hostname }));
      for (const a of anchors) a.removeAttribute("href");
    }
    void this.images(doc);
    this.changes.markForCheck();
  }

  protected open(href: string): void {
    openLink(this.gateway, this.document, href);
  }

  private async images(doc: Document): Promise<void> {
    const current = this.run, slot = limiter();
    await Promise.all([...doc.querySelectorAll<HTMLImageElement>("img[data-src]")].map((img) => slot(async () => {
      const src = img.getAttribute("data-src")!;
      try {
        if (current !== this.run) return;
        const load = /^https:/.test(src) ? this.gateway.eduImage?.(src) : this.localImage?.(src);
        const bytes = await load;
        if (!bytes || bytes.length > MAX_IMAGE_BYTES || current !== this.run) return;
        const type = imageType(bytes);
        if (!type) return;
        img.src = await new Promise<string>((resolve, reject) => {
          const reader = new FileReader();
          reader.onload = () => resolve(String(reader.result));
          reader.onerror = () => reject(reader.error);
          reader.readAsDataURL(new Blob([bytes as BlobPart], { type }));
        });
        img.removeAttribute("data-src");
      } catch {
        // Ohne Bild bleibt der Ersatztext stehen.
      }
    })));
    if (current === this.run) this.fit();
  }
}
