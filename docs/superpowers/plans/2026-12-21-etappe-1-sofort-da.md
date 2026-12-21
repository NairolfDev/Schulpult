# Etappe 1 „Sofort da“: Umsetzungsplan

> **For agentic workers:** Steps use checkbox (`- [ ]`) syntax for tracking. Die drei Aufgaben berühren getrennte Ordner und laufen parallel im selben Arbeitsordner. Niemand committet, das macht die Koordination pro Pfad.

**Goal:** Jeder Bildschirm zeigt sofort den letzten Stand, auch offline, und bleibt beim Aktualisieren bedienbar.

**Architecture:** Je Codebasis eine kleine Datenschicht mit gleicher Bedeutung: gespeichert zuerst, Frist, geteilte laufende Anfrage, Zustand. Bildschirme lesen nur noch daraus. Vorbild: `lib/state/app_controller.dart`.

**Tech Stack:** Kotlin/Compose, SwiftUI, Angular 22/TypeScript, Tauri/Rust. Keine neuen Abhängigkeiten.

**Spec:** `docs/superpowers/specs/2026-12-21-superschulapp-design.md`

## Global Constraints

- Fristen, Zustände und Vorausladen exakt wie `spec/fixtures/cache_policy.json`. Jede Codebasis hat einen Test, der alle Fälle dieser Datei durchläuft.
- Inhalte werden nie geleert, um zu laden. Navigation, Wochenpfeile und Eingaben bleiben während jeder Aktualisierung bedienbar. Kein Spinner und kein Balken über vorhandenen Inhalten.
- „Stand“ ist immer der Speicherzeitpunkt der gezeigten Daten.
- Höchstens 4 Anfragen gleichzeitig. Ein Datensatz hat höchstens eine laufende Anfrage. Ein Ergebnis für ein inzwischen gewechseltes Profil oder eine gewechselte Woche wird verworfen bzw. nur unter seinem eigenen Schlüssel gespeichert.
- Ein Fehler (Netz, Server, Anmeldung) überschreibt nie gespeicherte Daten und wird nie als „leer“ gezeigt. `forbidden` ist ein eigener Zustand.
- Passwörter nur im Schlüsselspeicher. Keine Zugangsdaten, Tokens oder Adressen mit Token im Cache. Browser speichert nie ein Passwort.
- Abmelden oder Entfernen löscht nur das eigene Profil. „Zwischenspeicher leeren“ behält Noten, Planer, Notizen, Häkchen und ungesendete Entwürfe.
- Schreibvorgänge (Abgabe, Forum, Fehlzeit melden) laufen nie aus dem Cache, werden nie automatisch wiederholt und frischen danach den betroffenen Datensatz auf.
- Einstellungen `filePrefetch` (`wifi`/`always`/`off`) und `filePrefetchLimitMb` gelten pro Gerät und gehen nicht in den Firestore-Sync.
- Deutsch und Englisch für jeden neuen Text. Kein Lila. Bestehende Tests nicht abschwächen. Versionsnummern nicht ändern.
- Bestehende gespeicherte Daten der 5.0.1 (Anmeldung, Entwürfe, Noten, Planer) bleiben nach dem Update lesbar.

## Review Focus

1. Netz fällt mitten in der Aktualisierung aus: alter Stand bleibt sichtbar, kein „Keine Hausübungen“.
2. Schneller Wechsel von Woche, Profil, Nachricht, Lehrkraft oder Raum: nie Daten des vorigen Ziels unter dem neuen Namen.
3. Sitzung abgelaufen, während mehrere Anfragen parallel laufen: eine einzige Neuanmeldung, dann alle weiter.
4. Beschädigter oder veralteter Cache-Eintrag: gilt als nicht vorhanden, kein Absturz.
5. Uhr des Geräts verstellt (Eintrag aus der Zukunft): gilt als nicht frisch.

## Task 1: Android und Wear OS

**Files:** nur `apps/android-native/**`, `apps/wear-native/**`. Neu: `SchoolStore.kt`, Tests `SchoolStoreTest.kt`, `CachePolicyTest.kt`.

**Produces:**

```kotlin
internal enum class CachePolicy(val freshSeconds: Long, val prefetchSeconds: Long?) { TIMETABLE, SCHOOL, EDUVIDUAL, MASTER, FOREIGN }
internal enum class LoadState { FIRST_LOAD, FAILED, FORBIDDEN, CONTENT, CONTENT_STALE }
internal class SchoolStore(storage: Storage, clock: () -> Instant, maxParallel: Int = 4) {
    fun peek(scope: String, key: String): Snapshot?               // Snapshot(json: String, at: Instant)
    fun state(scope: String, key: String): StateFlow<Entry>       // Entry(snapshot, loading, failure)
    suspend fun refresh(scope: String, key: String, policy: CachePolicy, force: Boolean = false, fetch: suspend () -> String): Entry
    fun clear(scope: String)
}
```

- [ ] Tests zuerst: alle Fälle der Fixture, geteilte Anfrage (2 Aufrufe, 1 `fetch`), Fehler behält Stand, Bereiche getrennt, beschädigter Eintrag gilt als fehlend.
- [ ] `SchoolStore` liegt außerhalb der Activity (Application-weit) und wird von App **und** `SchoolSyncWorker` benutzt. Ablage als Dateien im privaten Speicher, nicht als große SharedPreferences.
- [ ] `MainActivity.loadWeek`: Navigation nie sperren. Anmeldung, Woche, Module und Uhr-Daten unabhängig voneinander, parallel (max. 4). Wochen −1 bis +4 vorausladen und **speichern**.
- [ ] `modules()` liefert jeden Teil einzeln, ein fehlender Teil blockiert die anderen nicht. Fehlzeiten nur einmal laden.
- [ ] Stammdaten, Pläne anderer, freie Räume, Nachrichtentexte über den Store.
- [ ] Eduvidual: `core_calendar_get_action_events_by_timesort` für alle Fristen beim Start, Inhalte aller Kurse höchstens alle 6 h. Grenze von 2 MB bzw. 256 KB entfällt. Dateien offline im App-Speicher, in der App öffnen, Vorausladen nach `filePrefetch` und Speichergrenze.
- [ ] „Anmeldung merken“ standardmäßig an (WebUntis und Eduvidual). Drehen und Hell/Dunkel-Wechsel melden nicht neu an.
- [ ] Zurückkehren in die App aktualisiert, was älter als seine Frist ist. Herunterziehen zum Aktualisieren.
- [ ] Mit beheben: Nachricht A unter B (`NativeMessages.kt:91`), alter Plan unter neuem Namen (`NativeSearch.kt:202`), „Keine …“ ohne geladene Daten auf Start, `ScrollView` in Widgets durch `ListView` mit `RemoteViewsService` oder `RemoteCollectionItems`, falsche Uhrzeiten in Widgets, Rückfrage bei „Trennen“ und „Abmelden“, `readConfirmationMessages` im Posteingang.
- [ ] Uhr: letzter Stand sofort, Knopf „Aktualisieren“ fragt das Handy an.
- [ ] `:app:testDebugUnitTest :app:assembleDebug :app:assembleRelease` für beide Apps grün.

## Task 2: iOS und watchOS

**Files:** nur `apps/ios-native/**`. Neu: `Shared/SchoolStore.swift`, `Shared/CachePolicy.swift`, `Tests/SchoolStoreTests.swift`.

**Produces:**

```swift
enum CachePolicy: String, CaseIterable { case timetable, school, eduvidual, master, foreign }
enum LoadState { case firstLoad, failed, forbidden, content, contentStale }
actor SchoolStore {
    func peek<T: Codable>(_ type: T.Type, scope: String, key: String) -> Snapshot<T>?
    func refresh<T: Codable & Sendable>(_ type: T.Type, scope: String, key: String, policy: CachePolicy, force: Bool, fetch: @Sendable () async throws -> T) async -> Entry<T>
    func clear(scope: String)
}
```

- [ ] Tests zuerst, dieselben Fälle wie Task 1.
- [ ] Prüfungen, Hausübungen, Fehlzeiten, Nachrichten, Neuigkeiten, Ferien, Zeitraster, Fachnamen, Stammdaten, Pläne anderer und alle Eduvidual-Listen über den Store. Listen nie leeren.
- [ ] Startseite: jede Karte füllt sich, sobald ihre Daten da sind. Laden beginnt erst nach der Anmeldung oder wird danach nachgeholt. „Stand“ zeigt den Datenstand. „Alles erledigt“ nur bei geladenen Daten.
- [ ] Wochen −1 bis +4 vorausladen und speichern. Wochenwechsel leert nichts. Rückkehr in die App aktualisiert nach Frist.
- [ ] Fristen in einem Abruf statt je Kurs. Parallele Anfragen teilen sich die WebUntis-Neuanmeldung.
- [ ] Dateien: geänderte Datei der Lehrkraft wird neu geladen. Vorausladen nach `filePrefetch` (`NWPathMonitor.isExpensive`).
- [ ] „Anmeldung sicher merken“ standardmäßig an (beide Anmeldungen). Dateien mit Schutzklasse `completeUntilFirstUserAuthentication`.
- [ ] Mit beheben: Samstag in der Tagesansicht, Prüfungen sortiert mit Countdown und getrennt nach kommend/vergangen, Anmeldeformular bei verbundenem Eduvidual ausblenden, `readConfirmationMessages` im Posteingang.
- [ ] Prüfung nur in der CI (`swift test`, beide Xcode-Builds). Code daher konservativ halten, keine APIs über dem Deployment-Target aus `project.yml`.

## Task 3: Web, Desktop und Rust-Kern

**Files:** nur `libs/ui/**`, `apps/web/**`, `apps/desktop/**`, `crates/schulpult-core/**`, `angular.json`, `package*.json`. Neu: `libs/ui/src/cache-policy.ts`, `libs/ui/src/cached-gateway.ts`, `libs/ui/src/school-cache.ts`, Tests unter `apps/web/test/`.

**Produces:**

```ts
export type PolicyName = "timetable" | "school" | "eduvidual" | "master" | "foreign";
export type LoadState = "firstLoad" | "failed" | "forbidden" | "content" | "contentStale";
export interface CacheStore { get(scope: string, key: string): Promise<Saved | null>; set(scope: string, key: string, value: Saved): Promise<void>; clear(scope: string): Promise<void>; }
export class SchoolCache { constructor(store: CacheStore, now?: () => number, maxParallel?: number);
  peek<T>(scope: string, key: string): Promise<Saved<T> | null>;
  refresh<T>(scope: string, key: string, policy: PolicyName, fetch: () => Promise<T>, force?: boolean): Promise<Entry<T>>; }
```

- [ ] Tests zuerst, dieselben Fälle wie Task 1.
- [ ] Ablage: Web IndexedDB, Desktop der vorhandene `SnapshotStore` über Tauri-Befehle.
- [ ] `school-shell.ts`: `loadWeek`, Fehlzeiten, Planer, Nachrichten, Neuigkeiten, Suche und Eduvidual zeigen zuerst den gespeicherten Stand und ersetzen ihn nach dem Laden. `navigate`, `changeWeek`, `goToday` hängen nicht mehr an `busy`. Ladezustand pro Seite statt global.
- [ ] Wochen −1 bis +4 vorausladen. Aktualisieren bei Rückkehr ins Fenster und bei wiederkehrendem Netz nach Frist.
- [ ] Web: Service Worker für die App-Hülle (Angular-Bordmittel oder kleiner eigener) und `manifest.webmanifest`. Schulantworten nie im Service Worker cachen. Ein alter Flutter-Service-Worker auf derselben Adresse wird sauber abgelöst. Nach einem Neuladen zeigt das Web die gespeicherten Daten des zuletzt benutzten Profils mit Hinweis „Zum Aktualisieren anmelden“; „Abmelden“ löscht sie.
- [ ] Desktop: gespeicherter Stand vor der Anmeldung sichtbar. Sperre in `main.rs` nur kurz zum Kopieren der Sitzung halten, Anfragen parallel, eine gemeinsame Neuanmeldung.
- [ ] Ein Fehler bei Prüfungen oder Hausübungen lässt den Stundenplan nicht scheitern.
- [ ] Eduvidual im Hintergrund verbinden, Fristen beim Start in einem Abruf, Kursinhalte nur einmal laden.
- [ ] Mit beheben: gleichzeitige Stunden nebeneinander statt übereinander (`shell-model.ts:56`), Tastenkürzel (`school-shell.ts:1628`), „Stand“, voller Nachrichtentext und Absender, freie Räume anhand der Raumpläne, `readConfirmationMessages`, Knopf „Erneut versuchen“, leerer Name am Desktop.
- [ ] `npm run test:web`, `build:web`, `build:desktop`, `cargo test` für Kern und Desktop grün.

## Danach (Koordination)

- [ ] Gegenlesen je Codebasis mit Schwerpunkt Review Focus, Fehler beheben.
- [ ] Web im Browser mit nachgestelltem langsamem Server ansehen.
- [ ] Commit pro Codebasis, Push, Draft-PR, CI für iOS.
