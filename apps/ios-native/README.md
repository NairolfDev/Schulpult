# Schulpult für iOS und watchOS

Die SwiftUI-Vorschau enthält Passwortanmeldung bei WebUntis, Wochenstundenplan, Eduvidual-Kursliste und optionale dauerhafte WebUntis-Anmeldung im iOS-Schlüsselbund. Deutsch und Englisch sind in der App wählbar. Die Begleit-App für watchOS empfängt den Stundenplan vom iPhone und speichert eine lokale Kopie für die Offline-Ansicht.

Bei dauerhaft gespeicherter Anmeldung zeigt das iPhone bereits geladene Wochen aus dem lokalen App-Cache sofort an und markiert den Stand mit dem Speicherzeitpunkt. Der Cache ist nach Schule, Konto und Woche getrennt und wird bei der Abmeldung für das betreffende Konto gelöscht. iOS kann Cache-Daten bei Speicherbedarf entfernen.

Auf macOS in diesem Verzeichnis `swift test` für die gemeinsamen Fixtures und `xcodegen generate` für das Xcode-Projekt ausführen. Die Schemes `SchulpultPhone` und `SchulpultWatch` bauen für ihre jeweiligen Simulatoren. Die Bundle-IDs dienen der Vorschau. Die Kopplung auf Geräten setzt eine separate Signaturkonfiguration voraus.

Die Anmeldung unterstützt auch das Einfügen eines `untis://setschool`-QR-Links. Der Link enthält einen geheimen App-Schlüssel und sollte vertraulich behandelt werden. Ein Kamerascanner ist noch nicht verfügbar.
