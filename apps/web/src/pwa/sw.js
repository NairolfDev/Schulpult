/*
 * App-Hülle ohne Netz: Seite, Skript, Schrift und Bilder kommen aus dem Speicher.
 * Antworten der Schule laufen immer am Service Worker vorbei und werden hier nie gespeichert.
 */
const CACHE = "schulpult-app-1";
/** Speicher der alten Flutter-App an derselben Adresse. */
const FLUTTER = ["flutter-app-cache", "flutter-temp-cache", "flutter-app-manifest"];
const SHELL = new URL("/", self.location.origin).href;

const isHtml = (response) => (response.headers.get("content-type") ?? "").includes("html");
/** Adressen der Dateien, die eine index.html beim Start braucht. */
const filesOf = (html) =>
  [...html.matchAll(/<(?:script|link)\b[^>]*?\b(?:src|href)="([^"]+)"/g)]
    .map((match) => new URL(match[1], SHELL))
    .filter((url) => url.origin === self.location.origin && !url.pathname.endsWith(".webmanifest"))
    .map((url) => url.href);

/** Lädt die neue Version vollständig und stellt erst dann um; bricht etwas ab, bleibt die alte. */
async function updateShell() {
  const response = await fetch(SHELL, { cache: "no-cache", credentials: "same-origin" });
  if (!response.ok || !isHtml(response)) throw new Error("shell");
  const cache = await caches.open(CACHE);
  const html = await response.clone().text();
  const files = filesOf(html);
  await Promise.all(
    files.map(async (url) => {
      if (await cache.match(url)) return;
      const file = await fetch(url);
      // Das Hosting beantwortet fehlende Dateien mit der Startseite.
      if (!file.ok || isHtml(file)) throw new Error("file");
      await cache.put(url, file);
    }),
  );
  const old = await cache.match(SHELL);
  await cache.put(SHELL, response);
  if (!old) return;
  for (const url of filesOf(await old.text())) if (!files.includes(url)) await cache.delete(url);
}

self.addEventListener("install", (event) => {
  self.skipWaiting();
  event.waitUntil(updateShell());
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    (async () => {
      for (const name of await caches.keys())
        if (FLUTTER.includes(name) || (name.startsWith("schulpult-app-") && name !== CACHE)) await caches.delete(name);
      await self.clients.claim();
    })(),
  );
});

self.addEventListener("fetch", (event) => {
  const { request } = event;
  const url = new URL(request.url);
  if (request.method !== "GET" || url.origin !== self.location.origin) return;
  if (request.mode === "navigate") {
    if (url.pathname !== "/" && url.pathname !== "/index.html") return;
    // Sofort aus dem Speicher; eine neue Version gilt ab dem nächsten Start.
    const update = updateShell();
    event.waitUntil(update.catch(() => undefined));
    event.respondWith(caches.match(SHELL, { cacheName: CACHE }).then((saved) => saved ?? fetch(request)));
  } else if (/^\/(?!untis\/|__\/)[^?]*\.(?:js|css|woff2?|png)$/.test(url.pathname) && !/^\/(?:sw|flutter_service_worker)\.js$/.test(url.pathname)) {
    event.respondWith(
      (async () => {
        const cache = await caches.open(CACHE);
        const saved = await cache.match(request.url);
        if (saved) return saved;
        const response = await fetch(request);
        if (response.ok && !isHtml(response)) await cache.put(request.url, response.clone()).catch(() => undefined);
        return response;
      })(),
    );
  }
});
