export const RELEASES_API = "https://api.github.com/repos/NairolfDev/Schulpult/releases/latest";
const PAGE_PREFIX = "https://github.com/NairolfDev/Schulpult/releases/";

export interface ReleaseNotice {
  tag: string;
  url: string;
}

/** `v2.1.0`, `2.1.0+20100`, `2.1.0-beta.1`; a pre-release sorts before its final version. */
function parse(text: string): { n: number[]; pre: string } | null {
  const m = /^v?(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:-([0-9A-Za-z.-]+))?(?:\+.*)?$/.exec(text.trim());
  return m ? { n: [+m[1], +(m[2] ?? 0), +(m[3] ?? 0)], pre: m[4] ?? "" } : null;
}

export function isNewerVersion(candidate: string, current: string): boolean {
  const a = parse(candidate), b = parse(current);
  if (!a || !b) return false;
  for (let i = 0; i < 3; i++) if (a.n[i] !== b.n[i]) return a.n[i] > b.n[i];
  if (a.pre === b.pre) return false;
  if (!a.pre) return true;
  if (!b.pre) return false;
  return a.pre > b.pre;
}

/**
 * Reads a GitHub `releases/latest` answer. Only the version and the release
 * page of this repository are taken over; nothing is downloaded or installed.
 */
export function newerRelease(body: unknown, current: string): ReleaseNotice | null {
  const r = body && typeof body === "object" ? (body as Record<string, unknown>) : {};
  const tag = typeof r["tag_name"] === "string" ? r["tag_name"] : "";
  const url = typeof r["html_url"] === "string" ? r["html_url"] : "";
  if (r["draft"] === true || r["prerelease"] === true) return null;
  if (!url.startsWith(PAGE_PREFIX) || /[\s"'<>`\\]/.test(url)) return null;
  return isNewerVersion(tag, current) ? { tag, url } : null;
}

/** The native apps have their own version line: only releases tagged `native-…` count. */
export const NATIVE_TAG_PREFIX = "native-";
export const NATIVE_RELEASES_API =
  "https://api.github.com/repos/NairolfDev/Schulpult/releases?per_page=30";

/** Newest `native-` release of a releases list that is newer than `current`; without any, no notice. */
export function newerNativeRelease(body: unknown, current: string): ReleaseNotice | null {
  if (!Array.isArray(body)) return null;
  let best: ReleaseNotice | null = null;
  for (const item of body) {
    const r = item && typeof item === "object" ? (item as Record<string, unknown>) : {};
    const tag = typeof r["tag_name"] === "string" ? r["tag_name"] : "";
    if (!tag.startsWith(NATIVE_TAG_PREFIX)) continue;
    const version = tag.slice(NATIVE_TAG_PREFIX.length);
    const notice = newerRelease({ ...r, tag_name: version }, current);
    if (notice && (!best || isNewerVersion(notice.tag, best.tag.slice(NATIVE_TAG_PREFIX.length))))
      best = { tag, url: notice.url };
  }
  return best;
}
