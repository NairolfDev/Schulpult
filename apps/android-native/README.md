# Schulpult für Android

Diese Compose-Vorschau bietet WebUntis-Passwortanmeldung und Anmeldung per Kamera-Scan oder eingefügtem QR-Link, einen Wochenstundenplan und die Eduvidual-Kursliste. Die optionale dauerhafte WebUntis-Anmeldung verwendet einen Android-Keystore-Schlüssel. Der Kalendereditor öffnet eine Stunde zur Prüfung und Speicherung durch den Nutzer.

Der Hintergrundabgleich ist nach dem Speichern der Anmeldung über einen eigenen Schalter verfügbar. Er aktualisiert das Stundenplan-Widget und die gekoppelte Uhr. Änderungsbenachrichtigungen setzen die Android-Berechtigung voraus.

Das separate Widget „Jetzt & Danach“ zeigt die laufende und nächste Stunde aus dem gespeicherten Stand. Es aktualisiert sich nach einem Abgleich und im Intervall des Android-Launchers. Bei der Abmeldung wird der gespeicherte Stand aus den Widgets entfernt.

Bei gemerkter Anmeldung stehen im geöffneten Stundenplan bereits geladene Wochen offline bereit. Die App zeigt den Speicherzeitpunkt an und bietet nach einem fehlgeschlagenen Abruf die erneute Aktualisierung an. Der getrennte Wochencache wird beim Abmelden für das Konto gelöscht.

Die angezeigte Woche kann als ICS-Datei über die Android-Dateiauswahl gespeichert werden. Ausgefallene Stunden bleiben draußen. Die Uhrzeiten beziehen sich auf die Wiener Zeitzone.

Optional zeigt Android eine laufende Unterrichtsstunde mit Restzeit und, soweit geladen, der folgenden Stunde als Benachrichtigung an. Der Schalter gilt für den aktuell geladenen Wochenplan. Updates erfolgen, solange der App-Prozess läuft, und die Benachrichtigung endet automatisch mit der Stunde.

In den Einstellungen kann ein separates Schulpult-Sync-Konto die Sprache der App über das vorhandene Firestore-Dokument abgleichen. Der Abgleich erfolgt beim Verbinden, bei einer lokalen Sprachänderung, beim Öffnen aus dem Hintergrund und auf Wunsch manuell. Die Firebase-Anmeldung gilt für die laufende App-Sitzung.

`gradle -p apps/android-native :app:testDebugUnitTest :app:assembleDebug` prüft die gemeinsamen Testdaten und baut das Debug-APK. Die Vorschau verwendet dieselbe vorläufige App-ID wie `apps/wear-native` für den Wear-Datenaustausch. Für gekoppelte Testinstallationen benötigen beide APKs denselben Debug-Schlüssel.

Der QR-Scan benötigt die Kamera-Berechtigung und verarbeitet die Bilder lokal auf dem Gerät. Ohne Kamera oder bei verweigerter Berechtigung bleibt die Eingabe des QR-Links möglich.

Der Planer hat die Reiter Aufgaben, Prüfungen, Unterlagen und Klassenbuch. Prüfungen bieten einen Lernplan, der Aufgaben im Flutter-Format anlegt. Unterlagen zeigen bereits geladene Kursinhalte aus Eduvidual und öffnen die Seite im Browser, nie mit Zugangstoken. Im Stundenplan öffnet „Notiz“ die Stunden- und Fachnotiz.

Das Notenbuch übernimmt beendete Prüfungen und von WebUntis freigegebene Noten und stellt die Fragen „Wie ist es gelaufen?“ und „Schon zurück?“. Die Entschuldigung füllt Name, Schule, Klasse und Klassenlehrkraft aus WebUntis vor (Eigeneingaben haben Vorrang) und erlaubt die Auswahl einzelner Tage. In den Einstellungen exportiert und importiert „Sicherung“ Noten, Planer und Notizen im Flutter-Format (`units-backup`). Die Startkarten Neuigkeiten, Ferien und Nachrichten zeigen den zuletzt geladenen Stand; die Suche findet auch Prüfungen, Hausübungen und Nachrichten. Keiner dieser Punkte ist mit echten Konten geprüft.

Mehrere Profile: In den Einstellungen lassen sich gemerkte WebUntis-Profile hinzufügen, wechseln und entfernen. Stundenpläne, Eduvidual-Daten, Noten und Planer bleiben je Profil getrennt; „Entfernen“ löscht Anmeldung und Zwischenspeicher des Profils. Die Speicherverwaltung zeigt die Größe des Zwischenspeichers und leert ihn (Anmeldungen, Noten und Planer bleiben). Unterlagen sind nach Fach gruppiert. Eine Abgabe-Erinnerung öffnet direkt die einzelne Abgabe. Dateien für einen Entwurf können auch offline auf dem Gerät vorgemerkt werden; sie werden nur nach Bestätigung als Entwurf gespeichert und nie automatisch abgegeben.
