# Schulpult Wear OS Preview

Eigenständige Compose-Vorschau ohne Flutter. Die Uhr speichert den letzten gültigen Stundenplan lokal und zeigt ihn ohne Telefonverbindung. Tile und Short-/Long-Text-Komplikation verwenden dieselbe Kopie und wechseln an Stunden-Grenzen automatisch. Die App akzeptiert DataMap `payload` als versioniertes JSON auf `/schulpult-native/timetable`. Telefon und Uhr müssen dieselbe Application-ID und denselben Signaturschlüssel haben. Siehe das gemeinsame synthetische Fixture `spec/fixtures/watch_payload.json` im Repository.

Ein neuer gültiger leerer Payload entfernt den sichtbaren Plan, etwa beim Abmelden. Ist die Uhr dann nicht erreichbar, bleibt ihre Kopie bis zum Empfang des Löschsignals erhalten. Die Daten werden nicht in Android-Backups aufgenommen. Diese Preview verwendet eine vorläufige Application-ID und enthält keine Release-Signatur oder Veröffentlichungskonfiguration.
