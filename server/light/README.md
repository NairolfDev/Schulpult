# Schulpult Light auf einem ARM64-Server

Light verwendet die gemeinsamen Dart-Clients in packages/schulpult_school. Der
Webdienst ist für den Zugriff über einen HTTPS-Reverse-Proxy im Tailnet gedacht.
Der Container lauscht auf dem Host nur an 127.0.0.1:8790. Der einmalige OAuth-Callback
lauscht auf 127.0.0.1:8765.

## Google und erste Vorschau

1. Einen beschreibbaren eigenen Kalender **Schule** anlegen. Eine fehlende
   Aufgabenliste **Schule** wird erst beim freigegebenen Schreibvorgang erstellt.
2. Google Calendar API und Google Tasks API aktivieren und einen Desktop-OAuth-Client
   in Google Cloud erstellen. Die JSON-Datei geschützt als
   /opt/stacks/schulpult-light/state/credentials.json auf den Pi übertragen.
3. Eine SSH-Sitzung mit lokalem Tunnel öffnen:

   ```bash
   ssh -L 8765:127.0.0.1:8765 oberh@192.168.68.123
   cd /opt/stacks/schulpult-light
   chmod 600 state/credentials.json
   docker compose run --rm --no-deps light oauth
   ```

   Auf dem Rechner, auf dem die SSH-Sitzung läuft, den ausgegebenen Link öffnen
   und die Google-Berechtigungen bestätigen. Der temporäre Callback endet nach
   der Bestätigung. OAuth-Apps im Google-Testing-Modus können eine erneute
   Anmeldung erfordern.
4. Über das HTTPS-Webpanel die Schulzugänge speichern und **Vorschau erstellen**
   wählen. Eindeutige Alt-Einträge werden vorgeschlagen. Mehrdeutige Einträge
   bleiben zur Prüfung stehen. Erst **Vorschau freigeben und starten** erlaubt
   Google-Schreibzugriffe und aktiviert den Zeitplan.

## Entwicklung und Veröffentlichungen

- Engine-Tests: `python -m unittest discover -s server/light -p 'test_*.py'`.
- Image aus dem Repo bauen: `docker build -f server/light/Dockerfile .`.
- Ein Tag wie `schulpult-light-v0.1.0` baut und prüft das ARM64-Image vor dem
  Upload als Release-Anhang. Der Pi prüft die Archiv-Prüfsumme, sichert SQLite
  und kehrt bei einem fehlgeschlagenen Healthcheck zur vorigen Version zurück.
