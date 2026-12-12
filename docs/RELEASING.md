# Releases veröffentlichen

Die Version in `pubspec.yaml` und `apps/wear/pubspec.yaml` erhöhen (z. B. `4.0.1+40001`) und auf `main` pushen, das reicht.
[`.github/workflows/auto-release.yml`](../.github/workflows/auto-release.yml) setzt dann das Tag `vX.Y.Z`. Gibt es das Tag schon, passiert nichts. Weichen die beiden Versionen voneinander ab, bricht der Job ab.
Ein Tag von Hand (`git tag vX.Y.Z && git push origin vX.Y.Z`, z. B. für eine Vorabversion `vX.Y.Z-rc.1`) geht weiterhin.

Den Rest erledigt [`.github/workflows/release.yml`](../.github/workflows/release.yml):
1. Analyse und Tests (Handy-App und Wear-OS-App)
2. Builds für alle Plattformen
3. GitHub-Release mit allen Dateien, Prüfsummen und Notizen
4. optional Upload zu Google Play
5. optional ein Pull Request an winget (ab 4.0.1)

| Datei | Gebaut auf | Hinweis |
|---|---|---|
| `Schulpult-X.Y.Z-android.apk` | Ubuntu | signiert mit dem Release-Schlüssel, Kanal `github` (Update-Prüfung über GitHub) |
| `Schulpult-X.Y.Z-android-play.aab` | Ubuntu | für Google Play, Kanal `play` (In-App-Update von Google) |
| `Schulpult-X.Y.Z-wearos.apk` / `-wearos-play.aab` | Ubuntu | gleiche Application-ID, versionCode `1_000_000_000 + Build` |
| `Schulpult-X.Y.Z-linux-x64.tar.gz` | Ubuntu 22.04 | mit `install.sh` und Menüeintrag |
| `Schulpult-X.Y.Z-windows-setup.exe` / `-windows.zip` | Windows | Inno Setup, VC++-Runtime liegt bei |
| `Schulpult-X.Y.Z-macos.dmg` | macOS | ad-hoc signiert, nicht notarisiert |
| `Schulpult-X.Y.Z-ios.zip` | macOS | unsignierte IPA mit Apple-Watch-App + `ANLEITUNG.txt` |
| `SHA256SUMS.txt` | | Prüfsummen |

## Einmalig: Signierschlüssel für Android

Handy- und Uhr-App werden mit **demselben** Schlüssel signiert.
Das ist Pflicht, damit Updates über alte Versionen installiert werden und Handy und Uhr Daten austauschen können.
**Den Schlüssel nie verlieren und nie ändern.** Sonst können bestehende Installationen nicht mehr aktualisiert werden.

```bash
keytool -genkeypair -v -keystore units-release.jks -alias units \
  -keyalg RSA -keysize 4096 -validity 10000 \
  -dname "CN=Schulpult, O=Schulpult, C=AT"

base64 -w0 units-release.jks | gh secret set UNITS_KEYSTORE_BASE64   # macOS: base64 -i units-release.jks
gh secret set UNITS_KEYSTORE_PASSWORD     # fragt nach dem Wert
gh secret set UNITS_KEY_ALIAS --body units
gh secret set UNITS_KEY_PASSWORD
```

- Die `.jks`-Datei und die Passwörter sicher sichern, z. B. im Passwortmanager und offline.
- Ins Repository gehören sie nicht: `.gitignore` schließt `*.jks`, `*.keystore` und `key.properties` aus.
- **Lokal signieren** (optional): `android/key.properties` mit `storeFile=/pfad/units-release.jks`, `storePassword=…`, `keyAlias=units`, `keyPassword=…` anlegen. Für die Uhr-App dasselbe als `apps/wear/android/key.properties`.
- Ohne Schlüssel signieren lokale Builds mit dem Debug-Schlüssel. Ein Tag-Release bricht dann bewusst ab.

## Jedes Release

1. Trage die Neuerungen in `distribution/whatsnew/whatsnew-de-DE` und `…-en-US` ein (je höchstens 500 Zeichen). Der Text erscheint im Release, im Update-Dialog der App und im Play Store.
2. Optional: `version:` in `pubspec.yaml` und `apps/wear/pubspec.yaml` anpassen. Maßgeblich ist der Tag.
3. Committen, mergen, taggen:
   ```bash
   git tag v2.1.0
   git push origin v2.1.0
   ```
4. Beobachte unter *Actions → Release* den Lauf. Danach liegt alles unter *Releases*.
5. Prüfen: Lädt die APK? Bietet eine ältere installierte Version das Update an? (*Einstellungen → Über → Jetzt prüfen*)

**Versionsnummern:** Der Tag `vMAJOR.MINOR.PATCH` ergibt die Build-Nummer `MAJOR*10000 + MINOR*100 + PATCH`, also `v2.1.0` → `20100`. MINOR und PATCH müssen unter 100 bleiben.

**Vorabversionen:** `v2.1.0-beta.1` wird ein GitHub-Pre-Release.
Die Update-Prüfung der App bietet es nicht an, weil sie nur `releases/latest` abfragt. Zu Google Play geht es auch nicht.

**Testlauf ohne Veröffentlichung:** Starte unter *Actions → Release → Run workflow* einen Lauf, optional mit einer Version.
Alle Dateien landen nur als Artefakte am Lauf. Ohne Schlüssel werden sie mit dem Debug-Schlüssel signiert.

**Die Update-Prüfung braucht ein öffentliches Repository:** Die App fragt `api.github.com/repos/NairolfDev/Schulpult/releases/latest` ohne Token ab.
Bei einem privaten Repository antwortet GitHub mit 404, und die App meldet einfach kein Update.

## iOS und watchOS

- Ohne bezahltes Apple-Konto gibt es keine signierte IPA und keinen App Store. Nutzer signieren selbst, siehe [INSTALL.md](INSTALL.md#ios-und-apple-watch).
- `packaging/ios/build-unsigned-ipa.sh` baut mit `flutter build ios --config-only` und danach `xcodebuild archive` für `generic/platform=iOS`. `flutter build ipa` würde `-sdk iphoneos` erzwingen und das watchOS-Target kaputt machen.
- Das Watch-Target legt `tool/ios/add_watch_target.rb` an (Ruby-Gem `xcodeproj`). Das ist nur nötig, wenn `ios/Runner.xcodeproj` neu erzeugt wird.
- Die Bundle-ID steht zentral in `ios/Signing.xcconfig`.

## macOS und Windows ohne Zertifikate

- **macOS:** Die App ist ad-hoc signiert und nicht notarisiert. Beim ersten Start muss man sie freigeben (siehe INSTALL.md). Mit einem Apple-Developer-Konto könnte man `codesign` und `notarytool` in `packaging/macos/dmg.sh` ergänzen.
- **Windows:** Ohne Code-Signing-Zertifikat warnt SmartScreen beim ersten Start.

## winget

Ab 4.0.1 stellt der Job `winget` bei jedem finalen Release einen Pull Request an [microsoft/winget-pkgs](https://github.com/microsoft/winget-pkgs) (über [winget-releaser](https://github.com/vedantmgoyal9/winget-releaser)). Vorabversionen gehen nicht zu winget.

Einmalig:
1. Ein eigenes GitHub-Konto für den Bot anlegen, **ohne** Zugriff auf `NairolfDev/Schulpult`. Der Job gibt den Token an Code, der nicht fest gepinnt ist (winget-releaser lädt `cargo-binstall@main` und das neueste komac). Ein Token mit Schreibrecht auf Schulpult könnte so ein falsches Setup in ein Release legen, und das Ein-Klick-Update würde es installieren.
2. Mit dem Bot-Konto `microsoft/winget-pkgs` forken.
3. Für das Bot-Konto einen klassischen Personal Access Token mit dem Scope `public_repo` anlegen und hier als Secret `WINGET_TOKEN` speichern, den Kontonamen als Variable: `gh variable set WINGET_FORK_USER --body <bot-konto>`. Fehlt eins von beiden, überspringt der Job den Schritt.

Der erste Eintrag (4.0.0) entstand von Hand; spätere Versionen übernehmen seine Felder:

| Feld | Wert |
|---|---|
| `PackageIdentifier` | `NairolfDev.Schulpult` |
| `InstallerType` | `inno` |
| `Scope` | `user` |
| `InstallerSwitches.Custom` | `/CURRENTUSER` |
| `ProductCode` | `{2E3F0CE0-FD63-48CA-B273-11999BD694BC}_is1` |
| `InstallerUrl` | `…/releases/download/vX.Y.Z/Schulpult-X.Y.Z-windows-setup.exe` |

Die `AppId` in `packaging/windows/schulpult.iss` darf sich nie ändern, sonst passt der `ProductCode` nicht mehr.

## Google Play

Siehe [PLAY_STORE.md](PLAY_STORE.md).
