# Datenschutz / Privacy

*Stand: Dezember 2026* · [English below](#english)

Schulpult ist ein inoffizieller, quelloffener Client für WebUntis und (optional) Eduvidual.
Die App hat keinen eigenen Server. Die Entwickler erhalten **keine** Daten von dir.

## Welche Daten die App verarbeitet und wohin sie gehen

| Was | Wohin | Wozu |
|---|---|---|
| Schulname, Benutzername, Passwort | direkt an den WebUntis-Server deiner Schule (z. B. `xyz.webuntis.com`) | Anmeldung |
| Beim QR-Login: der Schlüssel aus dem QR-Code | bleibt auf dem Gerät. An den Server geht nur ein daraus berechneter Einmalcode (alle 30 Sekunden neu). | Anmeldung ohne Passwort |
| Stundenplan, Prüfungen, Hausübungen, Lehrstoff, Fehlzeiten, Noten, Nachrichten, Ferien, Tagesnachrichten der Schule | vom WebUntis-Server deiner Schule auf dein Gerät | Anzeige in der App |
| Suchbegriff der Schulsuche | `mobile.webuntis.com` (Untis GmbH) | Schule finden |
| Versionsabfrage (ohne persönliche Daten, deine IP-Adresse ist für GitHub sichtbar) | `api.github.com` | Update-Prüfung, abschaltbar unter *Einstellungen → Über* |
| Eduvidual (optional): Benutzername, Passwort | direkt an `www.eduvidual.at` (`login/token.php`). Gespeichert werden das zurückgegebene Token und, damit eine abgelaufene Anmeldung still erneuert wird, Benutzername und Passwort. Beides liegt verschlüsselt im System-Schlüsselbund, in der Web-App verschlüsselt im Browser. | Anmeldung |
| Eduvidual: Kurse, Abgaben samt Abgabestatus, Termine, Noten, Kursinhalte und Dateien | von `www.eduvidual.at` auf dein Gerät | Anzeige, Fristen-Erinnerungen und Unterlagen-Ordner |
| Eduvidual: deine Abgaben (Text, Dateien), Forenbeiträge, „gelesen“-Markierungen | von deinem Gerät an `www.eduvidual.at`, nur wenn du sie absendest | Abgeben und Schreiben wie in der Eduvidual-App |
| Prüfungen, Entfälle, Supplierungen, späterer Schulbeginn, Abgabefristen (nur wenn eingeschaltet) | in den eigenen Kalender „Schulpult“ auf deinem Gerät (Android, iOS). Andere Kalender werden nicht gelesen. Wird der Gerätekalender mit einem Konto synchronisiert (z. B. iCloud), landen die Einträge auch dort. | *Einstellungen → In den Kalender eintragen*. Ausschalten entfernt den Kalender. |
| Kompakter Stundenplan | von deinem Handy auf deine Uhr (Google Wearable Data Layer bzw. Apple WatchConnectivity) | Uhr-App, abschaltbar unter *Einstellungen* |

- Zugangsdaten werden nur auf deinem Gerät gespeichert, verschlüsselt im System-Schlüsselbund (Android Keystore, Apple Keychain, Windows Credential Manager, libsecret).
- Noten, die du selbst einträgst, eigene Aufgaben, Notizen und deine Einstellungen bleiben auf dem Gerät.
- **Kamera:** nur zum Scannen des QR-Codes beim Login. Das Bild wird auf dem Gerät ausgewertet und nicht gespeichert oder gesendet.
- **Fingerabdruck / Gesicht:** Die App-Sperre fragt das Betriebssystem. Die App bekommt nur „entsperrt“ oder „nicht entsperrt“ zurück, nie biometrische Daten.
- **Unterlagen-Ordner (Desktop):** Kursdateien werden nur in den Ordner geschrieben, den du auswählst. Die App löscht dort nichts.
- **Export und Import** (CSV, Sicherung, Wochenbild) gehen nur dorthin, wo du die Datei speicherst oder sie teilst.
- Benachrichtigungen und Erinnerungen werden auf dem Gerät erzeugt und geplant. Es gibt keinen Push-Dienst.
- Es gibt **keine** Werbung, **kein** Tracking, **keine** Analyse- oder Absturzdienste.
- Für Daten bei WebUntis ist deine Schule bzw. die Untis GmbH verantwortlich, für Daten bei Eduvidual deine Schule bzw. der Betreiber von eduvidual.at. Für Auskunft oder Löschung dort wende dich an deine Schule.

**Löschen:** Entferne das Profil in der App unter *Einstellungen → Profile* oder deinstalliere die App. Dann sind alle lokal gespeicherten Daten weg.

Bei Fragen erstelle bitte ein Issue: https://github.com/NairolfDev/Schulpult/issues

---

## English

Schulpult is an unofficial, open-source client for WebUntis and (optionally) Eduvidual. It has no server of its own, and the developers receive **no** data from you.

- **Login data** (school, username, password) goes only to your school's WebUntis server. It is stored on your device in the system keychain.
- **QR login:** the key from the QR code stays on your device. Only a one-time code derived from it (new every 30 seconds) is sent to your school's server.
- **Timetable, exams, homework, lesson topics, absences, grades, messages, holidays and the school's daily news** are loaded from your school's WebUntis server and shown on your device.
- **Eduvidual (optional):** username and password go only to `www.eduvidual.at` (`login/token.php`); the app keeps the returned token and, to renew an expired sign-in silently, your username and password, encrypted in the system keychain (in the web app encrypted in the browser). Courses, assignments with submission status, events, grades, course contents and files are loaded from `www.eduvidual.at`. Submissions (text, files), forum posts and read marks go to `www.eduvidual.at` only when you send them.
- **Documents folder (desktop):** course files are written only to the folder you choose. The app never deletes anything there.
- **Calendar (optional):** exams, cancellations, substitutions, a later school start and deadlines are written into an own "Schulpult" calendar on your device (Android, iOS). Other calendars are not read. If your device calendar syncs with an account (e.g. iCloud), the entries end up there too. Turning it off removes the calendar.
- **Camera:** only used to scan the login QR code. The image is processed on the device and neither stored nor sent.
- **Fingerprint / face:** the app lock asks the operating system and only learns "unlocked" or "not unlocked", never any biometric data.
- **Exports** (CSV, backup, week image) only go where you save or share the file.
- **School search:** the search text is sent to `mobile.webuntis.com` (Untis GmbH).
- **Update check:** queries `api.github.com` for the latest version. No personal data is sent, but GitHub sees your IP address. You can turn this off in *Settings → About*.
- **Watch sync:** a compact timetable goes from your phone to your own watch (Google Wearable Data Layer / Apple WatchConnectivity). You can turn this off in *Settings*.
- Grades you enter yourself, your own tasks, notes and your settings stay on the device. Notifications and reminders are created on the device; there is no push service.
- There are no ads, no tracking and no analytics or crash reporting.
- Data held by WebUntis is the responsibility of your school or Untis GmbH; data held by Eduvidual that of your school or the operator of eduvidual.at.
- Removing the profile or uninstalling the app deletes all local data.

Questions: https://github.com/NairolfDev/Schulpult/issues
