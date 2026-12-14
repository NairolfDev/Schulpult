# Offene Abnahme pro Schulpult-App

Referenz ist [SPEC.md](SPEC.md). Die Checkliste beschreibt den Stand der aufeinander aufbauenden Draft-PRs. Aussagen über Tests mit Schulservern, Hardware und Plattformberechtigungen benötigen jeweils eine eigene Abnahme. Flutter 4.2.0 bleibt die Vergleichsbasis.

## Übergabe am 14. Dezember 2026

- Ausgangspunkt für den nächsten Run ist `codex/native-paritaet-uebergabe`. Die Entwürfe bauen aufeinander auf. `main` liegt weiterhin bei `8edafcecea5c78248e88660da409085a8ece83ed`. Releases, App-Versionen und Firestore-Regeln bleiben geschützt.
- Die iOS-Textabgabe aus [#55](https://github.com/NairolfDev/Schulpult/pull/55) hatte einen SwiftUI-Buildfehler. [#60](https://github.com/NairolfDev/Schulpult/pull/60) enthält die Korrektur und bestand den nativen iOS-Workflow. Auch der iOS-Forenentwurf [#61](https://github.com/NairolfDev/Schulpult/pull/61) bestand ihn.
- Nächste Prioritäten sind vollständige Eduvidual-Dateiabgaben und persistente Entwürfe, zusätzliche gemeinsame Einstellungen im Firestore-Format und die verbleibenden mobilen Erinnerungs- und Uhrdaten. Echte Schulfreigaben und physische Geräte wurden bisher nicht geprüft.

## Web

- [ ] Eduvidual-Materialien öffnen und offline herunterladen. Beim Dateientwurf mehrere Dateien hinzufügen, ersetzen und entfernen. Lokale Entwürfe, vollständiges Feedback, Quizdetails und Browserstart, Kalender, Kursfortschritt und Forenanhänge ergänzen.
- [ ] Die gespeicherte Eduvidual-Übersicht auch nach einem Kaltstart ohne WebUntis-Verbindung zugänglich machen. Wiederanmeldung, Widerruf und manuelles Leeren des Caches gemäß Browser-Speichergrenzen vervollständigen.
- [ ] Planer mit Lernplan, Unterlagen und Klassenbuch verbinden. WebUntis-Noten importieren, Prüfungsfragen und Sicherungen ergänzen.
- [ ] Fehlzeiten mit einstellbaren Grenzen und Fristen sowie deutscher Entschuldigung zur Ausgabe ergänzen.
- [ ] Restliche Flutter-Einstellungen, Startkarten und profilbezogene Einstellungsdaten synchronisieren. Austausch mit Flutter über die Oberfläche prüfen.
- [ ] Mehrprofilverwaltung, vollständige Startseite, Stundenplandetails, Suche, Sicherungsimport und Browser-Erinnerungen ergänzen.

## Desktop für Windows, macOS und Linux

- [ ] Die gemeinsamen Web-Funktionen für Planer, Noten, Fehlzeiten, Suche und Einstellungen vervollständigen.
- [ ] Eduvidual-Dateiabgaben, lokale Entwürfe, Kalender, Offline-Details und Speicherverwaltung ergänzen. Unterlagenordner mit Größenlimit, Intervall und plattformspezifischen Standardpfaden prüfen. Anmeldung und Widerruf mit den jeweiligen System-Schlüsselbünden abnehmen.
- [ ] Anwendungsmenü, Tastenkürzel, systemgerechte Erinnerungen, Kalenderintegration und Updateprüfung vervollständigen. Windows-Infobereich und Autostart im Betrieb prüfen.

## Android

- [ ] Eduvidual-Dateiabgaben, Offline-Textentwürfe, Quiz-Browserstart, Kalender, Materialdateien und Speicherverwaltung ergänzen.
- [ ] Planer um Lernplan, Unterlagen, Klassenbuch und vollständige Stunden- und Fachnotizen ergänzen. Notenverlauf, fachbezogene Notenschlüssel, CSV, WebUntis-Import und Prüfungsfragen ergänzen.
- [ ] Vorausgefüllte Schuldaten und genaue Tagesauswahl für Entschuldigungen bei mehrtägigen Einträgen ergänzen. Das Fehlzeitenwidget braucht Unterrichtseinheiten und den Druckzugang.
- [ ] Erinnerungen an Eduvidual-Abgaben ergänzen, Wiederaufbau nach Neustart und Zustellung auf einem Gerät prüfen. Hintergrundänderungen nach Ereignistyp unterscheiden. Schnelleinstellungen und App-Kurzaktionen vervollständigen.
- [ ] Gerätesync für verbleibende Einstellungen und Startkarten ausbauen und den Austausch von Einstellungen, Noten und Planerdaten mit Flutter prüfen.
- [ ] Mehrprofilverwaltung, Startseite, globale Suche und vollständige Kalenderintegration ergänzen.

## Wear OS

- [ ] Fehlstundensumme und nächste Eduvidual-Abgabe vom Android-Telefon übertragen. App, Tile und Komplikation mit aktuellen, leeren und veralteten Daten auf einer gekoppelten Uhr prüfen.
- [ ] Geräteoption zum Abschalten der Uhrübertragung und konsistente Statusanzeige bei getrenntem Telefon ergänzen.

## iOS

- [ ] Eduvidual-Dateiabgaben und persistente Offline-Entwürfe, Quiz-Browserstart, Kursfortschritt, Kalender, Materialdateien und Speicherverwaltung ergänzen.
- [ ] Planer um Lernplan, Hausübungshäkchen im normalen Ablauf und Stundennotizen erweitern. Notenimport, Verlauf, CSV und Prüfungsfragen ergänzen.
- [ ] Fehlzeiten fürs Schuljahr auswerten, Fristen und Filter anzeigen, melden und Entschuldigungen ausgeben.
- [ ] Prüfungs- und Hausübungserinnerungen, Entschuldigungsfristen und Eduvidual-Abgaben ergänzen. Die Morgenübersicht um weitere Planerdaten erweitern. Lokale Zustellung auf dem Gerät abnehmen.
- [ ] Gerätesync für weitere Einstellungen; Profile, Startseite, Suche, Sicherung und Kalender vervollständigen. Sprach-, Noten- und Planerabgleich mit Flutter auf Geräten prüfen.

## watchOS

- [ ] Fehlstundensumme und nächste Eduvidual-Abgabe vom iPhone übertragen.
- [ ] Gekoppelte Uhr, Ersatzstand ohne Telefon sowie Bereinigung des lokalen letzten Stands bei Profilwechsel und Abmeldung prüfen.

## Schulpult Light (Rust)

- [ ] Lokalen Linux-Schlüsselbund und die freigegebenen Google-Calendar- und Tasks-Anbindungen mit einem geeigneten Testkonto prüfen.
- [ ] Benachrichtigungen aus der lokalen Warteschlange tatsächlich zustellen, englische Panel-Texte und weitere Kalenderänderungen ergänzen.
- [ ] ARM64-Container und Betriebsverhalten auf Raspberry Pi abnehmen. Veröffentlichung und Rollout benötigen eine eigene Freigabe.
