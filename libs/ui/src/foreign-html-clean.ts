import { EDU_SITE, webLink } from "./edu-course.ts";

/**
 * Fremdes HTML (Seiten, Fragen, Nachrichten) für einen Rahmen ohne Skripte: nichts darin lädt selbst etwas nach.
 * Bilder von Eduvidual behalten ihre Adresse nur in `data-src`; die App holt sie und setzt `data:` ein.
 */
const REMOVED = "script,style,link,meta,base,title,template,noscript,object,embed,applet,frame,frameset,svg,math annotation-xml";
/** Rahmen, Film und Ton: nur als Link, der im Browser aufgeht. */
const MEDIA = "iframe,video,audio";
const STYLES = ["width", "max-width", "text-align", "vertical-align", "border", "border-collapse", "list-style-type", "font-weight", "font-style", "text-decoration", "margin-left", "padding-left"];
const ATTRIBUTES = new Set([
  "class", "id", "style", "lang", "dir", "alt", "title", "role", "for", "name", "type", "value", "checked", "selected", "disabled", "readonly", "multiple",
  "rows", "cols", "size", "maxlength", "placeholder", "colspan", "rowspan", "scope", "width", "height", "border", "start", "reversed", "open", "tabindex",
  "aria-label", "aria-labelledby", "aria-describedby", "aria-hidden", "autocomplete", "inputmode", "min", "max", "step", "data-src",
]);

/** `file`: Bild von Eduvidual oder aus demselben Modul; alles andere bleibt draußen. */
function imageSource(src: string): { data?: string; file?: string } {
  if (/^data:image\/(png|jpe?g|gif|webp|bmp);base64,/i.test(src)) return { data: src };
  if (/^[^:/?#][^:?#]*$/.test(src)) return { file: src };
  const link = webLink(src);
  return link && [EDU_SITE, EDU_SITE.replace("www.", "")].some((site) => link.startsWith(`${site}/`)) && link.includes("pluginfile.php/") ? { file: link } : {};
}

export function cleanHtml(parser: DOMParser, html: string): string {
  // Ein geparstes Dokument ohne Fenster führt nichts aus und lädt nichts.
  const doc = parser.parseFromString(html, "text/html");
  for (const el of doc.querySelectorAll(REMOVED)) el.remove();
  for (const el of doc.querySelectorAll(MEDIA)) {
    const source = webLink(el.getAttribute("src") || el.querySelector("source")?.getAttribute("src"));
    if (!source) {
      el.remove();
      continue;
    }
    const link = doc.createElement("a");
    link.setAttribute("href", source);
    link.textContent = el.getAttribute("title") || new URL(source).hostname;
    el.replaceWith(link);
  }
  for (const el of [...doc.body.querySelectorAll<HTMLElement>("*")]) {
    if (el.localName === "img") {
      const { data, file } = imageSource((el.getAttribute("src") ?? "").trim());
      if (!data && !file) {
        el.replaceWith(el.getAttribute("alt") ?? "");
        continue;
      }
      for (const { name } of [...el.attributes]) if (!["alt", "width", "height", "class"].includes(name)) el.removeAttribute(name);
      el.setAttribute(data ? "src" : "data-src", data ?? file!);
      continue;
    }
    const href = el.localName === "a" ? webLink(el.getAttribute("href")) : undefined;
    const styles = STYLES.flatMap((name) => {
      const value = el.style?.getPropertyValue(name);
      return value && !/[\\(]/.test(value) ? [`${name}:${value}`] : [];
    });
    for (const { name } of [...el.attributes]) if (!ATTRIBUTES.has(name)) el.removeAttribute(name);
    el.removeAttribute("style");
    el.removeAttribute("data-src");
    if (styles.length) el.setAttribute("style", styles.join(";"));
    if (href) el.setAttribute("href", href);
  }
  return doc.body.innerHTML;
}

/** Bildart aus den ersten Bytes; nur was ein Bild ist, kommt in die Seite. */
export function imageType(bytes: Uint8Array): string {
  const head = String.fromCharCode(...bytes.subarray(0, 256));
  if (head.startsWith("\x89PNG")) return "image/png";
  if (head.startsWith("\xff\xd8\xff")) return "image/jpeg";
  if (head.startsWith("GIF8")) return "image/gif";
  if (head.startsWith("RIFF") && head.slice(8, 12) === "WEBP") return "image/webp";
  // Als Bild eingebunden führt ein SVG keine Skripte aus.
  return /^\s*(<\?xml[^>]*>\s*)?(<!--[\s\S]*?-->\s*)?(<!DOCTYPE svg[^>]*>\s*)?<svg[\s>]/i.test(head) ? "image/svg+xml" : "";
}
export const MAX_IMAGE_BYTES = 5 * 1024 * 1024;
