# Offene Abnahme pro Schulpult-App

Referenz ist [SPEC.md](SPEC.md). Die Checkliste beschreibt den Stand der aufeinander aufbauenden Draft-PRs. Aussagen über Tests mit Schulservern, Hardware und Plattformberechtigungen benötigen jeweils eine eigene Abnahme. Flutter 4.2.0 bleibt die Vergleichsbasis.

## Übergabe am 14. Dezember 2026

- Ausgangspunkt für den nächsten Run ist `codex/native-paritaet-uebergabe`. Die Entwürfe bauen aufeinander auf. `main` liegt weiterhin bei `8edafcecea5c78248e88660da409085a8ece83ed`. Releases, App-Versionen und Firestore-Regeln bleiben geschützt.
- Die iOS-Textabgabe aus [#55](https://github.com/NairolfDev/Schulpult/pull/55) hatte einen SwiftUI-Buildfehler. [#60](https://github.com/NairolfDev/Schulpult/pull/60) enthält die Korrektur und bestand den nativen iOS-Workflow. Auch der iOS-Forenentwurf [#61](https://github.com/NairolfDev/Schulpult/pull/61) bestand ihn.
- Nächste Prioritäten sind vollständige Eduvidual-Dateiabgaben und persistente Entwürfe, zusätzliche gemeinsame Einstellungen im Firestore-Format und die verbleibenden mobilen Erinnerungs- und Uhrdaten. Echte Schulfreigaben und physische Geräte wurden bisher nicht geprüft.

## Runde 1 am 14. Dezember 2026 (Claude, gemergt in `native`)

- Web und Desktop ([#73](https://github.com/NairolfDev/Schulpult/pull/73)):
  - Eduvidual-Dateiabgaben mit mehreren Dateien: hinzufügen, ersetzen, entfernen (außer die letzte Datei).
  - Lokale Textentwürfe pro Profil und Konto.
  - Gespeicherte Eduvidual-Übersicht nach Kaltstart ohne WebUntis.
  - Fehlstunden-Grenze und Entschuldigungsfrist einstellbar und im Geräte-Sync.
- Android und Wear OS ([#72](https://github.com/NairolfDev/Schulpult/pull/72)):
  - Fehlstundensumme und nächste Eduvidual-Abgabe gehen an die Uhr.
  - Verschlüsselte Offline-Textentwürfe.
  - Erinnerung an Eduvidual-Abgaben, auch nach einem Neustart.
- iOS und watchOS ([#71](https://github.com/NairolfDev/Schulpult/pull/71)):
  - Fehlzeiten fürs Schuljahr mit Grenze, Frist und Filter.
  - Erinnerungen an Prüfungen, Hausübungen, Entschuldigungsfristen und Eduvidual-Abgaben.
  - Quiz-Browserstart.
  - Fehlstundensumme und nächste Abgabe gehen an die Uhr.
- Light ([#70](https://github.com/NairolfDev/Schulpult/pull/70)):
  - Benachrichtigungen per ntfy zustellen.
  - Panel auf Deutsch und Englisch.
- Keiner dieser Punkte ist mit echten Konten oder auf Geräten geprüft.

## Web

- [ ] Eduvidual-Materialien öffnen und offline herunterladen. Die letzte Datei eines Entwurfs entfernen. Den Download behaltener Dateien gegen echtes Eduvidual prüfen (CORS). Vollständiges Feedback, Quizdetails und Browserstart, Kalender, Kursfortschritt und Forenanhänge ergänzen.
- [ ] Wiederanmeldung, Widerruf und manuelles Leeren des Caches gemäß Browser-Speichergrenzen vervollständigen.
- [ ] Planer mit Lernplan, Unterlagen und Klassenbuch verbinden. WebUntis-Noten importieren, Prüfungsfragen und Sicherungen ergänzen.
- [ ] Fehlzeiten: deutsche Entschuldigung zur Ausgabe ergänzen.
- [ ] Restliche Flutter-Einstellungen, Startkarten und profilbezogene Einstellungsdaten synchronisieren. Austausch mit Flutter über die Oberfläche prüfen.
- [ ] Mehrprofilverwaltung, vollständige Startseite, Stundenplandetails, Suche, Sicherungsimport und Browser-Erinnerungen ergänzen.

## Desktop für Windows, macOS und Linux

- [ ] Die gemeinsamen Web-Funktionen für Planer, Noten, Fehlzeiten, Suche und Einstellungen vervollständigen.
- [ ] Eduvidual-Dateiabgaben, lokale Entwürfe, Kalender, Offline-Details und Speicherverwaltung ergänzen. Unterlagenordner mit Größenlimit, Intervall und plattformspezifischen Standardpfaden prüfen. Anmeldung und Widerruf mit den jeweiligen System-Schlüsselbünden abnehmen.
- [ ] Anwendungsmenü, Tastenkürzel, systemgerechte Erinnerungen, Kalenderintegration und Updateprüfung vervollständigen. Windows-Infobereich und Autostart im Betrieb prüfen.

## Android

- [ ] Eduvidual-Dateiabgaben, Quiz-Browserstart, Kalender, Materialdateien und Speicherverwaltung ergänzen. Ein Tipp auf die Abgabe-Erinnerung soll Eduvidual öffnen, nicht den Planer.
- [ ] Planer um Lernplan, Unterlagen, Klassenbuch und vollständige Stunden- und Fachnotizen ergänzen. Notenverlauf, fachbezogene Notenschlüssel, CSV, WebUntis-Import und Prüfungsfragen ergänzen.
- [ ] Vorausgefüllte Schuldaten und genaue Tagesauswahl für Entschuldigungen bei mehrtägigen Einträgen ergänzen. Das Fehlzeitenwidget braucht Unterrichtseinheiten und den Druckzugang.
- [ ] Wiederaufbau nach Neustart und Zustellung der Erinnerungen auf einem Gerät prüfen. Hintergrundänderungen nach Ereignistyp unterscheiden. Schnelleinstellungen und App-Kurzaktionen vervollständigen.
- [ ] Gerätesync für verbleibende Einstellungen und Startkarten ausbauen und den Austausch von Einstellungen, Noten und Planerdaten mit Flutter prüfen.
- [ ] Mehrprofilverwaltung, Startseite, globale Suche und vollständige Kalenderintegration ergänzen.

## Wear OS

- [ ] Die Fehlstundensumme auch per Hintergrund-Sync übertragen, heute erst nach dem Öffnen der Fehlzeiten. App, Tile und Komplikation mit aktuellen, leeren und veralteten Daten auf einer gekoppelten Uhr prüfen.
- [ ] Geräteoption zum Abschalten der Uhrübertragung und konsistente Statusanzeige bei getrenntem Telefon ergänzen.

## iOS

- [ ] Eduvidual-Dateiabgaben und persistente Offline-Entwürfe, Kursfortschritt, Kalender, Materialdateien und Speicherverwaltung ergänzen.
- [ ] Planer um Lernplan, Hausübungshäkchen im normalen Ablauf und Stundennotizen erweitern. Notenimport, Verlauf, CSV und Prüfungsfragen ergänzen.
- [ ] Fehlzeiten: Zeitraster und Ferien statt 50-Minuten-Näherung. Melden und Entschuldigungen ausgeben. Grenze, Frist und Erinnerungsschalter in den Firestore-Sync.
- [ ] Die Morgenübersicht um weitere Planerdaten erweitern. Lokale Zustellung auf dem Gerät abnehmen.
- [ ] Gerätesync für weitere Einstellungen; Profile, Startseite, Suche, Sicherung und Kalender vervollständigen. Sprach-, Noten- und Planerabgleich mit Flutter auf Geräten prüfen.

## watchOS

- [ ] Gekoppelte Uhr, Ersatzstand ohne Telefon sowie Bereinigung des lokalen letzten Stands bei Profilwechsel und Abmeldung prüfen.

## Schulpult Light (Rust)

- [ ] Lokalen Linux-Schlüsselbund und die freigegebenen Google-Calendar- und Tasks-Anbindungen mit einem geeigneten Testkonto prüfen.
- [ ] ntfy-Zustellung gegen einen echten Server prüfen. Restliche Panel-Fehlertexte übersetzen. Weitere Kalenderänderungen konkret festlegen und umsetzen.
- [ ] ARM64-Container und Betriebsverhalten auf Raspberry Pi abnehmen. Veröffentlichung und Rollout benötigen eine eigene Freigabe.
