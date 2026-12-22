import { CommonModule } from "@angular/common";
import { Component, EventEmitter, Input, Output, booleanAttribute } from "@angular/core";
import { DayList } from "./day-list";
import type { Lesson } from "./gateway";
import { LOOKS, LOOK_KEYS, lookVars, type Look, type LookMode } from "./looks";
import { NowBlock } from "./now-block";
import { shellWords } from "./shell-words";

const sample = (startTime: number, endTime: number, code: string, longName: string, room: string, teacher: string): Lesson => ({
  id: startTime,
  date: 20261215,
  startTime,
  endTime,
  subjects: [{ name: code, longName }],
  rooms: [{ name: room }],
  teachers: [{ name: teacher }],
});
const names = {
  de: ["Mathematik", "Geografie", "Englisch", "Deutsch"],
  en: ["Mathematics", "Geography", "English", "German"],
};
const day = (language: "de" | "en"): Lesson[] => {
  const [am, ggp, e, d] = names[language];
  return [
    sample(955, 1045, "GGP", ggp, "112", "Bauer"),
    sample(1045, 1135, "AM", am, "112", "Mayr"),
    sample(1145, 1235, "E", e, "204", "Huber"),
    sample(1235, 1325, "D", d, "112", "Gruber"),
  ];
};

/** Auswahl des Looks: drei Vorschauen aus den echten Bausteinen mit Beispieldaten. */
@Component({
  selector: "look-picker",
  standalone: true,
  imports: [CommonModule, NowBlock, DayList],
  template: `
    <ul class="looks" [class.compact]="compact">
      <li *ngFor="let look of keys" [class.on]="look === current">
        <div class="view paper" [attr.data-look]="look" [style]="vars[mode][look]" [class.view-dark]="mode !== 'light'" inert aria-hidden="true">
          <now-block joined [look]="look" [dark]="mode !== 'light'" [language]="language" [now]="now" [lessons]="lessons[language]" />
          <day-list [look]="look" [dark]="mode !== 'light'" [language]="language" [now]="now" [lessons]="lessons[language]" />
        </div>
        <div class="about">
          <h3>{{ looks[look].name[language] }}</h3>
          <p>{{ looks[look].claim[language] }}</p>
          <button type="button" [attr.aria-pressed]="look === current" [attr.aria-label]="looks[look].name[language] + ': ' + u.lookTake" (click)="picked.emit(look)">
            {{ look === current ? u.lookCurrent : u.lookTake }}
          </button>
        </div>
      </li>
    </ul>
  `,
  styles: `
    :host { display: block; min-width: 0; max-width: 100%; }
    .looks { display: grid; gap: 20px; margin: 0; padding: 0; list-style: none; text-align: left; }
    li { display: flex; flex-direction: column; min-width: 0; border: 2px solid var(--line); border-radius: var(--r-card); background: var(--panel); color: var(--ink); overflow: hidden; }
    li.on { border-color: var(--accent); }
    .view { --pad-x: 16px; height: 27rem; padding: 20px 16px 0; overflow: clip; background-color: var(--bg); color: var(--ink); }
    .view[data-look="heft"] { padding-left: 42px; }
    .view[data-look="block"] day-list { display: block; margin: 0 -16px; }
    .view:not([data-look="block"]) now-block { display: block; margin-bottom: 14px; }
    .about { display: grid; gap: 4px; padding: 16px; border-top: 2px solid var(--line); }
    h3, p { margin: 0; }
    h3 { font-size: 1.25rem; font-weight: var(--w-strong); }
    p { color: var(--muted); font-size: 0.9375rem; }
    button { margin-top: 10px; padding: 10px 18px; border: 0; border-radius: var(--r-control); background: var(--accent); color: var(--on-accent); font: inherit; font-weight: var(--w-strong); cursor: pointer; }
    li.on button { background: var(--soft); color: var(--ink); }
    @media (min-width: 840px) {
      .looks { grid-template-columns: repeat(3, minmax(0, 1fr)); }
    }
    .compact { grid-template-columns: repeat(3, minmax(min(18.5rem, 88%), 1fr)); overflow-x: auto; scroll-snap-type: x proximity; }
    @media (min-width: 840px) { .compact { grid-template-columns: repeat(3, minmax(13.5rem, 1fr)); gap: 12px; } }
    .compact li { scroll-snap-align: start; }
    .compact .view { height: 20rem; }
  `,
})
export class LookPicker {
  @Input({ required: true }) language!: "de" | "en";
  @Input({ required: true }) mode!: LookMode;
  /** Der geltende Look; fehlt bei der ersten Auswahl. */
  @Input() current?: Look;
  @Input({ transform: booleanAttribute }) compact = false;
  @Output() readonly picked = new EventEmitter<Look>();

  readonly keys = LOOK_KEYS;
  readonly looks = LOOKS;
  readonly now = new Date(2026, 11, 15, 10, 20);
  readonly lessons = { de: day("de"), en: day("en") };
  readonly vars = {
    light: this.varsOf("light"),
    dark: this.varsOf("dark"),
    amoled: this.varsOf("amoled"),
  };
  private varsOf(mode: LookMode): Record<Look, Record<string, string>> {
    return { linie: lookVars("linie", mode), heft: lookVars("heft", mode), block: lookVars("block", mode) };
  }
  get u() {
    return shellWords[this.language];
  }
}
