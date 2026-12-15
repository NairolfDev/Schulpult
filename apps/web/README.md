# Schulpult Web-Vorschau

`npm ci`, `npm run test:web` und `npm run build:web` im Repository-Root installieren, prüfen und bauen die Web-App. `npm run start:web` startet den lokalen Entwicklungsserver. Das Produktionsbundle liegt in `apps/web/dist/browser`.

Der Browser verwendet den lokalen Pfad `/untis/` und die bestehende Firebase Function `untisProxy`. Der Angular-Entwicklungsserver leitet diesen Pfad an die vorhandene Function weiter. Eduvidual-Aufrufe gehen direkt an Eduvidual. Die Vorschau hält die WebUntis-Sitzung im Tab-Speicher.

Mit dem bestehenden Schulpult-Sync-Konto lassen sich Sprache und Darstellung über Firebase mit Flutter abgleichen. Der Sync verwendet das bestehende Einstellungsdokument. Die Firebase-Anmeldung bleibt im Speicher des laufenden Tabs.

Die separate Hosting-Konfiguration `firebase.preview.json` ist für das Ziel `schulpult-angular-preview` vorgesehen. Vor einer ersten Veröffentlichung muss das Hosting-Ziel eingerichtet werden. Der Workflow baut und prüft die Vorschau. Die Konfiguration des Flutter-Hostings liegt weiterhin im Repository-Root.
