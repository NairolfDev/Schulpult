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

## Runde 2 am 14. Dezember 2026 (Claude, gemergt in `native`)

- Web und Desktop ([#77](https://github.com/NairolfDev/Schulpult/pull/77)):
  - Entschuldigung auf Deutsch und Englisch als A4-Formular zum Drucken oder als PDF.
  - Eduvidual-Kursdateien öffnen und offline speichern; letzte Datei eines Entwurfs entfernbar.
  - Weitere Einstellungen und Startkarten im Geräte-Sync.
  - Desktop: Anwendungsmenü, Tastenkürzel und Updatehinweis (nur Lesen von GitHub, keine Installation).
- Android und Wear OS ([#75](https://github.com/NairolfDev/Schulpult/pull/75)):
  - Abgabe-Erinnerung öffnet Eduvidual.
  - Eduvidual-Dateiabgaben als Entwurf mit Bestätigung.
  - Quiz-Browserstart.
  - Fehlstundensumme auch per Hintergrund-Sync an die Uhr.
  - Schalter „Daten an die Uhr senden“ mit einheitlicher Statusanzeige.
- iOS und watchOS ([#76](https://github.com/NairolfDev/Schulpult/pull/76)):
  - Eduvidual-Dateiabgaben und verschlüsselte Offline-Entwürfe.
  - Grenze, Frist und Erinnerungsschalter im Firestore-Sync; Entschuldigung als PDF.
  - Fehlzeiten mit echtem Zeitraster und Ferien.
  - Uhr löscht den letzten Stand bei Abmeldung, Trennung und abgeschaltetem Sync.
- Light ([#74](https://github.com/NairolfDev/Schulpult/pull/74)):
  - Panel- und Protokolltexte vollständig auf Deutsch und Englisch.
  - ntfy-Zustellung mit lokalem Testserver abgedeckt.
  - Kalenderänderungen wie in der Python-Version (anlegen, aktualisieren, kein Löschen).
- Keiner dieser Punkte ist mit echten Konten oder auf Geräten geprüft.

## Runde 3 am 15. Dezember 2026 (Claude, gemergt in `native`)

- Web und Desktop ([#81](https://github.com/NairolfDev/Schulpult/pull/81)):
  - Startkarten für Fehlstunden, Änderungen, Ferien, Nachrichten und Eduvidual; Einstellungen für Doppelstunden, Legende und Lehrernamen wirken.
  - Globale Suche (/ oder Strg/Cmd+K), Stundendetails, Mehrprofilverwaltung.
  - Standard-Farbton im Sync ist Blau (221) statt Violett.
- Android ([#80](https://github.com/NairolfDev/Schulpult/pull/80)):
  - Notenverlauf, Notenschlüssel je Fach, CSV-Export.
  - Globale Suche, Startseite mit Startkarten (Reihenfolge im Sync), Stunden- und Fachnotizen.
- iOS ([#79](https://github.com/NairolfDev/Schulpult/pull/79)):
  - Hausübungshäkchen, Stunden- und Fachnotizen, Lernplan.
  - Notenverlauf und CSV-Export, Schuljahr aus WebUntis, globale Suche.
- Light ([#78](https://github.com/NairolfDev/Schulpult/pull/78)):
  - CI baut den Container für ARM64 und amd64 (ohne Veröffentlichung).
  - Healthcheck, sauberes Herunterfahren, Raspberry-Pi-Anleitung.
- Keiner dieser Punkte ist mit echten Konten oder auf Geräten geprüft.

## Runde 4 am 15. Dezember 2026 (Claude, gemergt in `native`)

- Web und Desktop ([#83](https://github.com/NairolfDev/Schulpult/pull/83)): Sicherung exportieren und importieren im Flutter-Format.
- Android ([#85](https://github.com/NairolfDev/Schulpult/pull/85)): Planer mit Prüfungen, Lernplan, Unterlagen und Klassenbuch; Notizen aus dem Stundenplan; WebUntis-Notenimport und Prüfungsfragen; Entschuldigung vorausgefüllt mit Tagesauswahl; Sicherung; Startkarten Neuigkeiten, Ferien und Nachrichten; Suche über Prüfungen, Hausübungen und Nachrichten.
- Wear OS ([#84](https://github.com/NairolfDev/Schulpult/pull/84)): Verbindungsstatus über NodeClient, einheitliche Zustände in App, Tile und Komplikation, Abmelde-Marker.
- iOS ([#82](https://github.com/NairolfDev/Schulpult/pull/82)): Abgehakte Hausübungen ohne Erinnerung, WebUntis-Notenimport und Prüfungsfragen, Fehlzeiten melden, erweiterte Morgenübersicht, Sicherung.
- Keiner dieser Punkte ist mit echten Konten oder auf Geräten geprüft.

## Runde 5 am 15. Dezember 2026 (Claude, gemergt in `native`)

- Web und Desktop ([#88](https://github.com/NairolfDev/Schulpult/pull/88)): Lernplan und Klassenbuch im Planer, WebUntis-Notenimport und Prüfungsfragen, Erinnerungen (Browser und Desktop), Updatehinweis nur für Releases mit Präfix `native-`, Speicherverwaltung mit Gesamtgrenze 200 MB.
- Android und Wear OS ([#86](https://github.com/NairolfDev/Schulpult/pull/86)): Abmelde-Feld im Uhr-Payload, Unterlagen herunterladen, Nachrichten lesen, Prüfungsfragen als Dialog und `gradePromptsEnabled` im Sync.
- iOS ([#87](https://github.com/NairolfDev/Schulpult/pull/87)): Mehrprofilverwaltung, Prüfungsfragen über den ganzen Stundenplan, Kursfortschritt und Materialdateien, Speicherverwaltung, Suche über Nachrichten und Materialien.
- Keiner dieser Punkte ist mit echten Konten oder auf Geräten geprüft.

## Runde 6 am 15. Dezember 2026 (Claude, gemergt in `native`)

- Web und Desktop ([#91](https://github.com/NairolfDev/Schulpult/pull/91)): Eduvidual-Kalender, Kursfortschritt, volles Feedback, Quizdetails und Forenanhänge; Startkarte „Heute an der Schule“; Desktop-Profilwechsel über den Schlüsselbund; Menü je Plattform; Erinnerungen über 14 Tage. Schul- und Schülerdaten der Entschuldigung bleiben lokal (Flutter synct sie nicht).
- Android ([#90](https://github.com/NairolfDev/Schulpult/pull/90)): Mehrprofilverwaltung, Speicherverwaltung, Unterlagen nach Fach, Erinnerung öffnet die einzelne Abgabe, Offline-Warteschlange für Dateientwürfe.
- iOS ([#89](https://github.com/NairolfDev/Schulpult/pull/89)): WebUntis-Nachrichten, Materialien nach Fach mit Ordnern und Links, EventKit-Kalender, Startseite mit Startkarten, weitere Erinnerungseinstellungen im Sync.
- Keiner dieser Punkte ist mit echten Konten oder auf Geräten geprüft.

## Runde 7 am 15. Dezember 2026 (Claude, gemergt in `native`)

- Web und Desktop ([#94](https://github.com/NairolfDev/Schulpult/pull/94)): abgelaufene Eduvidual-Sitzung erkannt, Browser-Speichergrenzen, Desktop-Erinnerungen bei verstecktem Fenster, ICS-Export, Unterlagenordner mit Limit, Intervall und Standardpfaden.
- Android ([#93](https://github.com/NairolfDev/Schulpult/pull/93)): Kalender über CalendarContract, verschlüsselte Dateientwürfe, Neuplanung nach Profilwechsel, Fehlzeitenwidget mit Einheiten und Export, Schnelleinstellungen-Kachel und App-Kurzaktionen, Hintergrundänderungen nach Ereignistyp, weitere Einstellungen im Sync.
- iOS ([#92](https://github.com/NairolfDev/Schulpult/pull/92)): Kalenderabgleich im Hintergrund, Startkarte Neuigkeiten, Suche über WebUntis-Nachrichten, 22 weitere Einstellungen und startTab im Sync. Standard-Farbton im Sync ist Blau (221) statt Violett.
- Keiner dieser Punkte ist mit echten Konten oder auf Geräten geprüft.

## Runde 8 am 15. Dezember 2026 (Claude, gemergt in `native`)

- Web und Desktop ([#95](https://github.com/NairolfDev/Schulpult/pull/95)): Noten mit Treffsicherheit, Kategorie-Schnitten und gerundeter Fachnote; Fehlzeiten mit fünf Warnstufen wie Flutter.
- Android ([#97](https://github.com/NairolfDev/Schulpult/pull/97)): Doppelstunden im Kalender zusammengefasst; remindNextLesson und liveLesson im Sync (nur mit Berechtigung).
- iOS ([#96](https://github.com/NairolfDev/Schulpult/pull/96)): Akzentfarbe, Dichte, Doppelstunden, Zeitachse, Legende, vergangene Stunden und Haptik wirken; Neuigkeiten offline.
- Keiner dieser Punkte ist mit echten Konten oder auf Geräten geprüft.

## Runde 9 am 15. Dezember 2026 (Claude, gemergt in `native`)

- Web und Desktop ([#99](https://github.com/NairolfDev/Schulpult/pull/99)): Notenverlauf, Streudiagramm, letzte Vergleiche; Fehlzeiten-Ring, unentschuldigte Minuten, Filter Offen/Entschuldigt/Alle; Fachnotizen und Aufgabenreihenfolge wie Flutter.
- Android ([#100](https://github.com/NairolfDev/Schulpult/pull/100)): Planer-Tab Hausübungen mit Abhaken; Notenstatistik wie Flutter; Fehlzeiten mit fünf Warnstufen und Fristen-Countdown.
- iOS ([#98](https://github.com/NairolfDev/Schulpult/pull/98)): zusammengefasste Doppelstunden auf der Uhr, lange Lehrernamen, amoledDark und reduceMotion.
- Keiner dieser Punkte ist mit echten Konten oder auf Geräten geprüft.

## Runde 10 am 15. Dezember 2026 (Claude, gemergt in `native`)

- Web und Desktop ([#103](https://github.com/NairolfDev/Schulpult/pull/103)): Stundendetails mit Thema, Hausübung und Anhängen aus WebUntis.
- Android ([#102](https://github.com/NairolfDev/Schulpult/pull/102)): Hero-Karte, Teilen und Bewerten von Prüfungen; Notendiagramme als Grafik; Fehlzeiten-Ring, Tagesgruppen und Tagesdruck; Eduvidual-Abgaben in der Hausübungsliste; Aufgabensortierung wie Flutter.
- iOS ([#101](https://github.com/NairolfDev/Schulpult/pull/101)): „Suche & Räume“ mit Stammdaten und Wochenplan beliebiger Einheiten.
- Keiner dieser Punkte ist mit echten Konten oder auf Geräten geprüft.

## Bewusst offene Kleinigkeiten (Code)

- Web: Anhänge in Stundendetails nur als Link, kein angemeldeter Download.
- iOS: freie Räume und Lehrkräfte mit aktuellem Einsatz; Stammdaten offline.

## Web

- [ ] Download von Kursdateien und behaltenen Dateien gegen echtes Eduvidual prüfen (CORS). Forenanhänge im Browser hängen an CORS.
- [ ] Erinnerungen bei geschlossener App brauchen einen Push-Dienst (bewusst offen).
- [ ] Austausch der Einstellungen mit Flutter prüfen.

## Desktop für Windows, macOS und Linux

- [ ] Unterlagenordner auf echten Systemen prüfen. Anmeldung und Widerruf mit den jeweiligen System-Schlüsselbünden abnehmen.
- [ ] ICS-Import in Kalender-Apps prüfen. Releases mit Präfix `native-` für den Updatehinweis anlegen, sobald ausgeliefert wird. Menü, Kürzel und Schlüsselbund-Profilwechsel auf echten Systemen prüfen. Windows-Infobereich und Autostart im Betrieb prüfen.

## Android

- [ ] Wiederaufbau nach Neustart und Zustellung der Erinnerungen auf einem Gerät prüfen. Kalender, Kachel, Kurzaktionen und Widgets auf einem Gerät prüfen.
- [ ] Den Austausch von Einstellungen, Noten und Planerdaten mit Flutter prüfen.

## Wear OS

- [ ] App, Tile und Komplikation mit aktuellen, leeren und veralteten Daten auf einer gekoppelten Uhr prüfen.

## iOS

- [ ] Hintergrundlauf auf dem Gerät prüfen.
- [ ] Fehlzeiten: PDF-Layout und Drucken auf dem Gerät prüfen.
- [ ] Lokale Zustellung der Morgenübersicht auf dem Gerät abnehmen.
- [ ] Sprach-, Noten- und Planerabgleich mit Flutter auf Geräten prüfen.

## watchOS

- [ ] Gekoppelte Uhr, Ersatzstand ohne Telefon sowie Bereinigung des lokalen letzten Stands bei Profilwechsel und Abmeldung prüfen.

## Schulpult Light (Rust)

- [ ] Lokalen Linux-Schlüsselbund und die freigegebenen Google-Calendar- und Tasks-Anbindungen mit einem geeigneten Testkonto prüfen.
- [ ] ntfy-Zustellung gegen einen echten Server prüfen.
- [ ] ARM64-Container und Betriebsverhalten auf Raspberry Pi abnehmen. Veröffentlichung und Rollout benötigen eine eigene Freigabe.
