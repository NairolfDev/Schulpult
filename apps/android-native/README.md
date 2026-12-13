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
