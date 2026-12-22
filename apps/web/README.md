# Schulpult Web-Vorschau

`npm ci`, `npm run test:web` und `npm run build:web` im Repository-Root installieren, prüfen und bauen die Web-App. `npm run start:web` startet den lokalen Entwicklungsserver. Das Produktionsbundle liegt in `apps/web/dist/browser`.

Der Browser verwendet den lokalen Pfad `/untis/` und die bestehende Firebase Function `untisProxy`. Der Angular-Entwicklungsserver leitet diesen Pfad an die vorhandene Function weiter. Eduvidual-Aufrufe gehen direkt an Eduvidual. Die WebUntis-Sitzung bleibt im Arbeitsspeicher des Tabs; das Passwort dient nur zum Anmelden und wird nicht aufbewahrt. Schuldaten liegen je Profil in IndexedDB (`schulpult-cache`): Nach dem Neuladen zeigt die App den gespeicherten Stand des zuletzt benutzten Profils und bietet die Anmeldung zum Aktualisieren an. Abmelden löscht ihn.

`src/pwa/sw.js` hält nur die App-Hülle (Seite, Skript, Bilder) bereit und nie Antworten der Schule. Sie startet aus dem Speicher; eine neue Version gilt ab dem nächsten Start. `flutter_service_worker.js` übergibt Browser mit der alten Flutter-App an den neuen Service Worker.

## Ausprobieren ohne Schule

```sh
npm run build:web
node apps/web/test/fake-school.mjs --port 4300 --delay 3000
```

Dann `http://localhost:4300` öffnen: Server `demo.webuntis.com`, Schule `demo`, Benutzer `max`, beliebiges Passwort (`falsch` wird abgelehnt), Eduvidual ebenso. `http://localhost:4300/__fake/` schaltet Netz und Verzögerung um, lässt Token oder Sitzung ablaufen und zeigt das Protokoll der Anfragen.

Mit dem bestehenden Schulpult-Sync-Konto lassen sich Sprache und Darstellung über Firebase mit Flutter abgleichen. Der Sync verwendet das bestehende Einstellungsdokument. Die Firebase-Anmeldung bleibt im Speicher des laufenden Tabs.

Die separate Hosting-Konfiguration `firebase.preview.json` ist für das Ziel `schulpult-angular-preview` vorgesehen. Vor einer ersten Veröffentlichung muss das Hosting-Ziel eingerichtet werden. Der Workflow baut und prüft die Vorschau. Die Konfiguration des Flutter-Hostings liegt weiterhin im Repository-Root.
