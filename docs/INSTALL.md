# Schulpult installieren

Alle Dateien liegen beim neuesten Release: **https://github.com/NairolfDev/Schulpult/releases/latest**

| Gerät | Datei |
|---|---|
| [Android](#android) | `Schulpult-<Version>-android.apk` |
| [Wear OS](#wear-os) | `Schulpult-<Version>-wearos.apk` |
| [Windows](#windows) | `Schulpult-<Version>-windows-setup.exe` oder `…-windows.zip` |
| [macOS](#macos) | `Schulpult-<Version>-macos.dmg` |
| [Linux](#linux) | `Schulpult-<Version>-linux-x64.tar.gz` |
| [iPhone und Apple Watch](#ios-und-apple-watch) | `Schulpult-<Version>-ios.zip` (IPA + Anleitung, selbst signieren) |

**Updates:** Die App schaut höchstens alle 12 Stunden auf GitHub nach einer neuen Version und fragt dann, ob du aktualisieren willst.
Ein Update installierst du einfach über die alte Version, deine Daten bleiben erhalten. Unter Windows (Setup) erledigt „Jetzt aktualisieren“ das selbst.
Abschalten oder sofort prüfen kannst du unter *Einstellungen → Über*.

> **Wichtig für Handy und Uhr:** Installiere beide Apps aus derselben Quelle, also beide von GitHub oder beide aus Google Play.
> Nur dann haben sie dieselbe Signatur und können den Stundenplan austauschen.

---

## Android

1. Lade `Schulpult-<Version>-android.apk` auf dem Handy herunter.
2. Öffne die Datei. Android fragt beim ersten Mal, ob der Browser Apps installieren darf. Erlaube das unter *Einstellungen → Unbekannte Apps installieren*.
3. Tippe auf *Installieren*.

Unterstützt wird Android 7 oder neuer.

**Chromebook / Googlebook:** Am einfachsten über Google Play, sobald Schulpult dort erhältlich ist.
Ein APK lässt sich dort nur mit eingeschaltetem ADB-Debugging installieren (*Einstellungen → Info → Entwickler → Linux-Entwicklungsumgebung → Android-Apps entwickeln*), danach mit `adb install Schulpult-<Version>-android.apk`.

## Wear OS

Die Uhr-App zeigt den Stundenplan vom Handy: die aktuelle und die nächste Stunde, den restlichen Tag, die nächsten Schultage, die nächste Prüfung und die Fehlstunden.
Sie braucht die Schulpult-App auf dem Handy und Wear OS 3 oder neuer.

**Aus Google Play** (sobald verfügbar): Die Uhr-App erscheint im Play Store der Uhr, wenn Schulpult auf dem Handy installiert ist.

**Von GitHub per ADB:**

1. **Uhr:** Öffne *Einstellungen → System → Info* und tippe 7-mal auf *Build-Nummer*. Damit erscheinen die Entwickleroptionen.
2. **Uhr:** Schalte unter *Einstellungen → Entwickleroptionen* zuerst *ADB-Debugging* und dann *Debugging über WLAN* ein. Uhr und Computer müssen im selben WLAN sein.
3. **Computer:** Installiere die [Android Platform Tools](https://developer.android.com/tools/releases/platform-tools).
4. **Uhr:** Tippe unter *Debugging über WLAN* auf *Neues Gerät koppeln*.
5. **Computer:**
   ```bash
   adb pair <IP>:<Kopplungs-Port>      # den Code von der Uhr eingeben
   adb connect <IP>:<Port>
   adb install Schulpult-<Version>-wearos.apk
   ```
6. Öffne Schulpult einmal auf dem Handy. Danach erscheint der Stundenplan auf der Uhr.

Ohne Computer geht es auch mit Apps wie *Wear Installer 2* oder *Bugjaeger* vom Handy aus.
Kommen keine Daten an, sind Handy- und Uhr-App wahrscheinlich aus verschiedenen Quellen installiert (siehe oben).

**Tile und Komplikation:**
- **Tile:** Wische auf dem Zifferblatt nach links bis zum Ende, tippe auf *+* und wähle **Jetzt & Nächste**.
- **Komplikation:** Halte das Zifferblatt gedrückt, tippe auf *Bearbeiten*, wähle einen Platz und dann **Schulpult → Nächste Stunde**.
- Beide zeigen die Daten, die zuletzt vom Handy kamen, und aktualisieren sich auch bei geschlossener Uhr-App.

## Windows

**Mit Installation (empfohlen):** Starte `Schulpult-<Version>-windows-setup.exe`.
Die Installation braucht keine Administratorrechte. Updates lädt und installiert Schulpult danach selbst und startet neu.

**Mit winget:** `winget install NairolfDev.Schulpult`. Neue Versionen kommen dort ein paar Tage nach dem Release an.

**Ohne Installation:** Entpacke `Schulpult-<Version>-windows.zip` in einen beliebigen Ordner und starte `schulpult.exe`. Autostart und Updates mit einem Klick gibt es nur mit dem Setup.

**Infobereich:** Das X schließt Schulpult in den Infobereich (neben der Uhr). Von dort synchronisiert es weiter und erinnert dich. Ein Klick auf das Symbol öffnet das Fenster, ein Rechtsklick zeigt *Öffnen*, *Jetzt synchronisieren*, *Mit Windows starten* und *Beenden*. **Mit Windows starten** gibt es auch unter *Einstellungen → Benachrichtigungen & Sync*; Schulpult startet dann nach der Anmeldung unsichtbar im Infobereich.

**SmartScreen-Warnung:** „Der Computer wurde durch Windows geschützt“ erscheint, weil Schulpult kein kostenpflichtiges Code-Signing-Zertifikat hat.
Klicke auf *Weitere Informationen* und dann auf *Trotzdem ausführen*.

Unterstützt wird Windows 10 oder 11 (64 Bit).

## macOS

1. Öffne `Schulpult-<Version>-macos.dmg` und ziehe **Schulpult** in den Ordner **Programme**.
2. **Erster Start:** macOS blockiert Schulpult, weil die App nicht von Apple notariell beglaubigt ist. Dafür wäre ein kostenpflichtiges Entwicklerkonto nötig.
   - **macOS 15 (Sequoia) oder neuer:** Starte Schulpult einmal. Öffne dann *Systemeinstellungen → Datenschutz & Sicherheit*, scrolle nach unten und klicke bei „Schulpult“ auf *Dennoch öffnen*. Bestätige mit deinem Passwort.
   - **macOS 12 bis 14:** Halte die Ctrl-Taste gedrückt, klicke auf Schulpult und wähle *Öffnen* und dann nochmal *Öffnen*.
   - **Oder im Terminal:** `xattr -dr com.apple.quarantine /Applications/Schulpult.app`
3. Ein Update installierst du genauso: neue DMG öffnen und Schulpult in *Programme* ersetzen.

Unterstützt wird macOS 12 oder neuer, auf Intel und Apple Silicon.

## Linux

Du brauchst x86-64 mit GTK 3 und libsecret. Das ist auf üblichen Desktops (Ubuntu 22.04+, Debian 12, Fedora, Mint …) meist schon da.
Fehlen die Bibliotheken: `sudo apt install libgtk-3-0 libsecret-1-0` bzw. `sudo dnf install gtk3 libsecret`.

```bash
tar xzf Schulpult-<Version>-linux-x64.tar.gz
cd Schulpult
./install.sh          # installiert nach ~/.local mit Menüeintrag, ohne root
# oder direkt starten: ./schulpult
```

- **Update:** neue Version entpacken und `./install.sh` erneut ausführen.
- **Entfernen:** `./install.sh --uninstall`

Schulpult speichert Logins im Schlüsselbund über den Secret Service.
Läuft keiner (z. B. bei minimalen Fenstermanagern), installiere `gnome-keyring`.

## iOS und Apple Watch

Schulpult hat kein bezahltes Apple-Entwicklerkonto (99 € pro Jahr) und ist deshalb nicht im App Store.
Außerhalb des App Store laufen iPhone-Apps nur, wenn **du selbst** sie signierst. Mit einer kostenlosen Apple-ID geht das so:

Du brauchst iOS 15 oder neuer. Für die Uhr-App brauchst du watchOS 10 oder neuer.

**Grenzen der kostenlosen Apple-ID:**
- Die Signatur gilt **7 Tage**, danach musst du neu signieren. AltStore erledigt das automatisch.
- Höchstens 3 selbst signierte Apps gleichzeitig.
- Höchstens 10 App-IDs pro Woche. Schulpult mit Uhr-App braucht 2.

**Einmalig auf dem iPhone, nach dem ersten Installieren:**
- *Einstellungen → Datenschutz & Sicherheit → Entwicklermodus* einschalten (ab iOS 16). Das iPhone startet danach neu.
- *Einstellungen → Allgemein → VPN & Geräteverwaltung → deine Apple-ID → Vertrauen*.

### Variante A: Sideloadly (Windows oder Mac, am einfachsten)

1. Installiere [Sideloadly](https://sideloadly.io). Unter Windows brauchst du zusätzlich iTunes und iCloud in der Version von apple.com, nicht aus dem Microsoft Store.
2. Verbinde das iPhone per Kabel und tippe auf dem iPhone auf *Vertrauen*.
3. Entpacke `Schulpult-<Version>-ios.zip` (darin: die IPA und `ANLEITUNG.txt`) und ziehe die `.ipa` in Sideloadly, gib deine Apple-ID ein und klicke auf *Start*.
4. Mach die einmaligen Schritte auf dem iPhone (siehe oben).

### Variante B: AltStore (erneuert die Signatur automatisch)

1. Installiere [AltServer](https://altstore.io) auf dem Computer und darüber AltStore auf dem iPhone.
2. Öffne die IPA auf dem iPhone mit AltStore: *Dateien → Teilen → AltStore* oder in AltStore *Meine Apps → +*.
3. Solange AltServer im selben WLAN läuft, erneuert AltStore die Signatur alle 7 Tage von selbst.

**Apple Watch bei Variante A und B:** Die Uhr-App steckt in der IPA.
Öffne nach der Installation auf dem iPhone die App *Watch* und tippe unter *Verfügbare Apps* bei Schulpult auf *Installieren*.
Nicht jedes Signier-Werkzeug nimmt die Uhr-App mit. Erscheint sie nicht, nimm Variante C.

### Variante C: Mit Xcode selbst bauen (Mac nötig, am zuverlässigsten, inkl. Apple Watch)

1. Installiere [Xcode](https://apps.apple.com/app/xcode/id497799835) und [Flutter](https://docs.flutter.dev/get-started/install/macos).
2. Hol den Code und lade die Pakete:
   ```bash
   git clone https://github.com/NairolfDev/Schulpult.git
   cd Schulpult
   flutter pub get
   flutter build ios --config-only   # richtet Pods/Pakete und die Flutter-Konfiguration ein
   open ios/Runner.xcworkspace
   ```
3. Melde in Xcode unter *Settings → Accounts* deine Apple-ID an.
4. Wähle beim Target **Runner** unter *Signing & Capabilities* als Team dein „(Personal Team)“. Mach dasselbe beim Target **UnitsWatch**.
5. Meldet Xcode, dass die Bundle-ID nicht verfügbar ist: Ändere in `ios/Signing.xcconfig` die Zeile `UNITS_BUNDLE_ID = dev.nairolf.schulpult` auf etwas Eigenes, z. B. `dev.nairolf.schulpult.deinname`. Die Uhr-App passt sich automatisch an.
6. Wähle oben dein iPhone und das Schema **Runner** und klicke auf ▶︎. Die Uhr-App installierst du danach über die *Watch*-App auf dem iPhone (siehe oben) oder direkt mit dem Schema **UnitsWatch**.
7. Nach 7 Tagen klickst du einfach wieder auf ▶︎.

**Unterschiede zu Android:** Unter iOS gibt es keine Hintergrund-Synchronisierung, keine Home-Widgets und keine Live-Stunde. Der Stundenplan aktualisiert sich beim Öffnen der App. Erinnerungen (Morgen-Briefing, Prüfungen, Hausübungen, eigene Aufgaben) plant die App dabei für die nächsten Tage im Voraus.
Die Update-Prüfung führt unter iOS zur Release-Seite. Die neue IPA signierst du dann wie oben.

---

## Erste Schritte

**Anmelden:**
- **Mit Benutzername und Passwort:** Schule suchen, Zugangsdaten eingeben.
- **Per QR-Code**, z. B. wenn deine Schule den Login über Microsoft oder ein anderes SSO macht:
  1. Öffne WebUntis im Browser und melde dich an.
  2. Gehe zu *Profil → Freigaben → Datenzugang* und lass den QR-Code anzeigen.
  3. Tippe in Schulpult auf *Mit QR-Code anmelden* und scanne ihn. Am Computer oder ohne Kamera kopierst du den Link unter dem Code und fügst ihn ein.
  - Der QR-Code enthält einen Schlüssel für deinen Account. Zeig ihn niemandem und lösche die Freigabe in WebUntis, wenn du Schulpult nicht mehr nutzt.

**Berechtigungen** (jeweils erst, wenn du die Funktion einschaltest):

| Berechtigung | Wofür |
|---|---|
| Benachrichtigungen | Änderungen, Erinnerungen, Morgen-Briefing, Live-Stunde |
| Kamera | nur zum Scannen des QR-Codes beim Login |
| Fingerabdruck / Gesicht / Geräte-PIN | App-Sperre (*Einstellungen → Sicherheit*) |
| Hintergrundaktivität (Android) | Sync und Widgets ohne geöffnete App. Bei manchen Herstellern zusätzlich den Akku-Optimierer für Schulpult ausschalten. |

**Android-Extras:**
- **Widgets:** Lange auf den Startbildschirm drücken → *Widgets* → Schulpult. Zur Wahl stehen Tagesplan, Wochenplan, Jetzt & Nächste, Prüfungen & HÜ und Fehlstunden.
- **Kachel in den Schnelleinstellungen:** Zweimal von oben wischen, auf den Stift tippen und **Schulpult** in die aktiven Kacheln ziehen.
- **Shortcuts:** Lange auf das Schulpult-Icon drücken: Stundenplan, Suche, Neue Aufgabe, Entschuldigung drucken.

**Desktop:**
- `?` zeigt alle Tastenkürzel.
- `Strg`/`⌘` + `K` öffnet die Suche.
- Unter macOS stehen Heute, Woche vor/zurück und die Tabs auch im Menü *Gehe zu*.
- **Unterlagen-Ordner** (mit Eduvidual): Nach dem Verbinden fragt die Startseite einmal, ob Schulpult alle Kursdateien in einen Ordner spiegeln soll. Am Chromebook/Googlebook oder am Handy mit Monitor wählst du dafür einen Ordner im Gerätespeicher; Cloud-Ordner wie Google Drive gehen oft nicht.
