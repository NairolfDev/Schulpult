/** Die drei Looks: Werte aus spec/fixtures/looks.json (der Test vergleicht beide), Regeln aus docs/native/DESIGN.md. */
export type Look = "linie" | "heft" | "block";
export type LookMode = "light" | "dark" | "amoled";
type Colors = Record<string, string>;
export type Pair = readonly [fill: string, on: string];
interface LookValues {
  name: { de: string; en: string };
  claim: { de: string; en: string };
  font: { title: string; body: string; titleWeight: number; strongWeight: number; titleWidth?: number };
  radius: { card: number; control: number; tile: number };
  light: Colors;
  dark: Colors;
  /** Liegt über `dark`. */
  amoled: Colors;
  subjects: { light: Pair[]; dark: Pair[] };
}

export const LOOKS: Record<Look, LookValues> = {
  linie: {
    name: {de: "Linienplan", en: "Transit line"},
    claim: {de: "Dein Tag als Linie mit Stationen", en: "Your day as a line with stops"},
    font: { title: "Overpass", body: "Overpass", titleWeight: 900, strongWeight: 800 },
    radius: { card: 6, control: 6, tile: 0 },
    light: {
      canvas: "#FFFFFF", surface: "#F3F5F7", nested: "#E6EAEE", border: "#D3D9DF", text1: "#0F1419", text2: "#46515C",
      accent: "#0A4FD6", onAccent: "#FFFFFF", header: "#FFD000", onHeader: "#0F1419", nav: "#0F1419", onNav: "#D4DAE0",
      navActive: "#FFD000", onNavActive: "#0F1419", now: "#FFD000", onNow: "#0F1419", past: "#AAB3BC", cancelled: "#B3140D",
      substitution: "#A84300", roomChange: "#8A5A00", exam: "#B3155F", homework: "#0369A1", success: "#0B7A36",
    },
    dark: {
      canvas: "#12171C", surface: "#1C232A", nested: "#28313A", border: "#38434E", text1: "#F4F6F8", text2: "#B3BEC8",
      accent: "#7FB2FF", onAccent: "#0B1420", header: "#FFD000", onHeader: "#0F1419", nav: "#1C232A", onNav: "#C3CCD4",
      navActive: "#FFD000", onNavActive: "#0F1419", now: "#FFD000", onNow: "#0F1419", past: "#56626D", cancelled: "#FF8A80",
      substitution: "#FFA45C", roomChange: "#FFD166", exam: "#FF8FB8", homework: "#6CC7F5", success: "#6FD98F",
    },
    amoled: {
      canvas: "#000000", surface: "#0E1216", nested: "#1A2026", border: "#2B343D", nav: "#0E1216",
    },
    subjects: {
      light: [["#E2231A", "#FFFFFF"], ["#0A4FD6", "#FFFFFF"], ["#00803F", "#FFFFFF"], ["#EE6A00", "#0F1419"], ["#0A74B3", "#FFFFFF"], ["#CF2468", "#FFFFFF"], ["#007F6C", "#FFFFFF"], ["#8A5A2B", "#FFFFFF"], ["#5B6670", "#FFFFFF"]],
      dark: [["#FF6B62", "#0F1419"], ["#6FA3FF", "#0F1419"], ["#4CCB85", "#0F1419"], ["#FF9A45", "#0F1419"], ["#58BDF2", "#0F1419"], ["#FF7FAE", "#0F1419"], ["#3FD0BB", "#0F1419"], ["#D3A06C", "#0F1419"], ["#A9B5C0", "#0F1419"]],
    },
  },
  heft: {
    name: {de: "Schulheft", en: "Exercise book"},
    claim: {de: "Kariertes Papier und bunte Hefteinbände", en: "Squared paper and coloured covers"},
    font: { title: "Playpen Sans", body: "Atkinson Hyperlegible", titleWeight: 700, strongWeight: 700 },
    radius: { card: 6, control: 8, tile: 6 },
    light: {
      canvas: "#FCFDFD", gridLine: "#D3E4F0", margin: "#E4888A", surface: "#FFFFFF", nested: "#E8F0F7", border: "#9FB7CC",
      text1: "#14233A", text2: "#41526B", accent: "#1F66AD", onAccent: "#FFFFFF", header: "#FCFDFD", onHeader: "#14233A",
      nav: "#24456E", onNav: "#DBE7F3", navActive: "#FCFDFD", onNavActive: "#14233A", now: "#1F66AD", onNow: "#FFFFFF",
      note: "#FFE98A", onNote: "#14233A", ruler: "#F6CF5A", rulerPast: "#E3AB1C", onRuler: "#3B2A05", past: "#5F7084",
      cancelled: "#A3201A", substitution: "#A34100", roomChange: "#805300", exam: "#A81C5A", homework: "#0B5F8F",
      success: "#2F6B1A",
    },
    dark: {
      canvas: "#16243A", gridLine: "#22344F", margin: "#8C4650", surface: "#1E3050", nested: "#294064", border: "#45608A",
      text1: "#F3F6FA", text2: "#B9C8DC", accent: "#8FC1F2", onAccent: "#0E1B2E", header: "#16243A", onHeader: "#F3F6FA",
      nav: "#0E1B2E", onNav: "#B9C8DC", navActive: "#F3F6FA", onNavActive: "#14233A", now: "#2A74BF", onNow: "#FFFFFF",
      note: "#F2D869", onNote: "#14233A", ruler: "#F0C74C", rulerPast: "#D49C16", onRuler: "#3B2A05", past: "#52647F",
      cancelled: "#FF9A92", substitution: "#FFAE73", roomChange: "#FFD37A", exam: "#FF9DC0", homework: "#8FD0F5",
      success: "#9BD982",
    },
    amoled: {
      canvas: "#000000", gridLine: "#101A29", margin: "#5A2C33", surface: "#0D1624", nested: "#182539", border: "#30435F",
      header: "#000000", nav: "#070D17",
    },
    subjects: {
      light: [["#C8322B", "#FFFFFF"], ["#24456E", "#FFFFFF"], ["#F2B90F", "#14233A"], ["#0B7F74", "#FFFFFF"], ["#7A4A21", "#FFFFFF"], ["#3C7D22", "#FFFFFF"], ["#1F66AD", "#FFFFFF"], ["#B54C06", "#FFFFFF"], ["#A3264F", "#FFFFFF"]],
      dark: [["#C8322B", "#FFFFFF"], ["#3A639A", "#FFFFFF"], ["#F2B90F", "#14233A"], ["#0B7F74", "#FFFFFF"], ["#8A5629", "#FFFFFF"], ["#3C7D22", "#FFFFFF"], ["#2A74BF", "#FFFFFF"], ["#B54C06", "#FFFFFF"], ["#B02F59", "#FFFFFF"]],
    },
  },
  block: {
    name: {de: "Farbblöcke", en: "Colour blocks"},
    claim: {de: "Die aktuelle Stunde füllt den Bildschirm", en: "The current lesson fills the screen"},
    font: { title: "Archivo", body: "Archivo", titleWeight: 900, strongWeight: 800, titleWidth: 125 },
    radius: { card: 0, control: 14, tile: 0 },
    light: {
      canvas: "#FFFFFF", surface: "#F1F3F2", nested: "#E2E6E4", border: "#CDD3D0", text1: "#101312", text2: "#4A524F",
      accent: "#1A55E3", onAccent: "#FFFFFF", header: "#FFFFFF", onHeader: "#101312", nav: "#101312", onNav: "#C3CAC7",
      navActive: "#FFFFFF", onNavActive: "#101312", now: "#FF6B3D", onNow: "#2A0C02", past: "#D5DAD8", cancelled: "#B3190F",
      substitution: "#A84300", roomChange: "#855600", exam: "#B3155F", homework: "#05659A", success: "#17743A",
    },
    dark: {
      canvas: "#101312", surface: "#1B1F1E", nested: "#2A302E", border: "#3C4441", text1: "#FFFFFF", text2: "#C3CAC7",
      accent: "#8AB0FF", onAccent: "#0B1430", header: "#101312", onHeader: "#FFFFFF", nav: "#101312", onNav: "#C3CAC7",
      navActive: "#FFFFFF", onNavActive: "#101312", now: "#FF6B3D", onNow: "#2A0C02", past: "#2A302E", cancelled: "#FF9A8A",
      substitution: "#FFAE73", roomChange: "#FFD23F", exam: "#FF8FAE", homework: "#5CC8FF", success: "#7FDD9A",
    },
    amoled: {
      canvas: "#000000", surface: "#101312", nested: "#1D2220", border: "#303735", header: "#000000", nav: "#000000",
    },
    subjects: {
      light: [["#FF6B3D", "#2A0C02"], ["#19C2A5", "#06231E"], ["#FFD23F", "#2A2000"], ["#1F5CF0", "#FFFFFF"], ["#FF8FAE", "#33050F"], ["#5CC8FF", "#04202E"], ["#B7E34A", "#1C2603"], ["#D8D1C0", "#1F1C14"], ["#E5484D", "#2A0204"]],
      dark: [["#FF6B3D", "#2A0C02"], ["#19C2A5", "#06231E"], ["#FFD23F", "#2A2000"], ["#1F5CF0", "#FFFFFF"], ["#FF8FAE", "#33050F"], ["#5CC8FF", "#04202E"], ["#B7E34A", "#1C2603"], ["#E9E4D8", "#1F1C14"], ["#E5484D", "#2A0204"]],
    },
  },
};
export const LOOK_KEYS = Object.keys(LOOKS) as Look[];

/** Unbekanntes und Fehlendes ergibt den Linienplan. */
export const lookOf = (value: unknown): Look => (LOOK_KEYS.includes(value as Look) ? (value as Look) : "linie");

export const lookColors = (look: Look, mode: LookMode): Colors =>
  mode === "light" ? LOOKS[look].light : mode === "dark" ? LOOKS[look].dark : { ...LOOKS[look].dark, ...LOOKS[look].amoled };

/** Rollen, die schon vor den Looks eine Variable hatten; alle anderen heißen wie ihre Rolle (`--on-header`). */
const NAMES: Record<string, string> = {
  canvas: "--bg", surface: "--panel", nested: "--soft", border: "--line", text1: "--ink", text2: "--muted",
  cancelled: "--k-cancelled", substitution: "--k-substitution", roomChange: "--k-roomChange", exam: "--k-exam", homework: "--k-homework",
};
export const roleVar = (role: string): string => NAMES[role] ?? "--" + role.replace(/[A-Z]/g, (c) => "-" + c.toLowerCase());

/** Alle CSS-Variablen eines Looks. */
export function lookVars(look: Look, mode: LookMode): Record<string, string> {
  const { font, radius } = LOOKS[look];
  const colors = lookColors(look, mode);
  const vars: Record<string, string> = {};
  for (const [role, value] of Object.entries(colors)) vars[roleVar(role)] = value;
  return {
    ...vars,
    // Eine dritte, blassere Textfarbe gibt es nicht mehr.
    "--tertiary": colors["text2"],
    // Rote Marke am gelben Lineal, auch im Dunkeln das kräftige Rot.
    "--ruler-mark": lookColors(look, "light")["cancelled"],
    "--k-additional": colors["accent"],
    "--k-special": colors["accent"],
    "--r-card": `${radius.card}px`,
    "--r-control": `${radius.control}px`,
    "--r-tile": `${radius.tile}px`,
    // Der breite Titelschnitt ist eine eigene Schriftdatei.
    "--font-title": `"${font.titleWidth ? `${font.title} Expanded` : font.title}", "${font.body}", system-ui, sans-serif`,
    "--font-body": `"${font.body}", system-ui, sans-serif`,
    "--w-title": String(font.titleWeight),
    "--w-strong": String(font.strongWeight),
  };
}

/** FNV-1a over UTF-16 code units, identical to the Flutter `_fnv1a`. */
export function fnv1a(input: string): number {
  let hash = 0x811c9dc5;
  for (let i = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash;
}

/** Stable colour index of a subject; without a subject it is 7, as before. */
export function subjectHue(subject: string): number {
  const key = subject.trim().toUpperCase();
  return key ? fnv1a(key) % 9 : 7;
}

const channels = (hex: string): number[] => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);
export function luminance(hex: string): number {
  const [r, g, b] = channels(hex).map((c) => (c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
export function contrast(a: string, b: string): number {
  const [low, high] = [luminance(a), luminance(b)].sort((x, y) => x - y);
  return (high + 0.05) / (low + 0.05);
}
/** Farbton zwischen 240° und 325°; reines Grau hat keinen. */
export function isPurple(hex: string): boolean {
  const [r, g, b] = channels(hex);
  const max = Math.max(r, g, b);
  const range = max - Math.min(r, g, b);
  if (!range) return false;
  const sector = max === r ? (g - b) / range + 6 : max === g ? (b - r) / range + 2 : (r - g) / range + 4;
  const hue = (sector % 6) * 60;
  return hue >= 240 && hue <= 325;
}

/** Füllung und Text darauf. Eine eigene Farbe (`RRGGBB`, auch mit `#`) hat Vorrang, außer sie ist lila oder unlesbar geschrieben. */
export function subjectPair(look: Look, dark: boolean, subject: string, custom?: string | null): Pair {
  const own = /^#?([0-9a-f]{6})$/i.exec(custom?.trim() ?? "")?.[1];
  if (own && !isPurple(`#${own}`)) {
    const fill = `#${own.toUpperCase()}`;
    return [fill, contrast(fill, "#000000") >= contrast(fill, "#FFFFFF") ? "#000000" : "#FFFFFF"];
  }
  return LOOKS[look].subjects[dark ? "dark" : "light"][subjectHue(subject)];
}

/** Vergangener Anteil der laufenden Stunde: bis 10 % dunkler, aber nur so weit, wie der Text lesbar bleibt. */
export function pastFill([fill, on]: Pair): string {
  for (let share = 0.1; share > 0; share -= 0.01) {
    const darker = "#" + channels(fill).map((c) => Math.round(c * 255 * (1 - share)).toString(16).padStart(2, "0")).join("");
    if (contrast(darker, on) >= 4.5) return darker;
  }
  return fill;
}

/** Farben eines Fachs als CSS-Variablen für Kacheln, Linien und Bänder. */
export function subjectVars(look: Look, dark: boolean, subject: string, custom?: string | null): Record<string, string> {
  const [fill, on] = subjectPair(look, dark, subject, custom);
  return { "--fill": fill, "--on-fill": on };
}

// --- Farben vor den Looks. Nur noch der bestehende Test in shell-model.test.mts benutzt sie.
const OLD_HUES: [string, string, string, string][] = [
  // light stripe, light text, dark stripe, dark text
  ["#2563EB", "#1E3A8A", "#60A5FA", "#BFDBFE"],
  ["#0284C7", "#0C4A6E", "#38BDF8", "#BAE6FD"],
  ["#0891B2", "#164E63", "#22D3EE", "#A5F3FC"],
  ["#0D9488", "#134E4A", "#2DD4BF", "#99F6E4"],
  ["#059669", "#064E3B", "#34D399", "#A7F3D0"],
  ["#16A34A", "#14532D", "#4ADE80", "#BBF7D0"],
  ["#65A30D", "#365314", "#A3E635", "#D9F99D"],
  ["#475569", "#1E293B", "#94A3B8", "#E2E8F0"],
  ["#78716C", "#292524", "#A8A29E", "#E7E5E4"],
];
export function subjectColors(subject: string, dark: boolean): { stripe: string; text: string } {
  const hue = OLD_HUES[subjectHue(subject)];
  return dark ? { stripe: hue[2], text: hue[3] } : { stripe: hue[0], text: hue[1] };
}
