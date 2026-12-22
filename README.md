# Schulpult – WebUntis, aber schön

Schulpult ist ein inoffizieller Client für [WebUntis](https://webuntis.com) und, optional, [Eduvidual](https://www.eduvidual.at). Alle Apps sind nativ gebaut: Kotlin (Android, Wear OS), Swift (iPhone, Apple Watch), Angular (Browser) und Rust mit Tauri (Windows, macOS, Linux).
Schwerpunkt ist Android, auch im Laptop-Modus auf dem Googlebook bzw. Chromebook.
Die App läuft außerdem unter Windows, macOS, Linux, auf dem iPhone und im Browser.
Dazu gibt es Uhr-Apps für **Wear OS** und die **Apple Watch**.

## Download

**[→ Neueste Version](https://github.com/NairolfDev/Schulpult/releases/latest)** · [Installationsanleitung](docs/INSTALL.md)

| Android | Wear OS | Windows | macOS | Linux | iPhone + Apple Watch |
|---|---|---|---|---|---|
| APK | APK | Setup / ZIP | DMG | tar.gz | IPA zum [Selbstsignieren](docs/INSTALL.md#ios-und-apple-watch) |

Die App prüft selbst, ob es eine neue Version gibt, und fragt dann nach dem Update.
Google Play folgt ([Stand](docs/PLAY_STORE.md)).

## Drei Looks

Beim ersten Start wählst du, wie Schulpult aussieht. In den Einstellungen unter „Aussehen“ kannst du jederzeit wechseln. Hell, Dunkel und AMOLED gibt es in jedem Look.

| Linienplan | Schulheft | Farbblöcke |
|---|---|---|
| Der Schultag als Fahrplan mit Stationen | Karopapier, Heft und Lineal | Große Flächen in den Farben deiner Fächer |
| ![Startseite im Look Linienplan](docs/screenshots/start-linie.png) | ![Startseite im Look Schulheft](docs/screenshots/start-heft.png) | ![Startseite im Look Farbblöcke](docs/screenshots/start-block.png) |
| ![Stundenplan im Look Linienplan](docs/screenshots/plan-linie.png) | ![Stundenplan im Look Schulheft](docs/screenshots/plan-heft.png) | ![Stundenplan im Look Farbblöcke, dunkel](docs/screenshots/plan-block.png) |

## Funktionen

**Stundenplan**
- Startet in der Wochenansicht auf der aktuellen Woche. Am Samstag und Sonntag zeigt er die nächste Woche.
- Gleiche Stunden direkt hintereinander werden zu einem Block verbunden, z. B. Doppelstunden. Das lässt sich abschalten.
- Vergangene Stunden sind abgedunkelt. Die aktuelle Stunde und die aktuelle Uhrzeit sind markiert.
- Eine Legende erklärt Entfall, Vertretung, Raumänderung, Prüfung, Hausübung und die Fachfarben.
- Ein Tipp auf eine Stunde öffnet die Details:
  - auf dem Handy als Bottom-Sheet, im großen Fenster als Popover
  - mit Lehrstoff, Hausübung und Anhängen, sofern die Schule sie freigibt
  - mit einer eigenen **Notiz** zur Stunde. Ein Punkt im Plan zeigt, dass es eine gibt.
- Prüfungen und Hausübungen erscheinen als Badges im Plan. In den Ferien zeigt eine leere Woche den Feriennamen.
- Weitere Wochen erreichst du per Wischen, mit den Pfeiltasten, mit `T` für heute oder über die Datumsauswahl. Mehrere Wochen bleiben offline im Cache.
- Die Woche lässt sich **als Bild teilen**, einzelne Stunden und Prüfungen als Text.

**Start**
- Eine „Jetzt“-Karte mit live laufender Fortschrittsleiste.
- Dazu: die heutigen Stunden, die nächste Prüfung, Änderungen, der Fehlstunden-Stand, ein Ferien-Countdown und „Heute an der Schule“ (Tagesnachrichten).
- Die Karten lassen sich umsortieren und ausblenden.

**Planer**
- Startet bei den **Hausaufgaben**: WebUntis-Hausübungen und Eduvidual-Abgaben in einer Liste.
- Hausübungen von WebUntis lassen sich abhaken und nach offen/erledigt filtern. Lehrkraft, Bemerkung und Anhänge werden angezeigt.
- Prüfungen mit Countdown. Noten aus WebUntis landen im Notenbuch.

**Eduvidual (optional)**
- Verbinde dein Eduvidual-Konto unter *Einstellungen → Eduvidual*. Ohne Konto läuft die App wie gewohnt.
- Offene Abgaben mit Kurs, Frist und Abgabestatus erscheinen bei den Hausaufgaben und Prüfungen im Planer und auf der Startseite. Abgegebenes wird automatisch erledigt.
- Erinnerungen vor jeder Frist, die nächsten Fristen auch im Widget „Prüfungen & HÜ“.
- **Volles Eduvidual:** Übersicht mit Mitteilungen, Terminen und Kursen. Jeder Kurs hat Inhalt, Foren und Noten. Seiten, Bücher, Glossare, Wikis, Abstimmungen und Foren öffnen direkt in Schulpult.
- **Tests in der App machen:** beginnen, fortsetzen, abgeben und auswerten. Jede Antwort liegt sofort auf dem Gerät und kurz danach auf Eduvidual. Fragetypen, die nicht gehen (z. B. Drag-and-drop), öffnen im Browser.
- Abgeben (Text und Dateien, mit Rückfrage), im Forum antworten und neue Themen starten. Getippte Texte bleiben bis zum Senden auf dem Gerät.
- Alles Gelesene bleibt offline im Cache. Eine abgelaufene Anmeldung erneuert Schulpult still, du meldest dich nur einmal an.
- **Unterlagen pro Fach:** im Planer-Tab *Unterlagen*, in den Stundendetails, im Noten-Fach und in der Suche, neueste zuerst mit „neu“-Marke. Eine Datei wird beim Öffnen geladen und bleibt offline verfügbar.
- **Unterlagen-Ordner** (Windows, macOS, Linux, Chromebook/Googlebook und Android-Handy am Monitor): spiegelt alle Kursdateien in einen Ordner deiner Wahl, `Schuljahr/Kurs/Abschnitt/Datei`. Seiten und Links werden zu kleinen Notizen. Zu große Dateien (Limit einstellbar) bekommen einen Platzhalter mit Link. Gelöscht wird nie etwas, und Ordner aus 3.0 werden übernommen.
- Login mit Benutzername und Passwort oder im Browser über das Bildungsportal (SSO).

**Suche**
- Eine Suche für alles: Fächer, Lehrkräfte, Räume, Klassen, Prüfungen, Hausübungen, Nachrichten, Notizen, Noten und Einstellungen.
- Öffnet über die Lupe, mit `Strg`/`⌘` + `K` oder `/`. Ein Treffer springt direkt an die richtige Stelle.

**Erinnerungen und Benachrichtigungen**
- **Morgen-Briefing** zur gewählten Uhrzeit: Stunden heute, erste Stunde mit Raum, Entfälle, fällige Hausübungen, Prüfungen.
- Erinnerungen vor der nächsten Stunde, vor Prüfungen, für fällige Hausübungen und die Entschuldigungsfrist.
- Benachrichtigungen bei Entfall, Vertretung, Raumänderung oder neuer Prüfung.
- **Live-Stunde** (Android, optional): eine laufende Benachrichtigung mit Countdown bis zum Stundenende.
- Jede Art ist einzeln schaltbar. Ein Tipp öffnet die passende Seite.

**Fehlzeiten**
- Unentschuldigte Stunden werden über das ganze Schuljahr gezählt. Ferien zählen nicht mit.
- Die Anzeige färbt sich mit steigender Zahl von grün über gelb nach rot.
- Ab der Grenze (Standard 32 Stunden, einstellbar) erscheint eine deutliche Warnung vor der Abmeldung vom Schulbesuch.
- Entschuldigungsstatus und Frist kommen vom Server.
- Entschuldigungen gibt es als PDF. Schule, Klassenlehrkraft und Schülername werden automatisch erkannt und lassen sich überschreiben.
- Abwesenheiten lassen sich auch für einzelne Stunden melden.

**Noten und Notenrechner**
- Nach einer Prüfung fragt die App beim nächsten Öffnen: „Wie ist es gelaufen?“
- Nach der nächsten Stunde im Fach fragt sie nach dem echten Ergebnis.
- Eingabe in Prozent und/oder als Note von 1 bis 5. Der Notenschlüssel ist einstellbar.
- Gewichtete Kategorien pro Fach: Schularbeit, Test, Mündlich, Mitarbeit, HÜ, Projekt.
- „Was brauche ich?“ berechnet, welche Note du bei der nächsten Prüfung für deine Wunschnote brauchst.
- Die Statistik zeigt, wie gut du dich selbst einschätzt: Treffsicherheit, Abweichung, Schätzung gegen Ergebnis, Genauigkeit pro Fach und Notenverlauf.
- Export von Noten und Fehlzeiten als CSV. Import einer Sicherung als Datei.

**Nachrichten**
- Volltext mit klickbaren Links und Anhängen. Beim Öffnen wird die Nachricht als gelesen markiert.
- Nachrichten schreiben, beantworten und Lesebestätigungen senden, immer erst nach deiner Bestätigung und nur, wenn die Schule es erlaubt.
- **Sprechstunden** deiner Lehrkräfte ansehen, sofern die Schule sie freigibt.

**Anmeldung**
- Benutzername und Passwort, oder **per QR-Code**. Der Code steht in WebUntis unter *Profil → Freigaben → Datenzugang*. Das klappt auch an Schulen mit Microsoft- oder anderem SSO-Login.
- Mehrere Schulen bzw. Profile. Bei mehr als einem Profil fragt die App beim Start, welches du willst.
- Schulsuche beim ersten Start.

**Design und Komfort**
- Hell, dunkel, **AMOLED-Schwarz**. Akzentfarben, eine eigene Farbe per Farbton-Regler oder **Material You** (die Farben des Hintergrundbilds, ab Android 12).
- **App-Sperre** mit Fingerabdruck, Gesicht oder Geräte-PIN. Auf Wunsch erst nach einer gewählten Zeit im Hintergrund.
- Ein Offline-Hinweis zeigt, wie alt die Daten sind, und warnt, wenn sie älter als einen Tag sind. Der Stundenplan lädt einen Monat im Voraus. Beim Zurückkehren in die App wird neu geladen.
- „Bewegung reduzieren“ und Haptik lassen sich schalten. Bis 200 % Schriftgröße bleibt alles lesbar.
- Deutsch und Englisch. Standard ist die Systemsprache, umstellbar in den Einstellungen.
- **Kalender-Sync** (Android, iOS, optional): Prüfungen, Entfälle, Supplierungen, späterer Schulbeginn und Abgabefristen landen im eigenen Gerätekalender „Schulpult“. Bei jedem Aktualisieren in der App werden Änderungen nachgeführt (nicht im Hintergrund), Zurückgenommenes wird als „Abgesagt:“ markiert, selbst gelöschte Einträge kommen nicht wieder.
- Kalender-Export als `.ics`.
- Update-Prüfung über GitHub Releases mit Dialog „Später“ / „Diese Version überspringen“. Unter Windows (Setup) lädt „Jetzt aktualisieren“ das Update, installiert es und startet neu. Builds aus Google Play nutzen das In-App-Update von Google.

**Android-Extras**
- Widgets: Tagesplan, Wochenplan, „Jetzt & Nächste“, „Prüfungen & HÜ“, Fehlstunden.
  - Ab Android 12 in Material-You-Farben.
  - Sie wechseln an jeder Stundengrenze selbst, ohne dass die App läuft.
- Eine Kachel in den Schnelleinstellungen mit der nächsten Stunde und dem Raum.
- App-Shortcuts (lange auf das Icon drücken): Stundenplan, Suche, Neue Aufgabe, Entschuldigung drucken.

**Desktop**
- Das Fenster merkt sich Größe und Position.
- Tastenkürzel für alle Tabs, Suche, Aktualisieren und Drucken. `?` zeigt die Übersicht.
- Unter macOS eine Menüleiste mit Heute, Woche vor/zurück, den Tabs, Suche und Aktualisieren.
- Unter Windows ein Symbol im Infobereich mit der nächsten Stunde: Das X schließt dorthin, Schulpult synchronisiert und erinnert weiter. Optional **Mit Windows starten**. Ein zweiter Start holt das offene Fenster nach vorn.

**Uhr-Apps (Wear OS und Apple Watch)**

![Schulpult auf Wear OS](docs/screenshots/wearos.png)

- Aktuelle Stunde mit Fortschritt, nächste Stunde, restlicher Tag und die nächsten Schultage.
- Dazu die nächste Prüfung und der Fehlstunden-Stand.
- Die Daten kommen nach jedem Sync vom Handy. Die Uhr behält die letzte Kopie und funktioniert auch ohne Handy in der Nähe.
- Auf runden Displays werden Einträge am Rand verkleinert. Krone bzw. Lünette scrollen.
- **Wear OS:**
  - ein Tile „Jetzt & Nächste“
  - eine Komplikation für das Zifferblatt: Restzeit der Stunde bzw. das nächste Fach mit Raum
  - Beide aktualisieren sich, auch wenn die Uhr-App geschlossen ist.

Module, die eine Schule nicht freigibt (z. B. Klassenbuch-Ereignisse oder Noten), erscheinen nur als Hinweis im jeweiligen Tab. Sie lösen keinen roten Fehlerbanner aus. Welche WebUntis-Endpunkte an deiner Schule antworten, zeigt *Einstellungen → Verbindungsdiagnose*.

## Entwicklung

Du brauchst Flutter 3.50 / Dart 3.14 oder neuer.

```bash
flutter pub get
flutter gen-l10n          # passiert auch automatisch beim Build
flutter analyze
flutter test
```

| Ziel | Befehl |
|---|---|
| Android (Debug-APK) | `flutter build apk --debug` |
| Android (Release) | `flutter build appbundle` (Signierung über `android/key.properties`, siehe [RELEASING.md](docs/RELEASING.md)) |
| Wear OS | `cd apps/wear && flutter build apk` (siehe [apps/wear](apps/wear/README.md)) |
| iPhone + Apple Watch | in Xcode: `ios/Runner.xcworkspace` (siehe [INSTALL.md](docs/INSTALL.md#variante-c-mit-xcode-selbst-bauen-mac-nötig-am-zuverlässigsten-inkl-apple-watch)) |
| Web | `flutter build web` |
| Windows / macOS / Linux | `flutter build windows` / `macos` / `linux` |

Releases entstehen automatisch aus einem Git-Tag `vX.Y.Z` für alle Plattformen. Wie das funktioniert, steht in [docs/RELEASING.md](docs/RELEASING.md).

Texte stehen in `lib/l10n/app_de.arb` (Vorlage) und `lib/l10n/app_en.arb`.
Die Logo-Quellen liegen unter `assets/brand/`; wie die Icons neu erzeugt werden, steht in [`assets/brand/README.md`](assets/brand/README.md).

### Web und CORS

WebUntis sendet keine CORS-Header. Deshalb braucht die Web-Version einen Proxy.

**Lokal:**
```bash
TARGET_HOST=deine-schule.webuntis.com dart run tool/cors_proxy.dart   # Port 8085
```
Danach `http://localhost:8085` als Proxy im Login bzw. in den Einstellungen eintragen.

**Gehostet:** Ein Proxy für das Hosting folgt später zusammen mit Firebase.

### Screenshots

Die Bilder in `docs/screenshots/` entstehen aus einem eigenen Build mit Beispieldaten. Die App selbst hat keinen Demo-Modus.

```bash
flutter build web -t tool/screenshots/main.dart -o build/screenshots
# build/screenshots ausliefern; mit ?welcome erscheint der Startbildschirm
```

## Struktur

```
lib/
  core/api/        WebUntis-Client, Schulsuche, Beispieldaten für Tests und Screenshots
  core/models/     Stundenplan-, Profil- und Noten-Modelle
  core/services/   Merge/Diff, Fehlstunden, Notenrechner, PDF, ICS, Hintergrund-Sync, Widgets
  core/time/       NowTicker (treibt Fortschritt, Live-Linie und Abdunkeln)
  features/        Screens: Onboarding, Start, Stundenplan, Noten, Fehlzeiten, …
  state/           AppController (Profile, Login, Sync, Cache)
android/           Widgets (Kotlin + XML), Manifest
ios/               iPhone-App; ios/UnitsWatch: SwiftUI-App für die Apple Watch
apps/wear/         Wear-OS-App (Flutter)
packages/units_watch_payload/   Datenformat Handy → Uhr (gemeinsam für Wear OS und watchOS)
packaging/         Installer und Pakete (Inno Setup, DMG, Linux, unsignierte IPA)
distribution/      Release-Texte („Neu in …“) und Play-Store-Grafiken
test/              Logik-, Client- und UI-Tests (UI-Tests laufen mit Beispieldaten)
```

Datenschutz: [docs/PRIVACY.md](docs/PRIVACY.md)

Schulpult ist kein offizielles Produkt von Untis GmbH.

## Lizenz

Schulpult steht unter der **GNU General Public License, Version 3 oder (nach deiner Wahl) jeder späteren Version** (GPL-3.0-or-later), siehe [`LICENSE`](LICENSE).
Die Lizenzen der verwendeten Pakete zeigt die App unter *Einstellungen → Über → Lizenzen*.

Kurz gesagt (rechtlich gilt nur der Lizenztext): Du darfst Schulpult benutzen, untersuchen, verändern und weitergeben. Weitergegebene, auch veränderte Fassungen müssen unter derselben Lizenz und mit Quellcode erscheinen. Es gibt keine Gewährleistung.
Schulpult ist ein privates Schülerprojekt ohne Verbindung zu Untis GmbH, Eduvidual oder Google.
