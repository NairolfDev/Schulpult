export type ShortcutCommand =
  | { kind: "go"; view: string }
  | { kind: "refresh" | "print-excuse" | "shortcuts" | "settings" | "check-update" | "today" | "search" }
  | { kind: "week"; offset: -1 | 1 };

export interface KeyInput {
  key: string;
  ctrlKey?: boolean;
  metaKey?: boolean;
  altKey?: boolean;
  /** True while a text field, select or editor has the focus. */
  typing?: boolean;
}

/** Same plain-key shortcuts as the Flutter app; modified keys belong to the desktop menu. */
export function shortcutFor(input: KeyInput, views: readonly string[]): ShortcutCommand | null {
  if ((input.ctrlKey || input.metaKey) && !input.altKey && input.key.toLowerCase() === "k") return { kind: "search" };
  if (input.typing || input.ctrlKey || input.metaKey || input.altKey) return null;
  const { key } = input;
  if (/^[1-9]$/.test(key)) {
    const view = views[Number(key) - 1];
    return view ? { kind: "go", view } : null;
  }
  switch (key) {
    case "r":
    case "R":
      return { kind: "refresh" };
    case "p":
    case "P":
      return { kind: "print-excuse" };
    case "t":
    case "T":
      return { kind: "today" };
    case "/":
      return { kind: "search" };
    case "?":
      return { kind: "shortcuts" };
    case "[":
      return { kind: "week", offset: -1 };
    case "]":
      return { kind: "week", offset: 1 };
    default:
      return null;
  }
}

/** Commands sent by the native menu of the desktop app, e.g. `go:settings`. */
export function menuCommand(id: string): ShortcutCommand | null {
  const [kind, arg] = id.split(":");
  if (kind === "go" && arg) return { kind: "go", view: arg };
  if (kind === "week" && (arg === "-1" || arg === "1")) return { kind: "week", offset: Number(arg) as -1 | 1 };
  return ["refresh", "print-excuse", "shortcuts", "settings", "check-update", "today", "search"].includes(kind) && !arg
    ? ({ kind } as ShortcutCommand)
    : null;
}
