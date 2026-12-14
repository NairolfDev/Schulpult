const MAX_ENTRIES = 50;
const MAX_TEXT = 100_000;

interface Stored {
  [key: string]: { text: string; savedAt: number };
}

/**
 * Local-only text drafts for Eduvidual assignments. They survive restarts and
 * cache clearing, are scoped by profile and account, and are never sent
 * anywhere by this class. Submitting stays an explicit user action.
 */
export class EduDraftStore {
  private readonly key: string;
  private readonly storage?: Storage;

  constructor(profile: string, storage?: Storage) {
    this.storage = storage;
    this.key = `schulpult.eduDrafts.v1.${profile}`;
  }

  private read(): Stored {
    try {
      const data = JSON.parse(this.storage?.getItem(this.key) ?? "{}");
      return data && typeof data === "object" && !Array.isArray(data) ? data : {};
    } catch {
      return {};
    }
  }

  private static id(account: string, courseId: number, assignmentId: number) {
    return `${account}\n${courseId}:${assignmentId}`;
  }

  get(account: string, courseId: number, assignmentId: number): string | undefined {
    const entry = this.read()[EduDraftStore.id(account, courseId, assignmentId)];
    return typeof entry?.text === "string" ? entry.text : undefined;
  }

  /** Stores the text; an empty text removes the draft. */
  set(account: string, courseId: number, assignmentId: number, text: string): void {
    const id = EduDraftStore.id(account, courseId, assignmentId);
    const data = this.read();
    if (text) data[id] = { text: text.slice(0, MAX_TEXT), savedAt: Date.now() };
    else delete data[id];
    const oldest = Object.keys(data).sort((a, b) => data[b].savedAt - data[a].savedAt);
    for (const key of oldest.slice(MAX_ENTRIES)) delete data[key];
    this.write(data);
  }

  remove(account: string, courseId: number, assignmentId: number): void {
    this.set(account, courseId, assignmentId, "");
  }

  private write(data: Stored): void {
    try {
      if (Object.keys(data).length) this.storage?.setItem(this.key, JSON.stringify(data));
      else this.storage?.removeItem(this.key);
    } catch {
      // A full or disabled storage must not interrupt typing.
    }
  }
}
