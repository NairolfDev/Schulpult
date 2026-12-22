import list from "./calls.json" with { type: "json" };

/** Erlaubte Aufrufe für Web und Desktop; der Rust-Teil liest dieselbe Datei. */
export const calls: Record<"eduRead" | "eduWrite" | "eduDenied" | "untisRead" | "untisWrite", string[]> = list;

export type CallParams = Record<string, string | number>;
/** `uncertain`: ein Schreibaufruf, dessen Antwort verloren ging. `moodle`: klar abgelehnt, `detail` ist der Hinweis von Moodle. */
export type CallKind = "input" | "auth" | "permission" | "network" | "response" | "uncertain" | "moodle";
export interface CallFailure {
  kind: CallKind;
  code: string;
  detail: string;
}

const KINDS: CallKind[] = ["input", "auth", "permission", "network", "response", "uncertain", "moodle"];
const SHORT: Record<string, CallKind> = { edu_auth: "auth", edu_denied: "permission", edu_network: "network", edu_unavailable: "network" };

/** Fehler beider Gateways: im Browser ein Objekt mit `kind`, am Desktop ein Objekt oder ein Kurztext. */
export function callFailure(error: unknown): CallFailure {
  const of = (typeof error === "string" ? { kind: error } : (error ?? {})) as { kind?: unknown; code?: unknown; detail?: unknown; message?: unknown };
  const name = String(of.kind ?? of.message ?? "");
  return {
    kind: KINDS.find((kind) => kind === name) ?? SHORT[name] ?? "response",
    code: typeof of.code === "string" ? of.code : "",
    detail: typeof of.detail === "string" ? of.detail : "",
  };
}

/** `{id}` steht für eine Zahl; Abfragen und Pfadsprünge passen nie. */
export function allowed(patterns: string[], path: string): boolean {
  const parts = path.split("/");
  return patterns.some((pattern) => {
    const want = pattern.split("/");
    return want.length === parts.length && want.every((part, i) => (part === "{id}" ? /^[1-9]\d{0,17}$/.test(parts[i]) : part === parts[i]));
  });
}
