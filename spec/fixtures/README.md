# Gemeinsame Test-Fixtures

`watch_payload.json` enthält einen synthetischen Stundenplan im gemeinsamen Uhrformat v1 und fünf Zeitpunkte zum Prüfen der aktuellen und nächsten Stunde. Entfallene Stunden bleiben in der Liste und zählen bei der Auswahl der aktuellen und nächsten Stunde nicht. Die Zeitwerte sind lokale Schulzeiten. [Flutter-Payload](../../packages/units_watch_payload/).

Diese UTF-8-JSON-Dateien sind synthetische Testfälle für gemeinsame Parser und
fachliche Regeln. Sie enthalten keine Zugangsdaten, echten Personen oder echten
Schul-URLs. `school.example` ist ein Platzhalter und kein erlaubter
Eduvidual-Download-Host. Die äußeren Schlüssel gruppieren Testfälle; sie sind
kein Teil des jeweiligen Serverprotokolls. Änderungen an erwarteten Ergebnissen
sollen wie Änderungen am gemeinsamen Vertrag geprüft werden.

| Datei | Inhalt und erwartete Bedeutung | Beleg im Projekt |
| --- | --- | --- |
| `webuntis.json` | JSON-RPC-Stunde mit Datum `YYYYMMDD` und Uhrzeit `HHMM`, Berechtigungsfehler -8509, Hausübung mit Stundenreferenz. | `test/webuntis_client_test.dart`, `packages/schulpult_school/lib/api/webuntis_client.dart` |
| `eduvidual.json` | Beispielhafte Site-Info ohne Server-Release, Kursseite und leere Abschlussseite, Aufgaben inklusive Frist `0` und Anhang, ungültiges Token. Unix-Zeitstempel sind Sekunden. `nextoffset` ist ein Offset; eine leere Seite beendet die Abfrage. | `test/fixtures/eduvidual/`, `test/eduvidual_client_test.dart`, `packages/schulpult_school/lib/api/eduvidual_client.dart` |
| `eduvidual_details.json` | Forum-Beiträge einschließlich Sortierung und Löschung, Quiz und Benachrichtigungen mit erwarteten Modellergebnissen. | `test/eduvidual_details_test.dart`, `test/support/eduvidual_fake.dart` |
| `eduvidual_write.json` | Erwartete Reihenfolge und Formularfelder für Abgabe, Antwort und Diskussion; Fehler bei Upload bzw. Moodle-Warnung. Felder sind Teilmengen. | `test/eduvidual_write_test.dart`, `packages/schulpult_school/lib/api/eduvidual_client.dart` |
| `firestore_wire.json` | Firestore-REST-Dokumente und Commit-Anfragen für `settings` und `p_…`: typisierte Werte, Update-Maske und Preconditions; Konflikt führt zum erneuten Lesen und Zusammenführen, höchstens drei Wiederholungen. | `lib/core/sync/device_sync.dart`, `test/device_sync_test.dart` |
| `course_mapping.json` | Kursnamen, Zuordnung und Schuljahresgrenze am 1. September. Fehlende `parsed`-Felder bedeuten keine Parser-Erwartung; `null` ist ein erwartetes negatives Ergebnis. | `test/eduvidual_client_test.dart` (Gruppe `course names`) |
| `offline.json` | Ein Snapshot bleibt auf sein Profil beschränkt; ein anderes Profil hat hier keinen Snapshot. Dies beschreibt Verhalten, kein portables Speicherformat. | `test/webuntis_client_test.dart` (Gruppe `LocalCache round-trip`), `lib/core/storage/local_cache.dart` |
| `sync_merge.json` | Logische Sync-Einträge `{t,v}`: `t` ist Millisekunden seit Epoch, `v` JSON-Text oder `null` als Löschmarkierung. Pro Schlüssel gewinnt der größere Zeitstempel, bei Gleichstand die entfernte Seite. `expected_live_values` lässt Löschmarkierungen aus; beim ersten Sync wird lokaler Bestand mit `t=0` gestempelt. | `lib/core/sync/sync_merge.dart` |

4.2.0 bezeichnet die Schulpult-App-Version mit vollem Eduvidual-Umfang,
nicht ein behauptetes Moodle-Server-Release. Die Site-Info ist ein
konstruiertes Beispiel; welche Funktionen eine Installation freischaltet, muss
der Client anhand ihrer tatsächlichen Antwort prüfen. `sync_merge.json` zeigt
die logische Merge-Ebene; `firestore_wire.json` zeigt exemplarisch deren
Firestore-REST-Kodierung, ohne Authentifizierung. Der Profil-Dokumentname
ist ein synthetischer Hash-Platzhalter. Offline- und Sync-Fixtures enthalten
keine Zugangsdaten.

Rust-, Kotlin-, Swift- und Angular-Tests können dieselben Dateien als
Testressourcen laden und die jeweiligen inneren Werte mit ihren Parser- bzw.
Regelergebnissen vergleichen. JSON-Objektreihenfolge ist nicht relevant;
Listenreihenfolge bleibt relevant. Für JSON-Texte in `v` ist der Stringwert zu
vergleichen, nicht das umgebende JSON-Objekt. Die Dateien spezifizieren keine
plattformabhängige Speicherung oder UI.

Noch offen sind insbesondere anonymisierte Vertragsaufnahmen realer Server,
weitere Moodle-Funktionsvarianten und Schreibvorgänge, WebUntis-REST- und
Fehlervarianten, weitere Firestore-Wirevarianten und ausführliche Konflikt-/Retry-Abläufe sowie eine
in allen vier Implementierungen ausführbare Konformitätstestsuite. Diese
Beispiele allein garantieren keine Server- oder Plattformkompatibilität.
