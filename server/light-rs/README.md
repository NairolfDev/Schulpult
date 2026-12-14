# Schulpult Light in Rust

Der Rust-Port stellt das Adminpanel, den einmaligen Worker, Google OAuth und `school-fetch` für eine separate Testinstallation bereit. Die Python-Installation unter `server/light/` bleibt der bestehende Betriebsweg. Vorhandene Kalender- und Aufgabenzuordnungen können übernommen werden.

## Einrichtung für eine Testinstallation

1. Das Image vom Repository-Root mit `docker build -f server/light-rs/Dockerfile .` bauen. Es startet als UID/GID `1000:1000`. `SCHULPULT_STATE` zeigt standardmäßig auf `/state`.
2. `init` mit einem eigenen beschreibbaren Zustandsverzeichnis ausführen. Die Datenbank `sync-rust.sqlite3` enthält Job- und Abgleichzustand. `init` läuft auch in einem Container ohne Netzwerk und Schlüsselbund.
3. Für `web`, `oauth` und einen Abgleich mit Schulkonten einen entsperrten Secret Service bereitstellen. `DBUS_SESSION_BUS_ADDRESS` muss auf den erreichbaren Session-Bus zeigen. Der Containerbenutzer braucht Zugriff auf den Socket und den Schlüsselbund. Das Admin-Passwort über die verdeckte Eingabe von `secret-tool` im selben Schlüsselbund hinterlegen.

   ```sh
   secret-tool store --label='Schulpult Light' application schulpult-light profile admin
   ```

4. `oauth` mit der Google-Desktop-OAuth-Konfiguration über stdin starten. Über einen lokalen SSH-Tunnel den Anmeldelink öffnen und Google Kalender und Google Tasks freigeben. Der Callback lauscht auf `127.0.0.1:8765`. Die OAuth-Daten, Schulzugänge und das Admin-Passwort liegen im System-Schlüsselbund.
5. `web` hinter einem HTTPS-Reverse-Proxy betreiben. Der Dienst lauscht auf `127.0.0.1:8790`. Schulzugänge im Panel speichern, Vorschau erstellen und die geprüfte Vorschau freigeben. `worker` verarbeitet die Warteschlange einmalig und plant nach der Freigabe den stündlichen Abgleich von 06:00 bis 20:00 Uhr Wiener Zeit.

## Betrieb auf einem Raspberry Pi

Voraussetzung: 64-Bit-Raspberry-Pi-OS (arm64) mit Docker. Das Image wird in der CI für `linux/arm64` und `linux/amd64` gebaut (ohne Veröffentlichung); auf dem Pi lokal bauen:

```sh
git clone https://github.com/NairolfDev/Units.git && cd Units
docker build -f server/light-rs/Dockerfile -t schulpult-light .
docker volume create schulpult-state
docker run --rm -v schulpult-state:/state schulpult-light init
```

Das Zustandsvolume muss für UID/GID `1000:1000` beschreibbar sein. Dienst starten (Port nur lokal veröffentlichen, HTTPS über einen Reverse-Proxy davor):

```sh
docker run -d --name schulpult-light --restart unless-stopped \
  -v schulpult-state:/state -p 127.0.0.1:8790:8790 schulpult-light web
```

Der Secret Service (Schlüsselbund, siehe oben) muss im Container erreichbar sein, sonst beendet sich `web` sofort.

| Variable | Standard | Bedeutung |
| --- | --- | --- |
| `SCHULPULT_STATE` | `/state` | Zustandsverzeichnis |
| `SCHULPULT_BIND` | `127.0.0.1:8790` (Image: `0.0.0.0:8790`) | Lauschadresse des Panels |
| `SCHULPULT_NTFY_URL` | leer | optionales ntfy-Ziel für Meldungen |
| `QWEN_MODEL_FILE`, `OLLAMA_URL` | leer | optionale lokale Klassifizierung |
| `DBUS_SESSION_BUS_ADDRESS` | – | Session-Bus des Schlüsselbunds |
| `TZ` | `Europe/Vienna` | Zeitzone |

Außerhalb des Containers lauscht das Panel ohne Einstellung nur auf `127.0.0.1`. `SCHULPULT_BIND=0.0.0.0:…` nur setzen, wenn der Port nicht ins Netz veröffentlicht wird (wie oben mit `127.0.0.1:` vor dem Port).

### Gesundheitsprüfung und Stoppen

- `GET /health` antwortet ohne Anmeldung mit `204 No Content`, ohne Inhalt oder Zustandsdaten.
- Das Image enthält einen `HEALTHCHECK`, der `schulpult-light healthcheck` ausführt (Exit-Code 0 = gesund). Status: `docker inspect --format '{{.State.Health.Status}}' schulpult-light`.
- `docker stop` sendet SIGTERM. Das Panel beendet laufende Anfragen und fährt dann sauber herunter (ebenso bei Strg+C).

## Periodischer Betrieb der Testinstallation

Den separaten Befehl `schulpult-light dispatch` beispielsweise minütlich durch einen systemd-Timer oder Cron aufrufen. Er benötigt dasselbe `SCHULPULT_STATE` und denselben erreichbaren, entsperrten Secret Service wie der Worker. Bei Containerbetrieb den Befehl im Rust-Image mit dem eigenen Zustandsvolume und den nötigen Bus-Einstellungen starten. Der Aufruf prüft vorgemerkte Jobs und offene Stunden von 06:00 bis einschließlich 20:59 Uhr Wiener Zeit und führt bei Bedarf den Worker aus. Eine gemeinsame Sperre verhindert parallele Worker; eine bereits belegte Stundenkennung wird auch nach einem Fehler nicht erneut angelegt. Eine verpasste Stunde wird nicht nachgeholt. Der bestehende Python-Dispatcher und dessen Zustandsverzeichnis bleiben getrennt.

Für die optionale Ollama-Klassifizierung gelten weiterhin `QWEN_MODEL_FILE` und `OLLAMA_URL`. Die Funktion übermittelt Kategorie, Titel, Beschreibung und Datum neuer Einträge an den konfigurierten Dienst über eine lokale oder private IP-Adresse. Der HTTP-Client folgt dabei keinem Proxy und keinen Weiterleitungen.

## Benachrichtigungen zustellen

Meldungen (Fristen, Abendübersicht, Fehler) landen zuerst in der lokalen Warteschlange. Ist `SCHULPULT_NTFY_URL` gesetzt, etwa `https://ntfy.example.org/mein-geheimes-thema`, stellen `worker` und `dispatch` offene Meldungen per ntfy-JSON an diesen Dienst zu. Erlaubt sind `https` oder `http` nur für `localhost`/`127.0.0.1`; Zugangsdaten, Query und Unterpfade werden abgelehnt, Weiterleitungen und Proxys nicht verfolgt. Der Themenname dient als Geheimnis und gehört nicht in Logs oder Berichte. Eine Meldung gilt erst nach einer 2xx-Antwort als zugestellt und wird sonst beim nächsten Lauf erneut versucht. Ohne die Variable verlässt nichts den Rechner. Mitteilungstexte enthalten Schulinhalte; den Zieldienst bewusst wählen.

## Kalenderänderungen

Wie in `server/light/` schreibt der Dienst nur in den eigenen Kalender „Schule“ und die Aufgabenliste „Schule“ und kennt genau drei Änderungen: Neu anlegen (mit stabiler, aus Kalender und Schlüssel abgeleiteter Ereigniskennung), Aktualisieren und Übernehmen eines unmarkierten Alteintrags (beides per `PATCH` ohne neue Kennung). Löschen, Verschieben in andere Kalender und das Ändern fremder Einträge gibt es bewusst nicht; unklare Treffer bleiben als „Prüfung“ stehen. Termine mit Beginn vor Ende sind zeitgebunden (Europe/Vienna), alle anderen ganztägig. Priorität und Kategorie stehen in der Beschreibung.

Das Panel zeigt Englisch, wenn der Browser `en` als bevorzugte Sprache sendet, sonst Deutsch. Dasselbe gilt für Fehler- und Protokolltexte; ein Test stellt sicher, dass jeder feste deutsche Text eine englische Entsprechung hat.

## Vorhandene Zuordnungen übernehmen

Nach `init` und vor der Freigabe mit `schulpult-light import-mappings /pfad/zur/python/sync.sqlite3` Kalender- und Aufgabenzuordnungen übernehmen. `SCHULPULT_STATE` zeigt dabei auf das separate Rust-Verzeichnis. Für den Container die Python-Datenbank samt zugehörigen SQLite-Dateien im Quellverzeichnis schreibgeschützt einbinden. Der Import liest die Zuordnungstabelle, ergänzt fehlende Einträge und verwirft bei neuen Zuordnungen die alte Rust-Vorschau. Bestehende Zieleinträge bleiben erhalten. Die Ausgabe enthält die Anzahl der übernommenen Zuordnungen.

Schulzugänge im Rust-Panel einrichten, dasselbe Google-Konto per OAuth freigeben, danach eine neue Vorschau erstellen und prüfen. Sitzungen, Zugangsdaten, Warteschlangen und die Freigabe aus der Python-Installation werden nicht übernommen.

## Prüfung

`cargo test --manifest-path server/light-rs/Cargo.toml --locked` führt die Rust-Tests aus. Der ARM64-Workflow verwendet zusätzlich die unveränderten Python-Tests und prüft Docker-`init` und `/app/school-fetch` ohne Netzwerk. Die Ende-zu-Ende-Prüfung mit einem bereitgestellten Linux-Schlüsselbund und Testkonten steht aus.
