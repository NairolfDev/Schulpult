# Schulpult für Wear OS

Die Uhr-App zeigt den Stundenplan vom Handy: die aktuelle Stunde mit Fortschritt, die nächste Stunde, die restlichen Stunden des Tages, die nächsten Schultage, die nächste Prüfung und den Fehlstunden-Stand.

![Schulpult auf Wear OS](../../docs/screenshots/wearos.png)

- Die Daten kommen von der Schulpult-App auf dem Handy (Wearable Data Layer, nach jedem Sync). Die Uhr speichert die letzte Kopie und funktioniert auch ohne Handy in der Nähe.
- Phone- und Uhr-App haben dieselbe Application-ID `dev.nairolf.schulpult` und müssen **mit demselben Schlüssel signiert** sein. Sonst kommen keine Daten an.
- Krone bzw. Lünette scrollen die Liste (`MainActivity.kt` leitet die Drehung an Flutter weiter).
- Auf runden Displays werden Einträge am Rand verkleinert, damit nichts abgeschnitten wird.
- Das Datenformat steht in [`packages/units_watch_payload`](../../packages/units_watch_payload/README.md). Die watchOS-App in `ios/UnitsWatch` liest dasselbe Format.

## Entwickeln

```bash
cd apps/wear
flutter pub get
flutter analyze
flutter test
flutter run                      # mit einem Wear-OS-Emulator oder einer Uhr per ADB
flutter build apk --release --target-platform android-arm,android-arm64
flutter build appbundle          # für Google Play (Formfaktor „Wear OS“)
```

Der versionCode der Uhr liegt im Bereich ab 1.000.000.000 (`1_000_000_000 + Build-Nummer`). So kollidiert er nie mit der Handy-App, die im Play Store denselben Paketnamen hat.

Installation per ADB auf der Uhr: siehe [docs/INSTALL.md](../../docs/INSTALL.md#wear-os).
