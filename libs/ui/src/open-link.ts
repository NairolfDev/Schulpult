import { webLink } from "./edu-course";
import type { SchoolGateway } from "./gateway";

/** Öffnet eine Adresse im Browser; am Desktop über das System. */
export function openLink(gateway: SchoolGateway, document: Document, href: string): void {
  const link = webLink(href);
  if (!link) return;
  if (gateway.openExternal) void gateway.openExternal(link).catch(() => undefined);
  else document.defaultView?.open(link, "_blank", "noopener");
}

/** Gibt eine geladene Datei an den Browser oder das System weiter. */
export function saveFile(document: Document, name: string, mime: string, bytes: Uint8Array): void {
  const url = URL.createObjectURL(new Blob([bytes as BlobPart], { type: mime || "application/octet-stream" }));
  const link = document.createElement("a");
  link.href = url;
  link.download = name;
  link.rel = "noopener";
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 60_000);
}
