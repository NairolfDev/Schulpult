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

## Runde 7

- Kalenderabgleich im Hintergrund: ein `BGAppRefreshTask` (frühestens alle 4 Stunden, iOS bestimmt den Zeitpunkt) lädt mit der gespeicherten Anmeldung Stundenplan (diese und nächste Woche), Prüfungen und Hausübungen der nächsten 45 Tage sowie, falls verbunden, offene Eduvidual-Fristen und gleicht den Schulpult-Kalender ab. Nur mit Schalter und Kalenderzugriff. Fehlt ein WebUntis-Bereich, wird nichts geschrieben, damit keine Einträge fälschlich als „Abgesagt“ gelten. Die Zugangsdaten sind nur bei entsperrtem Gerät lesbar; sonst endet der Lauf still. Info.plist: `UIBackgroundModes` `fetch` und `BGTaskSchedulerPermittedIdentifiers`.
- Startkarte Neuigkeiten: `public/news/newsWidgetData` für heute, als Klartext wie in Flutter (`todayNews`). Ohne Neuigkeiten bleibt die Karte verborgen. Kein Offline-Stand.
- Suche: zusätzlich im WebUntis-Posteingang (Betreff, Absender, Text) in der Gruppe „Nachrichten“; es wird nur die Liste geladen, nichts als gelesen markiert.
- Gerätesync: alle übrigen übertragbaren Felder von `UserSettings` (Design, Akzent, Fachfarben, Dichte, Stundenplan-Ansicht, Doppelstunden, Zeitachse, Legende, Lehrkraftnamen, `startTab`, Änderungsmitteilungen, Notenfragen, Aufgabenerinnerung, reines Schwarz, Bewegung, Haptik u. a.). Auswahlwerte stehen als JSON-Text im Dokument (`"dark"`). Geräteeigenes (App-Sperre, Proxy, Hintergrundabgleich, Intervall, Updateprüfung, Uhr, Kalender) bleibt lokal. Wirkung in der App haben bisher `themeMode` und `startTab`; die übrigen Werte werden gespeichert und weitergereicht.
- `startTab`: Auswahl in den Einstellungen (Flutter-Werte auf Reiter abgebildet: Noten und Aufgaben → Planer, Fehlzeiten und Nachrichten → WebUntis, Suche & Filter → Stundenplan). Der gewählte Reiter öffnet beim Start und steht in der Leiste vorn, damit er auf dem iPhone nicht unter „Mehr“ liegt.
- Nichts davon ist mit echten Konten oder auf Geräten geprüft; gebaut und getestet nur in der CI.

## Runde 10

- Suche & Räume (Flutter-Filter): im Stundenplan über das Menü „Suche & Räume“. Stammdaten (`getTeachers`, `getKlassen`, `getRooms`, `getSubjects`) nach Lehrkräften, Klassen, Räumen und Fächern durchsuchen (Kürzel oder Langname, höchstens 200 Treffer) und deren Wochenplan ansehen. Gibt die Schule die Stammdaten oder den Plan nicht frei, erscheint ein Hinweis. Noch offen: freie Räume und Lehrkräfte mit aktuellem/nächstem Einsatz (braucht den Schultagesplan), Offline-Kopie der Stammdaten.
- Nichts davon ist mit echten Konten oder auf Geräten geprüft; gebaut und getestet nur in der CI.

## Drei Looks

- `look` (`linie`, `heft`, `block`) bestimmt Farben, Schriften, Radien und den Aufbau von Jetzt, Tagesliste, Stundenkachel und Kopf. Werte in `Shared/Looks.swift` (Test gegen `spec/fixtures/looks.json`), SwiftUI-Rollen in `Shared/LookViews.swift`, Zugriff im iPhone über `Theme`. Ein Wechsel wirkt sofort, auch auf der Uhr.
- Auswahl beim ersten Start vor der Schulsuche, einmal nach dem Update (`lookChosen`) und in den Einstellungen unter „Aussehen“. `accentColor` wird nur noch im Gerätesync weitergereicht.
- Schriften liegen in `Phone/Fonts` und `Watch/Fonts` (Kopien aus `assets/fonts`), die OFL-Texte zeigt „Lizenzen der Schriften“.
- iOS schreibt die Statusleiste nur schwarz oder weiß: Trägt eine Kopffarbe das nicht (gelb im Dunkelmodus), steht dort der Grund.

## Volle Funktionen

- Freigabe: Eduvidual-Bereiche erscheinen nur, wenn ihre Funktion in der Website-Info steht (eigener Datensatz `functions`), WebUntis-Bereiche erst nach einer erfolgreichen Antwort. Netzfehler blenden nichts aus.
- Kurse: Abschnitte mit Texten und allen Aktivitäten, Häkchen, Abstimmungen, Feedback (lesen), Seiten, Bücher, Glossare und Wikis. Unbekanntes öffnet in einer Web-Ansicht, die nur das eigene Eduvidual lädt. Fremdes HTML läuft durch `SafePage` (keine Skripte, kein Netz, Bilder als `data:`).
- Tests: `Shared/QuizRun.swift` entscheidet (getestet), `Phone/QuizDriver.swift` führt aus, `assets/quiz/form.js` liest und füllt die Felder. Es läuft nie mehr als ein Schreibvorgang; nach einem Netzfehler wird zuerst der Stand gelesen. Das Testpasswort bleibt im Arbeitsspeicher.
- Nachrichten: Posteingang, Gesendetes, Schreiben, Antworten, Lesebestätigung und Anhänge aus WebUntis, dazu bestehende Eduvidual-Unterhaltungen. Entwürfe liegen verschlüsselt auf dem Gerät, bis das Senden bestätigt ist.
- Außerdem: Lehrstoff und Notizen in den Stundendetails, Sprechstunden, Dienste, Befreiungen und Klassenbucheinträge, Termine, Notenübersicht, ältere Forendiskussionen, Eduvidual-Anmeldung im Browser.
- Nichts davon ist mit echten Konten oder auf Geräten geprüft.
