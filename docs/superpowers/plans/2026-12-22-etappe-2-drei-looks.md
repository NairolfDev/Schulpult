# Etappe 2: Drei Looks Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Schulpult gibt es in den Looks Linienplan, Schulheft und Farbblöcke, wählbar beim ersten Start und in den Einstellungen, auf allen Plattformen.

**Architecture:** Jede Codebasis bekommt eine Datei mit den Werten aus `spec/fixtures/looks.json` und einen beobachtbaren gewählten Look. Bestehende Farb- und Kartenbausteine lesen daraus. Nur vier Bausteine unterscheiden sich im Aufbau: Jetzt, Tagesliste, Stundenkachel mit Wochenraster, Kopf des Screens. Alles andere folgt den Rollen.

**Tech Stack:** Kotlin/Compose, SwiftUI, Angular/TypeScript, ohne neue Abhängigkeiten.

**Spec:** `docs/superpowers/specs/2026-12-21-superschulapp-design.md` (Etappe 2) und `docs/native/DESIGN.md` (verbindlich für Aussehen).

**Voraussetzung:** Etappe 1 ist zusammengeführt. Zeilen und Dateien vorher neu lesen, Etappe 1 hat sie verändert.

## Global Constraints

- Werte, Rollen, Radien, Schriften exakt nach `spec/fixtures/looks.json` und `docs/native/DESIGN.md`.
- Kein Lila oder Violett, nirgends, auch nicht aus WebUntis-Farben.
- Kontrast mindestens 4,5:1 für Text. Status nie nur über Farbe.
- Schriften nur aus `assets/fonts`, keine Anfrage an fremde Server.
- Ein Look ändert weder Funktionen noch Reihenfolge noch Texte. Kein Screen wird dreifach gebaut.
- Aus Etappe 1 bleibt alles: Gespeichertes zuerst, keine Ladebildschirme, keine gesperrte Navigation.
- `look` ist `linie`, `heft` oder `block`, Unbekanntes und Fehlendes ergibt `linie`. Sync-Schlüssel `look`, gleicher Aufbau wie `themeMode`.
- `accentColor` bleibt im Sync als durchgereichter Wert erhalten (ältere Geräte), hat in der nativen App aber keine Wirkung und keine Auswahl mehr.
- Texte deutsch und englisch. Bestehende Tests werden nicht abgeschwächt.
- Antippbares mindestens 44 × 44, auf Android 48 × 48. Systemschriftgröße und „Bewegung reduzieren“ gelten.

## Review Focus

1. Sehr lange Fachnamen und Schriftgröße 200 %: Jetzt-Baustein und Kacheln kürzen oder brechen um, nichts überlappt oder wird abgeschnitten.
2. Kein Unterricht, Ferien, vor der ersten und nach der letzten Stunde: Jeder Look zeigt „Frei“ und die nächste Stunde, keine leere oder negative Zahl.
3. Mehrere gleichzeitige Stunden, eine davon entfallen: Der Jetzt-Baustein nimmt die, die stattfindet. Im Raster stehen beide nebeneinander.
4. Eigene oder von WebUntis gelieferte Fachfarbe, auch sehr hell, sehr dunkel oder lila: Text bleibt lesbar, Lila wird ersetzt.
5. Update von 5.0.1: Anmeldung, Einstellungen und Reihenfolge der Startkarten bleiben, die Auswahl erscheint genau einmal und blockiert nichts.

---

### Task 1: Android und Wear OS

**Files:**
- Create: `apps/android-native/.../nativepreview/Looks.kt` (Werte, `Look`, `lookTokens`), `LookPicker.kt`, `NowBlock.kt` (drei Varianten), `res/font/*.ttf` (Kopien aus `assets/fonts`), `assets/licenses/` mit den OFL-Texten
- Modify: `Theme.kt`, `UiKit.kt`, `HomeScreen.kt` (`NowCard`, `TodayCard`), `TimetableUi.kt` (`LessonTile`, `WeekGrid`, `DayLessonRow`, `DayHeaderCell`), `AppShell.kt`, `Onboarding.kt`, Einstellungen in `MainActivity.kt`, `NativeSettingsSync.kt`, Widgets (`PlatformHooks.kt`, `platform/`, `res/layout/*`), `WearExtras.kt`
- Modify Wear: `MainActivity.kt`, `NowNextTileService.kt`, `NextLessonComplicationService.kt`, `WearPayload.kt`
- Test: `LooksTest.kt` in beiden Apps, bestehende Sync- und Payload-Tests erweitert

**Interfaces:**
- Produces: `enum class Look(val key: String) { LINIE("linie"), HEFT("heft"), BLOCK("block"); companion object { fun of(key: String?): Look } }`, `lookTokens(look: Look, dark: Boolean, amoled: Boolean): SpColors`, `subjectPair(look: Look, dark: Boolean, subject: String, custom: Int?): Pair<Color, Color>`, `UiPrefs.look`, `UiPrefs.lookChosen`
- Payload an die Uhr: zusätzliches optionales Feld `look`. Fehlt es, gilt `linie`. Alte Uhr-Version muss die neue Nachricht weiter lesen, neue Uhr-Version die alte.

- [ ] Test: jeder Wert von `lookTokens` und `subjectPair` gleich `looks.json`; `Look.of("purple") == LINIE`; `subjectPair(custom = 0xFF7C3AED)` liefert ein Paar aus der Palette; `custom = weiß` liefert schwarzen Text. Ausführen, muss fehlschlagen.
- [ ] `Looks.kt` schreiben, `SpColors` auf die Rollen erweitern (`textTertiary` zeigt auf `text2`), Test grün.
- [ ] Typografie und Formen je Look in `SchulpultTheme`, Statusleiste passend zu `header`.
- [ ] Kopf, Karten, Felder, Knöpfe und Navigation auf Rollen umstellen. Danach dürfen außerhalb von `Looks.kt` keine festen Hex-Farben mehr stehen (Prüfung per `grep` im Bericht).
- [ ] Jetzt, Tagesliste, Kachel und Raster je Look nach DESIGN.md. Zeitlogik bleibt in einer reinen Funktion `nowState(lessons, now)` mit Tests für Review Focus 2 und 3.
- [ ] `LookPicker` als erster Schritt und in den Einstellungen; `lookChosen` sorgt für genau eine Anzeige nach dem Update.
- [ ] Sync-Feld `look`, Test: unbekannter Wert lässt den lokalen stehen.
- [ ] Widgets (nur in RemoteViews erlaubte Elemente), Uhr, Kachel und Komplikation in den Farben des Looks.
- [ ] Beide Apps: `testDebugUnitTest assembleDebug assembleRelease` grün.

### Task 2: iOS und watchOS

**Files:**
- Create: `apps/ios-native/Shared/Looks.swift` (Werte ohne UIKit, auch für Watch und Swift-Paket), `Phone/LookPicker.swift`, `Phone/NowBlock.swift`, `Phone/Fonts/*.ttf`, `Watch/Fonts/*.ttf`, `Tests/LooksTests.swift`
- Modify: `Phone/Theme.swift`, `HomeView.swift`, `TimetableViews.swift`, `AppShell.swift`, `OnboardingViews.swift`, `SchoolView.swift` (Einstellungen), `DisplayEffects.swift`, `SchulpultPhoneApp.swift`, `Shared/GeneralSettingsSync.swift`, `Shared/WatchPayload.swift`, `Watch/ContentView.swift`, `project.yml` (`UIAppFonts` in beiden Zielen, `Shared/Looks.swift` in der Uhr), `Package.swift`

**Interfaces:**
- Produces: `enum Look: String, CaseIterable, Codable, Sendable { case linie, heft, block; static func of(_ key: String?) -> Look }`, `struct LookTokens`, `Looks.tokens(_:dark:amoled:)`, `Looks.subject(_:dark:subject:custom:)`, `@AppStorage("look")`, `@AppStorage("lookChosen")`
- `WatchPayload.look: String?`, optional dekodiert.

- [ ] Test wie in Task 1 gegen `looks.json`, zusätzlich PostScript-Namen der Schriften gleich den Namen in `UIAppFonts`-Dateien laut `tool/build_fonts.py`.
- [ ] `Looks.swift`, danach `Theme` auf Rollen umstellen. Der Look muss sofort ohne Neustart wirken, wie heute `schulpultAppearance`.
- [ ] Kopf, Karten, Tab-Leiste, Jetzt, Tagesliste, Kachel, Raster, Auswahl, Sync, Uhr wie in Task 1.
- [ ] Schriften skalieren mit `relativeTo:`.
- [ ] Alles erneut vollständig lesen; gebaut wird in der CI.

### Task 3: Web und Desktop

**Files:**
- Create: `libs/ui/src/looks.ts` (Werte und `lookVars`), `libs/ui/src/looks.css` (`@font-face`, Bausteine je Look), `libs/ui/src/look-picker.ts`, `apps/web/test/looks.test.mts`
- Modify: `school-shell.html/.css/.ts`, die übrigen `*.css` und Komponenten in `libs/ui`, `settings-sync-client.ts`, `angular.json` (Schriften als Assets für Web und Desktop), `index.html` beider Apps (`theme-color`), Service Worker (Schriften vorab speichern), Tauri-CSP nur falls `font-src 'self'` fehlt

**Interfaces:**
- Produces: `type Look = "linie" | "heft" | "block"`, `lookOf(value: unknown): Look`, `lookVars(look, mode: "light" | "dark" | "amoled"): Record<string, string>`, `subjectPair(look, dark, subject, custom?): [string, string]`; `SyncSettings.look?: Look`
- Die vorhandenen CSS-Variablen (`--bg`, `--panel`, `--ink` …) bleiben als Namen und bekommen ihre Werte aus `lookVars`.

- [ ] Test wie in Task 1 gegen `looks.json`.
- [ ] `looks.ts`, Variablen am Wurzelelement, `data-look`.
- [ ] Bausteine, Kopf, Seitenleiste, Auswahl, Sync.
- [ ] Prüfung per `grep`: keine festen Hex-Farben außerhalb von `looks.ts`, außer Schwarz und Weiß.
- [ ] `npm run test:web`, `build:web`, `build:desktop`, Desktop-`cargo test` grün.
- [ ] Mit `fake-school.mjs` jeden Look hell und dunkel bei 390 und 1280 Breite ansehen und Bilder für die README ablegen.

### Task 4: Texte und Bilder (Koordinator)

- [ ] README-Bilder ersetzen, Store-Bilder mit erfundenen Daten neu erzeugen, `CHANGELOG`, „Was ist neu“ deutsch und englisch (höchstens 500 Zeichen).

## Zusammenführen

Die Aufgaben 1 bis 3 laufen gleichzeitig in getrennten Ordnern, ohne eigene Commits. Danach je Codebasis ein Prüfdurchgang mit Bildern gegen die Entwürfe, dann commit pro Pfad.
