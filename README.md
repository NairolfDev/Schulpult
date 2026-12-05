# Units – WebUntis, aber schön

Units ist ein inoffizieller Client für [WebUntis](https://webuntis.com) in Flutter.
Schwerpunkt ist Android, auch im Laptop-Modus auf dem Googlebook bzw. Chromebook.
Die App läuft außerdem im Browser, unter Windows, macOS und Linux.

![Units auf dem Handy: Willkommen, Start, Stundenplan, Noten, Fehlzeiten](docs/screenshots/phone-de.png)

| Stundenplan im Laptop-Fenster | Details (dunkel, Englisch) | Notenstatistik |
|---|---|---|
| ![](docs/screenshots/laptop-timetable.png) | ![](docs/screenshots/laptop-details-dark.png) | ![](docs/screenshots/laptop-grade-stats.png) |

## Funktionen

**Stundenplan**
- Startet in der Wochenansicht auf der aktuellen Woche. Am Samstag und Sonntag zeigt er die nächste Woche.
- Gleiche Stunden direkt hintereinander werden zu einem Block verbunden, z. B. Doppelstunden. Das lässt sich abschalten.
- Vergangene Stunden sind abgedunkelt. Die aktuelle Stunde und die aktuelle Uhrzeit sind markiert.
- Eine Legende erklärt Entfall, Vertretung, Raumänderung, Prüfung, Hausübung und die Fachfarben.
- Ein Tipp auf eine Stunde öffnet die Details:
  - auf dem Handy als Bottom-Sheet, im großen Fenster als Popover
  - schließt bei Klick daneben, mit Esc oder per Wischen
- Prüfungen und Hausübungen erscheinen als Badges im Plan.
- Weitere Wochen erreichst du per Wischen, mit den Pfeiltasten oder mit `T` für heute. Mehrere Wochen bleiben offline im Cache.

**Start**
- Eine „Jetzt“-Karte mit live laufender Fortschrittsleiste.
- Dazu: die heutigen Stunden, die nächste Prüfung, Änderungen, Hausübungen und der Fehlstunden-Stand.

**Fehlzeiten**
- Unentschuldigte Stunden werden über das ganze Schuljahr gezählt.
- Die Anzeige färbt sich mit steigender Zahl von grün über gelb nach rot.
- Ab der Grenze (Standard 32 Stunden, einstellbar) erscheint eine deutliche Warnung vor der Abmeldung vom Schulbesuch.
- Entschuldigungen gibt es als PDF. Schule, Klassenlehrkraft und Schülername werden automatisch erkannt und lassen sich überschreiben.

**Noten und Notenrechner**
- Nach einer Prüfung fragt die App beim nächsten Öffnen: „Wie ist es gelaufen?“
- Nach der nächsten Stunde im Fach fragt sie nach dem echten Ergebnis.
- Eingabe in Prozent und/oder als Note von 1 bis 5. Der Notenschlüssel ist einstellbar.
- Gewichtete Kategorien pro Fach: Schularbeit, Test, Mündlich, Mitarbeit, HÜ, Projekt.
- „Was brauche ich?“ berechnet, welche Note du bei der nächsten Prüfung für deine Wunschnote brauchst.
- Die Statistik zeigt, wie gut du dich selbst einschätzt: Treffsicherheit, Abweichung, Genauigkeit pro Fach und Notenverlauf.

**Weiteres**
- Mehrere Schulen bzw. Profile. Bei mehr als einem Profil fragt die App beim Start, welches du willst.
- Schulsuche beim ersten Start.
- Deutsch und Englisch. Standard ist die Systemsprache, umstellbar in den Einstellungen.
- Hell, dunkel und mehrere Akzentfarben.
- Benachrichtigungen bei Entfall, Vertretung, Raumänderung oder neuer Prüfung. Jede Art ist einzeln schaltbar.
- Kalender-Export als `.ics`.
- Android-Widgets: Tagesplan, Wochenplan, Fehlstunden.
- Einen **Demo-Modus** ohne Login erreichst du über „Demo ansehen“. Im Web geht es auch direkt mit `?demo` an der URL.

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
| Android (Release) | `flutter build appbundle` (Signierung über `android/key.properties`) |
| Web | `flutter build web` |
| Windows / macOS / Linux | `flutter build windows` / `macos` / `linux` |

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

## Struktur

```
lib/
  core/api/        WebUntis-Client, Schulsuche, Demo-Daten
  core/models/     Stundenplan-, Profil- und Noten-Modelle
  core/services/   Merge/Diff, Fehlstunden, Notenrechner, PDF, ICS, Hintergrund-Sync, Widgets
  core/time/       NowTicker (treibt Fortschritt, Live-Linie und Abdunkeln)
  features/        Screens: Onboarding, Start, Stundenplan, Noten, Fehlzeiten, …
  state/           AppController (Profile, Login, Sync, Cache)
android/           Widgets (Kotlin + XML), Manifest
test/              Logik-, Client- und UI-Tests (UI-Tests laufen auf dem Demo-Profil)
```

Units ist kein offizielles Produkt von Untis GmbH.
