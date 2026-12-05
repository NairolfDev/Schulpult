# Datenschutz / Privacy

*Stand: Dezember 2026* · [English below](#english)

Units ist ein inoffizieller, quelloffener Client für WebUntis.
Die App hat keinen eigenen Server. Die Entwickler erhalten **keine** Daten von dir.

## Welche Daten die App verarbeitet und wohin sie gehen

| Was | Wohin | Wozu |
|---|---|---|
| Schulname, Benutzername, Passwort | direkt an den WebUntis-Server deiner Schule (z. B. `xyz.webuntis.com`) | Anmeldung |
| Stundenplan, Prüfungen, Hausübungen, Fehlzeiten, Noten, Nachrichten | vom WebUntis-Server deiner Schule auf dein Gerät | Anzeige in der App |
| Suchbegriff der Schulsuche | `mobile.webuntis.com` (Untis GmbH) | Schule finden |
| Versionsabfrage (ohne persönliche Daten, deine IP-Adresse ist für GitHub sichtbar) | `api.github.com` | Update-Prüfung, abschaltbar unter *Einstellungen → Über* |
| Kompakter Stundenplan | von deinem Handy auf deine Uhr (Google Wearable Data Layer bzw. Apple WatchConnectivity) | Uhr-App, abschaltbar unter *Einstellungen* |

- Zugangsdaten werden nur auf deinem Gerät gespeichert, verschlüsselt im System-Schlüsselbund (Android Keystore, Apple Keychain, Windows Credential Manager, libsecret).
- Noten, die du selbst einträgst, und deine Einstellungen bleiben auf dem Gerät.
- Benachrichtigungen werden auf dem Gerät erzeugt. Es gibt keinen Push-Dienst.
- Es gibt **keine** Werbung, **kein** Tracking, **keine** Analyse- oder Absturzdienste.
- Für Daten bei WebUntis ist deine Schule bzw. die Untis GmbH verantwortlich. Für Auskunft oder Löschung dort wende dich an deine Schule.

**Löschen:** Entferne das Profil in der App unter *Einstellungen → Profile* oder deinstalliere die App. Dann sind alle lokal gespeicherten Daten weg.

Bei Fragen erstelle bitte ein Issue: https://github.com/NairolfDev/Units/issues

---

## English

Units is an unofficial, open-source WebUntis client. It has no server of its own, and the developers receive **no** data from you.

- **Login data** (school, username, password) goes only to your school's WebUntis server. It is stored on your device in the system keychain.
- **Timetable, exams, homework, absences, grades and messages** are loaded from your school's WebUntis server and shown on your device.
- **School search:** the search text is sent to `mobile.webuntis.com` (Untis GmbH).
- **Update check:** queries `api.github.com` for the latest version. No personal data is sent, but GitHub sees your IP address. You can turn this off in *Settings → About*.
- **Watch sync:** a compact timetable goes from your phone to your own watch (Google Wearable Data Layer / Apple WatchConnectivity). You can turn this off in *Settings*.
- Grades you enter yourself and your settings stay on the device.
- There are no ads, no tracking and no analytics or crash reporting.
- Data held by WebUntis is the responsibility of your school or Untis GmbH.
- Removing the profile or uninstalling the app deletes all local data.

Questions: https://github.com/NairolfDev/Units/issues
