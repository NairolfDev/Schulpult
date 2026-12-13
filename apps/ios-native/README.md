# Schulpult für iOS und watchOS

Die SwiftUI-Vorschau enthält Passwortanmeldung bei WebUntis, Wochenstundenplan, Eduvidual-Kursliste und optionale dauerhafte WebUntis-Anmeldung im iOS-Schlüsselbund. Deutsch und Englisch sind in der App wählbar. Die Begleit-App für watchOS empfängt den Stundenplan vom iPhone und speichert eine lokale Kopie für die Offline-Ansicht.

Auf macOS in diesem Verzeichnis `swift test` für die gemeinsamen Fixtures und `xcodegen generate` für das Xcode-Projekt ausführen. Die Schemes `SchulpultPhone` und `SchulpultWatch` bauen für ihre jeweiligen Simulatoren. Die Bundle-IDs dienen der Vorschau. Die Kopplung auf Geräten setzt eine separate Signaturkonfiguration voraus.
