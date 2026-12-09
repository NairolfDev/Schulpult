# Google Play

Die Builds dafür entstehen bei jedem Release automatisch: `Schulpult-X.Y.Z-android-play.aab` (Handy, Tablet, Chromebook) und `Schulpult-X.Y.Z-wearos-play.aab` (Uhr, gleiche Application-ID `dev.nairolf.schulpult`).
Die Play-Builds nutzen für Updates das In-App-Update von Google (Kanal `play`) und fragen nicht GitHub.

## Was es kostet und wie lange es dauert

- **Einmalig 25 US-$** für das Google-Play-Developer-Konto. Danach fallen keine laufenden Kosten an.
- **Identitätsprüfung** mit Ausweis. Bei einem privaten Konto wird der Name im Store als Entwickler angezeigt.
- **Neue private Konten** müssen vor dem öffentlichen Start einen **geschlossenen Test mit mindestens 12 Testern über 14 Tage am Stück** durchführen. Erst danach lässt sich der Produktionszugang beantragen.
- **Prüfung** durch Google: meist ein paar Tage, beim ersten Mal auch länger.

## Einrichtung (einmalig)

1. Lege in der [Play Console](https://play.google.com/console) eine **App erstellen**: Name „Schulpult“, Standardsprache Deutsch, Typ App, kostenlos.
2. **App-Signatur:** Wähle bei *Einrichten → App-Signatur* die Option **„Eigenen Schlüssel verwenden“** und lade den Release-Schlüssel hoch (`units-release.jks`, mit dem PEPK-Tool aus der Konsole).
   - Dann haben die Play-Version und die APKs von GitHub **dieselbe Signatur**. Nutzer können zwischen beiden wechseln, und eine Uhr-App aus Play funktioniert mit einer Handy-App von GitHub.
   - Lässt du Google einen neuen Schlüssel erzeugen, geht beides nicht.
3. **Erster Upload:** Starte unter *Actions* den Workflow **Play upload** (Tag und Track wählen). Er lädt die AABs eines bestehenden GitHub-Releases über das Dienstkonto hoch. Das klappt auch beim allerersten Build, ein Upload von Hand ist nicht nötig.
4. **Wear OS hinzufügen:** Füge unter *Einrichten → Erweiterte Einstellungen → Formfaktoren* „Wear OS“ hinzu. Lade dann im Wear-OS-Track `Schulpult-X.Y.Z-wearos-play.aab` hoch und ergänze die Uhr-Screenshots (rund, mindestens 384 × 384). Die Wear-App ist als nicht eigenständig markiert (`standalone=false`), weil sie die Handy-App braucht.
5. **Store-Eintrag:** Texte liegen in `distribution/play/listings/<Sprache>/` (`title.txt`, `short.txt`, `full.txt`). Der Workflow **Play listing** lädt sie zusammen mit Symbol, Vorstellungsgrafik und Handy-Screenshots hoch. Die Fragebögen stehen unten.
6. **Geschlossener Test:** Lade mindestens 12 Tester ein (z. B. per Google-Gruppe) und lass ihn 14 Tage laufen. Danach kannst du den Produktionszugang beantragen.

## Automatischer Upload aus dem Release-Workflow (optional)

1. Lege in der Google Cloud Console ein Projekt an, aktiviere die **Google Play Android Developer API** und erstelle ein **Dienstkonto** mit JSON-Schlüssel.
2. Lade das Dienstkonto in der Play Console unter *Nutzer und Berechtigungen* ein. Es braucht die Berechtigung, Releases in Test-Tracks zu veröffentlichen.
3. Lege im Repository das Secret und optional zwei Variablen an:
   ```bash
   gh secret set PLAY_SERVICE_ACCOUNT_JSON < service-account.json
   gh variable set PLAY_TRACK --body internal            # oder alpha / beta / production
   gh variable set PLAY_WEAR_TRACK --body wear:internal  # oder wear:closed, siehe unten
   gh variable set PLAY_RELEASE_STATUS --body draft      # "completed", sobald die App freigeschaltet ist
   ```
4. Ab dann lädt jedes Tag-Release (keine Vorabversion) beide AABs hoch: das Handy-AAB in den Track `PLAY_TRACK` und das Uhr-AAB in `PLAY_WEAR_TRACK` (ohne die Variable in `wear:internal`). Wear OS hat keinen vorgegebenen geschlossenen Test: Lege ihn unter *Testen und veröffentlichen → Geschlossener Test → Nur Wear OS → Track erstellen* an und setze `PLAY_WEAR_TRACK` auf `wear:<Track-Name>`, hier `wear:closed`. Die Texte kommen aus `distribution/whatsnew/`.

## Store-Eintrag

**Kurzbeschreibung** (höchstens 80 Zeichen)
- DE: `Stundenplan, Noten und Fehlzeiten für WebUntis – schnell, schön, offline.`
- EN: `Timetable, grades and absences for WebUntis – fast, clean, offline.`

**Ausführliche Beschreibung (DE)** (höchstens 4000 Zeichen)
```
Schulpult ist ein moderner, inoffizieller Client für WebUntis – Stundenplan, Planer, Noten und Fehlzeiten in einer App.

STUNDENPLAN
• Startet in der aktuellen Woche (am Wochenende in der nächsten)
• Doppelstunden als ein Block, vergangene Stunden abgedunkelt, aktuelle Stunde markiert
• Entfall, Vertretung, Raumänderung, Prüfungen und Hausübungen auf einen Blick – mit Legende
• Lehrstoff, Anhänge und eigene Notizen zu jeder Stunde
• Ferien im Plan, Woche als Bild teilen, offline verfügbar

PLANER
• Eigene Aufgaben mit Erinnerung und Checkliste
• „Lernplan erstellen“ verteilt das Lernen bis zur Prüfung
• Hausübungen abhaken, Prüfungen mit Countdown

ERINNERUNGEN
• Morgen-Briefing: dein Tag auf einen Blick
• Vor der nächsten Stunde, vor Prüfungen, für fällige Hausübungen
• Live-Stunde mit Countdown in der Benachrichtigung
• Benachrichtigungen bei Entfall, Vertretung, Raumänderung und neuen Prüfungen

FEHLZEITEN
• Unentschuldigte Stunden im Schuljahr mit Warnung ab 32 Stunden (einstellbar)
• Entschuldigung als PDF – Klassenlehrkraft wird automatisch erkannt

NOTEN UND NOTENRECHNER
• Nach Prüfungen fragt die App, wie es gelaufen ist – und später nach dem Ergebnis
• Gewichtete Kategorien, „Was brauche ich?“, Statistik zur Selbsteinschätzung, CSV-Export

UND MEHR
• Suche über alles: Fächer, Lehrkräfte, Räume, Prüfungen, Nachrichten, Aufgaben
• Login per QR-Code – auch an Schulen mit Microsoft-Login
• Startseite nach deinem Geschmack, Material You, AMOLED-Schwarz, App-Sperre mit Fingerabdruck
• Widgets (Tagesplan, Wochenplan, Jetzt & Nächste, Prüfungen & HÜ, Fehlstunden), Schnelleinstellungs-Kachel und Shortcuts
• Wear-OS-App mit Tile und Komplikation: aktuelle und nächste Stunde am Handgelenk
• Mehrere Schulen/Profile, Deutsch und Englisch

Schulpult ist quelloffen, ohne Werbung und ohne Tracking. Deine Zugangsdaten bleiben verschlüsselt auf dem Gerät und gehen nur an den WebUntis-Server deiner Schule.

Schulpult ist kein offizielles Produkt der Untis GmbH. WebUntis ist eine Marke der Untis GmbH.
```

**Full description (EN)**: translate the German text above. Keep the last paragraph: "Schulpult is not an official product of Untis GmbH. WebUntis is a trademark of Untis GmbH."

**Grafiken**
- App-Symbol 512 × 512: [`distribution/play/icon-512.png`](../distribution/play/icon-512.png)
- Vorstellungsgrafik 1024 × 500: [`distribution/play/feature-graphic.png`](../distribution/play/feature-graphic.png)
- Screenshots Handy: einzelne Bildschirme im Format 9:16 liegen in `docs/screenshots/store/`. Neu erzeugen lassen sie sich mit dem Screenshot-Build `flutter build web -t tool/screenshots/main.dart` (Beispieldaten, wird nicht ausgeliefert).
- Screenshots Wear OS: quadratisch 454 × 454 ohne Transparenz in `docs/screenshots/store/de-wear-*.png`, gerendert aus `WearHome` mit Beispieldaten und den Roboto-Schriften des Flutter-SDK.

**Kategorie:** Bildung · **Kontakt:** Website bzw. Issues-Seite des Repositorys

## Fragebögen in der Play Console

- **Datenschutzerklärung:** `https://github.com/NairolfDev/Schulpult/blob/main/docs/PRIVACY.md`. Das Repository muss dafür öffentlich sein.
- **Datensicherheit:**
  - Die App übermittelt Daten nur zur Funktion an den WebUntis-Server der Schule.
  - Angeben: *Personenbezogene Daten → Name, Nutzer-IDs* (Benutzername) als „erfasst“, Zweck „App-Funktionalität“, nicht weitergegeben, Übertragung verschlüsselt, kein Tracking.
  - Die Angaben vor dem Absenden mit dem aktuellen Stand der App abgleichen.
- **Berechtigungen, die Google nachfragen kann:**
  - *Kamera:* nur zum Scannen des Login-QR-Codes. Das Bild verlässt das Gerät nicht.
  - *Biometrie:* App-Sperre über das System. Die App sieht keine biometrischen Daten.
  - *Benachrichtigungen / beim Start ausführen:* Erinnerungen und Änderungs-Benachrichtigungen, auch nach einem Neustart.
  - *Keine exakten Alarme:* Erinnerungen nutzen ungenaue Alarme. `SCHEDULE_EXACT_ALARM` wird nicht angefragt, dafür ist keine Erklärung nötig.
- **Werbung:** Nein.
- **Zielgruppe:**
  - Empfohlen sind 13–15, 16–17 und 18+.
  - Wer „unter 13“ wählt, fällt unter die Familienrichtlinien mit zusätzlichen Anforderungen.
- **Inhaltsbewertung (IARC):** Bildungs-/Nachschlage-App ohne problematische Inhalte. Das ergibt in der Regel USK 0 / PEGI 3.
- **App-Zugriff:**
  - Für die Prüfung braucht Google eine Anmeldung.
  - Schulpult hat keinen Demo-Modus. Gib in der Play Console unter *App-Zugriff* einen WebUntis-Testzugang an: Schule (Server und Schulname), Benutzername und Passwort, z. B. einen eigenen Schüler-Account oder einen Testzugang, den die Schule bereitstellt.
  - Ein Account mit QR-Login (SSO) eignet sich dafür nicht, Google braucht Benutzername und Passwort.
- **Nachrichten/Behörden/Finanzen:** nicht zutreffend.
