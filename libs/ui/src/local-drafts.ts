const MAX_ENTRIES = 100;

/**
 * Entwürfe für Nachrichten und Testantworten, nur auf diesem Gerät und je Profil. Sie überstehen Neustart und
 * „Zwischenspeicher leeren“; gelöscht wird erst nach bestätigtem Senden.
 */
export class LocalDrafts {
  private readonly key: string;
  private readonly storage?: Storage;

  constructor(profile: string, storage?: Storage) {
    this.key = `schulpult.drafts.v1.${profile}`;
    this.storage = storage;
  }

  private read(): Record<string, { value: unknown; at: number }> {
    try {
      const data = JSON.parse(this.storage?.getItem(this.key) ?? "{}");
      return data && typeof data === "object" && !Array.isArray(data) ? data : {};
    } catch {
      return {};
    }
  }

  get<T>(id: string): T | undefined {
    const all = this.read();
    return Object.hasOwn(all, id) ? (all[id]?.value as T) : undefined;
  }

  /** `null` löscht. false: der Speicher des Geräts ist voll oder gesperrt. */
  set(id: string, value: unknown): boolean {
    const all = this.read();
    if (value === null) delete all[id];
    else all[id] = { value, at: Date.now() };
    for (const old of Object.keys(all).sort((a, b) => all[b].at - all[a].at).slice(MAX_ENTRIES)) delete all[old];
    try {
      if (Object.keys(all).length) this.storage?.setItem(this.key, JSON.stringify(all));
      else this.storage?.removeItem(this.key);
      return !!this.storage;
    } catch {
      return false;
    }
  }
}
