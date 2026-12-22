import { callFailure } from "./calls.ts";

export type Lang = "de" | "en";

/** Texte, die sich die neuen Ansichten teilen. */
export const superWords = {
  de: {
    loading: "Wird geladen …",
    retry: "Erneut versuchen",
    denied: "Von der Schule nicht freigegeben.",
    offline: "Keine Verbindung.",
    needsOnline: "Dafür brauchst du eine Verbindung und eine Anmeldung.",
    uncertain: "Unklar, ob es angekommen ist. Der Stand wird neu geladen; sende nicht gleich noch einmal.",
    auth: "Die Anmeldung ist abgelaufen. Bitte melde dich neu an.",
    failed: "Das hat nicht geklappt.",
    cancel: "Abbrechen",
    back: "Zurück",
    send: "Senden",
    sending: "Wird gesendet …",
    sent: "Gesendet.",
    openBrowser: "Im Browser öffnen",
    empty: "Keine Einträge.",
    draftKept: "Entwurf nur auf diesem Gerät",
    draftFailed: "Der Entwurf kann auf diesem Gerät nicht gespeichert werden.",
    unsaved: "Nicht aktualisiert",
    links: "Links",
  },
  en: {
    loading: "Loading …",
    retry: "Try again",
    denied: "Not made available by the school.",
    offline: "No connection.",
    needsOnline: "This needs a connection and a sign-in.",
    uncertain: "It is unclear whether it arrived. The status is being reloaded; do not send it again right away.",
    auth: "Your sign-in has expired. Please sign in again.",
    failed: "That did not work.",
    cancel: "Cancel",
    back: "Back",
    send: "Send",
    sending: "Sending …",
    sent: "Sent.",
    openBrowser: "Open in browser",
    empty: "No entries.",
    draftKept: "Draft on this device only",
    draftFailed: "The draft cannot be saved on this device.",
    unsaved: "Not refreshed",
    links: "Links",
  },
};

/** Satz zu einem Fehler; Hinweise von Moodle kommen im Wortlaut. */
export function failureText(error: unknown, lang: Lang): string {
  const { kind, detail } = callFailure(error);
  const t = superWords[lang];
  if (kind === "moodle" && detail) return detail;
  return kind === "permission" ? t.denied : kind === "network" ? t.offline : kind === "uncertain" ? t.uncertain : kind === "auth" ? t.auth : t.failed;
}
