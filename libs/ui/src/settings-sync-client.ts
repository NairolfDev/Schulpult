export interface SyncSettings {
  themeMode: "system" | "light" | "dark";
  languageCode: "system" | "de" | "en";
}

type Key = keyof SyncSettings;
type Entry = { t: number; v: string | null };
const keys: Key[] = ["themeMode", "languageCode"];

function record(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {};
}

/** In-memory Firebase session and Flutter-compatible settings shadow. */
export class SettingsSyncClient {
  private token = "";
  private refreshToken = "";
  private uid = "";
  private expiresAt = 0;
  private shadow: Partial<Record<Key, Entry>> | null = null;
  private generation = 0;
  private session = new AbortController();
  private pending: Partial<Record<Key, Entry>> = {};
  private observed: SyncSettings | null = null;

  private readonly config: { projectId: string; apiKey: string };
  private readonly request: typeof fetch;
  private readonly clock: () => number;

  constructor(
    config: { projectId: string; apiKey: string },
    request: typeof fetch = globalThis.fetch.bind(globalThis),
    clock: () => number = Date.now,
  ) {
    this.config = config;
    this.request = request;
    this.clock = clock;
  }

  disconnect(): void {
    this.generation++;
    this.session.abort();
    this.session = new AbortController();
    this.pending = {};
    this.observed = null;
    this.token = this.refreshToken = this.uid = "";
    this.expiresAt = 0;
    this.shadow = null;
  }

  async connect(
    email: string,
    password: string,
    local: SyncSettings,
  ): Promise<SyncSettings> {
    this.disconnect();
    const generation = this.generation;
    const data = await this.json(
      `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${encodeURIComponent(this.config.apiKey)}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          email: email.trim(),
          password,
          returnSecureToken: true,
        }),
      },
    );
    this.checkGeneration(generation);
    if (
      typeof data.localId !== "string" ||
      typeof data.idToken !== "string" ||
      typeof data.refreshToken !== "string"
    )
      throw new Error("Invalid authentication response");
    this.uid = data.localId;
    this.token = data.idToken;
    this.refreshToken = data.refreshToken;
    this.expiresAt =
      this.clock() + (Number(data.expiresIn) || 3600) * 1000 - 300000;
    return this.sync(local);
  }

  async sync(local: SyncSettings): Promise<SyncSettings> {
    if (!this.uid) throw new Error("Not connected");
    const generation = this.generation;
    for (const key of keys) {
      const v = JSON.stringify(local[key]);
      if (!this.observed) this.pending[key] = { t: 0, v };
      else if (local[key] !== this.observed[key])
        this.pending[key] = { t: this.clock(), v };
    }
    this.observed = { ...local };
    const mine: Partial<Record<Key, Entry>> = {
      ...this.shadow,
      ...this.pending,
    };
    const base = `projects/${encodeURIComponent(this.config.projectId)}/databases/(default)/documents`;
    const name = `${base}/users/${encodeURIComponent(this.uid)}/schulpult/settings`;
    for (let attempt = 0; attempt <= 3; attempt++) {
      const token = await this.getToken(generation);
      const response = await this.send(
        `https://firestore.googleapis.com/v1/${name}`,
        { headers: { Authorization: `Bearer ${token}` } },
      );
      this.checkGeneration(generation);
      const document =
        response.status === 404 ? {} : await this.decode(response);
      const remote: Partial<Record<Key, Entry>> = {};
      for (const key of keys) {
        const field = record(
          record(record(record(document.fields)[key]).mapValue).fields,
        );
        const timestamp = record(field.t).integerValue;
        const value = record(field.v);
        if (
          typeof timestamp === "string" &&
          (typeof value.stringValue === "string" || value.nullValue === null)
        ) {
          const t = Number(timestamp);
          if (Number.isSafeInteger(t))
            remote[key] = {
              t,
              v:
                typeof value.stringValue === "string"
                  ? value.stringValue
                  : null,
            };
        }
      }
      const merged = { ...remote };
      for (const key of keys)
        if (mine[key] && (!remote[key] || mine[key]!.t > remote[key]!.t))
          merged[key] = mine[key];
      const changed = keys.filter(
        (key) =>
          merged[key] &&
          (merged[key]!.t !== remote[key]?.t ||
            merged[key]!.v !== remote[key]?.v),
      );
      if (changed.length) {
        const fields: Record<string, unknown> = {};
        for (const key of changed) {
          const entry = merged[key]!;
          fields[key] = {
            mapValue: {
              fields: {
                t: { integerValue: String(entry.t) },
                v:
                  entry.v === null
                    ? { nullValue: null }
                    : { stringValue: entry.v },
              },
            },
          };
        }
        try {
          await this.json(
            `https://firestore.googleapis.com/v1/${base}:commit`,
            {
              method: "POST",
              headers: {
                Authorization: `Bearer ${token}`,
                "Content-Type": "application/json",
              },
              body: JSON.stringify({
                writes: [
                  {
                    update: { name, fields },
                    updateMask: {
                      fieldPaths: changed.map((key) => `\`${key}\``),
                    },
                    currentDocument:
                      typeof document.updateTime === "string"
                        ? { updateTime: document.updateTime }
                        : { exists: false },
                  },
                ],
              }),
            },
          );
        } catch (error) {
          this.checkGeneration(generation);
          if (
            attempt < 3 &&
            error instanceof SyncError &&
            ["FAILED_PRECONDITION", "ALREADY_EXISTS", "ABORTED"].includes(
              error.code,
            )
          )
            continue;
          throw error;
        }
      }
      this.checkGeneration(generation);
      const result = { ...local };
      for (const key of keys) {
        try {
          const value = JSON.parse(merged[key]?.v ?? "null");
          if (
            key === "themeMode" &&
            ["system", "light", "dark"].includes(value)
          )
            result.themeMode = value;
          if (key === "languageCode" && ["system", "de", "en"].includes(value))
            result.languageCode = value;
        } catch {
          /* Preserve local value for unknown wire data. */
        }
      }
      this.shadow = merged;
      this.pending = {};
      this.observed = { ...result };
      return result;
    }
    throw new Error("Sync conflict");
  }

  private checkGeneration(generation: number): void {
    if (generation !== this.generation) throw new Error("Sync disconnected");
  }

  private async getToken(generation: number): Promise<string> {
    if (this.token && this.clock() < this.expiresAt) return this.token;
    const data = await this.json(
      `https://securetoken.googleapis.com/v1/token?key=${encodeURIComponent(this.config.apiKey)}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({
          grant_type: "refresh_token",
          refresh_token: this.refreshToken,
        }).toString(),
      },
    );
    this.checkGeneration(generation);
    if (typeof data.id_token !== "string")
      throw new Error("Invalid refresh response");
    this.token = data.id_token;
    if (typeof data.refresh_token === "string")
      this.refreshToken = data.refresh_token;
    this.expiresAt =
      this.clock() + (Number(data.expires_in) || 3600) * 1000 - 300000;
    return this.token;
  }

  private async send(url: string, init: RequestInit): Promise<Response> {
    const session = this.session;
    const controller = new AbortController();
    const abort = () => controller.abort();
    session.signal.addEventListener("abort", abort, { once: true });
    if (session.signal.aborted) abort();
    const timer = setTimeout(abort, 20_000);
    try {
      return await this.request(url, {
        ...init,
        signal: controller.signal,
        redirect: "error",
        cache: "no-store",
        credentials: "omit",
        referrerPolicy: "no-referrer",
      });
    } finally {
      clearTimeout(timer);
      session.signal.removeEventListener("abort", abort);
    }
  }

  private async json(
    url: string,
    init: RequestInit,
  ): Promise<Record<string, unknown>> {
    return this.decode(await this.send(url, init));
  }

  private async decode(response: Response): Promise<Record<string, unknown>> {
    let data: Record<string, unknown>;
    try {
      data = record(await response.json());
    } catch {
      throw new Error("Invalid sync response");
    }
    if (!response.ok) {
      const error = record(data.error);
      const code =
        typeof error.status === "string"
          ? error.status
          : String(error.message || response.status).split(" ")[0];
      throw new SyncError(code);
    }
    return data;
  }
}

class SyncError extends Error {
  readonly code: string;
  constructor(code: string) {
    super("Sync request failed");
    this.code = code;
  }
}
