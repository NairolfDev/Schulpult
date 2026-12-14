# Offene Abnahme pro Schulpult-App

Referenz ist [SPEC.md](SPEC.md). Die Checkliste beschreibt den Stand der aufeinander aufbauenden Draft-PRs. Aussagen über Tests mit Schulservern, Hardware und Plattformberechtigungen benötigen jeweils eine eigene Abnahme. Flutter 4.2.0 bleibt die Vergleichsbasis.

## Web

- [ ] Eduvidual-Materialien öffnen und offline herunterladen, Abgabedateien bearbeiten, lokale Entwürfe behalten, verbindlichen Abgabestatus und Feedback vollständig anzeigen. Quizdetails und Browserstart, Kalender, Kursfortschritt und Forenanhänge ergänzen.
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

- [ ] Eduvidual-Dateiabgaben, Offline-Textentwürfe, Foren schreiben, Lesemarkierung, Quiz-Browserstart, Kalender, Materialdateien und Speicherverwaltung ergänzen.
- [ ] Planer um Lernplan, Unterlagen, Klassenbuch und vollständige Stunden- und Fachnotizen ergänzen. Notenverlauf, fachbezogene Notenschlüssel, CSV, WebUntis-Import und Prüfungsfragen ergänzen.
- [ ] Die Fehlzeitenansicht um Meldung, CSV und Entschuldigung ergänzen. Das Fehlzeitenwidget braucht Unterrichtseinheiten und den Druckzugang.
- [ ] Erinnerung an Entschuldigungsfristen und Eduvidual-Abgaben, konfigurierbare Uhrzeiten und Vorläufe, Wiederaufbau nach Neustart und Zustellung auf einem Gerät prüfen. Hintergrundänderungen nach Ereignistyp unterscheiden. Schnelleinstellungen und App-Kurzaktionen vervollständigen.
- [ ] Gerätesync für verbleibende Einstellungen und Startkarten ausbauen und den Austausch von Einstellungen, Noten und Planerdaten mit Flutter prüfen.
- [ ] Mehrprofilverwaltung, Startseite, globale Suche und vollständige Kalenderintegration ergänzen.

## Wear OS

- [ ] Fehlstundensumme und nächste Eduvidual-Abgabe vom Android-Telefon übertragen. App, Tile und Komplikation mit aktuellen, leeren und veralteten Daten auf einer gekoppelten Uhr prüfen.
- [ ] Geräteoption zum Abschalten der Uhrübertragung und konsistente Statusanzeige bei getrenntem Telefon ergänzen.

## iOS

- [ ] Eduvidual-Dateiabgaben und lokale Offline-Entwürfe, Foren schreiben, Quiz-Browserstart, Kursfortschritt, Kalender, Materialdateien und Speicherverwaltung ergänzen.
- [ ] Planer um Lernplan, Hausübungshäkchen im normalen Ablauf und Stundennotizen erweitern. Notenimport, Verlauf, CSV und Prüfungsfragen ergänzen.
- [ ] Fehlzeiten fürs Schuljahr auswerten, Fristen und Filter anzeigen, melden und Entschuldigungen ausgeben.
- [ ] Morgenübersicht, nächste Stunde, Prüfungs- und Hausübungserinnerungen, Entschuldigungsfristen und Eduvidual-Abgaben ergänzen. Lokale Zustellung auf dem Gerät abnehmen.
- [ ] Gerätesync für weitere Einstellungen; Profile, Startseite, Suche, Sicherung und Kalender vervollständigen. Sprach-, Noten- und Planerabgleich mit Flutter auf Geräten prüfen.

## watchOS

- [ ] iPhone muss nächste Prüfung, Fehlstundensumme und nächste Eduvidual-Abgabe übertragen. Zeitplan für folgende Schultage und An-/Abschalten der Übertragung ergänzen.
- [ ] Gekoppelte Uhr, Ersatzstand ohne Telefon sowie Bereinigung des lokalen letzten Stands bei Profilwechsel und Abmeldung prüfen.

## Schulpult Light (Rust)

- [ ] Lokalen Linux-Schlüsselbund und die freigegebenen Google-Calendar- und Tasks-Anbindungen mit einem geeigneten Testkonto prüfen.
- [ ] Benachrichtigungen aus der lokalen Warteschlange tatsächlich zustellen, englische Panel-Texte und weitere Kalenderänderungen ergänzen.
- [ ] ARM64-Container und Betriebsverhalten auf Raspberry Pi abnehmen. Veröffentlichung und Rollout benötigen eine eigene Freigabe.
