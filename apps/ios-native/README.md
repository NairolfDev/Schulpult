# Schulpult für iOS und watchOS

Die SwiftUI-Vorschau enthält Passwortanmeldung bei WebUntis, Wochenstundenplan, Eduvidual-Kursliste und optionale dauerhafte WebUntis-Anmeldung im iOS-Schlüsselbund. Deutsch und Englisch sind in der App wählbar. Die Begleit-App für watchOS empfängt den Stundenplan vom iPhone und speichert eine lokale Kopie für die Offline-Ansicht.

Bei dauerhaft gespeicherter Anmeldung zeigt das iPhone bereits geladene Wochen aus dem lokalen App-Cache sofort an und markiert den Stand mit dem Speicherzeitpunkt. Der Cache ist nach Schule, Konto und Woche getrennt und wird bei der Abmeldung für das betreffende Konto gelöscht. iOS kann Cache-Daten bei Speicherbedarf entfernen.

Das separate Schulpult-Sync-Konto gleicht die Sprache über das vorhandene Firestore-Dokument ab. Die App gleicht beim Verbinden, bei lokaler Sprachänderung, beim Öffnen aus dem Hintergrund und auf Wunsch manuell ab. Firebase-Sitzungsdaten bleiben im Arbeitsspeicher.

Auf macOS in diesem Verzeichnis `swift test` für die gemeinsamen Fixtures und `xcodegen generate` für das Xcode-Projekt ausführen. Die Schemes `SchulpultPhone` und `SchulpultWatch` bauen für ihre jeweiligen Simulatoren. Die Bundle-IDs dienen der Vorschau. Die Kopplung auf Geräten setzt eine separate Signaturkonfiguration voraus.

Die Anmeldung liest WebUntis-QR-Codes lokal mit der Kamera oder übernimmt einen eingefügten `untis://setschool`-Link. Der Link enthält einen geheimen App-Schlüssel und sollte vertraulich behandelt werden.

## Runde 2

- Eduvidual-Dateiabgaben: Dateien hinzufügen, ersetzen und entfernen, als Entwurf speichern und nach eigener Bestätigung abgeben. Änderungen und Online-Text bleiben als AES-GCM-verschlüsselter Entwurf auf dem Gerät (Schlüssel im Schlüsselbund, nicht in Sicherungen) und werden nie automatisch hochgeladen. Beim Trennen von Eduvidual oder Abmelden werden die Entwürfe gelöscht.
- Fehlzeiten zählen mit dem WebUntis-Zeitraster und ohne Ferien; fehlt das Raster, gilt die 50-Minuten-Näherung. Grenze, Frist und Erinnerungsschalter gehen im Format der Flutter-App in das Einstellungsdokument. Die Entschuldigung entsteht lokal als PDF zum Teilen oder Drucken.
- Die Uhr löscht ihre lokale Kopie, wenn das Telefon abmeldet, den Uhrsync abschaltet oder Eduvidual trennt, und ignoriert danach verspätete ältere Stände.
- Nichts davon ist mit echten Konten oder auf Geräten geprüft.

## Runde 6

- Nachrichten: WebUntis-Posteingang (`rest/view/v1/messages`) mit Vorschau, Volltext und Anhängen. Das Öffnen markiert die Nachricht auf dem Server als gelesen (ohne Netz nur lokal). Anhänge öffnen nur über HTTPS, sonst über die WebUntis-Webseite. Offline-Kopie nur bei gemerkter Anmeldung.
- Materialien: Kurse des laufenden Schuljahrs nach Fach gruppiert (Fachkürzel und Langnamen aus WebUntis, Kursnamen wie in Flutter), mit Dateien, Ordnerinhalten (Unterordner) und Links. Links ohne Webadresse öffnen die Aktivität auf Eduvidual, nie das Linkziel.
- Kalender: eigener Kalender „Schulpult“ per EventKit (Prüfungen, Entfälle, Änderungen, späterer Beginn, Hausübungen, Eduvidual-Fristen), nur nach Erlaubnis und Schalter. Vom Nutzer gelöschte Einträge kommen nicht zurück, zurückgenommene werden zu „Abgesagt: …“; beim Ausschalten wird der Kalender entfernt. Noten gelangen nie in den Kalender. Der Abgleich läuft im Vordergrund nach dem Laden der Daten.
- Startseite: Karten Jetzt, Heute, Neuigkeiten, Fehlstunden, Prüfungen, Änderungen, Hausübungen, Eduvidual, Ferien und Nachrichten. Reihenfolge und Sichtbarkeit (`homeCardOrder`, `homeHiddenCards`) werden im Flutter-Format synchronisiert. Die Karte Neuigkeiten hat noch keine Datenquelle und bleibt leer.
- Gerätesync: zusätzlich `remindBriefing`, `remindBriefingMinutes`, `remindNextLesson`, `remindNextLessonLead`, `remindExams`, `remindExamDays`, `remindHomework`, `remindEveningMinutes`. Geräteeigenes (`calendarSync`, `syncToWatch` u. a.) wird nie synchronisiert.
- Nichts davon ist mit echten Konten oder auf Geräten geprüft.
