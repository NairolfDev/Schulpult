# Volles Eduvidual (Schulpult 4.2)

## Warum
Der Nutzer will Eduvidual komplett in Schulpult, auch in der Web-App: „das originale eduvidual … nur in bessere UI und cache und keine repeat login notwendig“. Schulpult soll ersetzen, wofür man heute die offizielle Moodle-App öffnet.

## Ziele
- Kurse mit allen Abschnitten und Aktivitäten. Seiten, Foren und Ankündigungen, Tests, Einzelnoten, Kalender und Benachrichtigungen werden in Schulpult angezeigt, nicht nur verlinkt.
- Schreiben: Aufgaben abgeben (Text und Dateien), im Forum antworten und neue Themen anlegen, Benachrichtigungen als gelesen markieren.
- Alles Gelesene liegt offline im Cache und wird zuerst aus dem Cache gezeigt.
- Nur eine Anmeldung: Ein abgelaufener Token wird still erneuert.
- Läuft auf Android, Desktop und in der Web-App.

## Nicht-Ziele (für jetzt)
- Tests (Quiz) in der App beantworten. Schulpult zeigt Versuche, Bestnote und Fristen. Der Test selbst öffnet sich im Browser, schon angemeldet (Auto-Login-Link).
- Nachrichten/Chat, Badges, Wiki, Workshop, H5P.
- SSO-Erneuerung ohne Passwort. Das kommt nur, wenn Nutzer mit Microsoft-Login es brauchen.

## Anti-Ziele
- Keine Abgabe ohne ausdrückliche Bestätigung. Keine Abgabe im Hintergrund oder aus einer Offline-Warteschlange.
- Kein Passwort im Klartext, in Logs oder in Snapshots.

## Ansätze (abgestimmt am 12.12.2026)
1. Erneuerung: **Passwort verschlüsselt im Secure Storage** (gewählt). Erhält der Client einen Session-Fehler (`invalidtoken` …), meldet er sich still neu an, speichert den neuen Token und wiederholt den Aufruf einmal. Die Alternative wäre die Auto-Anmeldung über `privatetoken` und `launch.php`. Sie ist aufwendig und läuft im Web nur über einen Proxy, deshalb verworfen.
2. Schreiben: **nur online, mit Bestätigung** (gewählt). Offline bleibt nur der Textentwurf lokal liegen.
3. Tests: **Ergebnis nativ, Durchführung im Browser mit Auto-Login** (gewählt). Die native Fragen-Darstellung ist ein eigenes Projekt.

## Bauweise
- Client (`packages/schulpult_school/lib/api/eduvidual_client.dart`):
  - `readOnlyFunctions` wird zu `allowedFunctions`, also Lese- plus Schreibfunktionen. Nichts außerhalb der Liste wird je gesendet.
  - Schreibfunktionen werden nur über eigene, benannte Methoden aufgerufen.
  - Neue Lesefunktionen: `mod_page_get_pages_by_courses`, `mod_forum_get_forums_by_courses`, `mod_forum_get_forum_discussions`, `mod_forum_get_discussion_posts`, `mod_quiz_get_quizzes_by_courses`, `mod_quiz_get_user_attempts`, `gradereport_user_get_grade_items`, `core_calendar_get_calendar_events`, `message_popup_get_popup_notifications`, `tool_mobile_get_autologin_key`.
  - Neue Schreibfunktionen: `mod_assign_save_submission`, `mod_assign_submit_for_grading`, Upload über `webservice/upload.php`, `mod_forum_add_discussion_post`, `mod_forum_add_discussion`, `core_message_mark_notification_read`.
- Erneuerung im Client: `restore(token, username:, password:)` und der Rückruf `onTokenRenewed`. Der Store speichert den neuen Token.
- Cache im Store: ein Detail-Snapshot `eduvidual_details` (Schlüssel → JSON). Es gilt „Netz zuerst, sonst Cache“, wie bei `courseContents`. `data:`-Bilder werden vor dem Speichern entfernt. „Cache leeren“ löscht ihn.
- UI:
  - Kursseite (Vollbild) mit Inhalt, Foren, Noten und Tests.
  - Native Ansichten für Seite, Forum/Diskussion, Aufgabe mit Abgabe und Test-Übersicht.
  - Benachrichtigungen und Kalender in einer Eduvidual-Übersicht.
  - Einstieg über Startseiten-Karte, Hausaufgaben und Einstellungen.
- Datenschutz: `docs/PRIVACY.md` ändern, denn das Passwort wird jetzt verschlüsselt gespeichert.
- Web: eduvidual.at erlaubt CORS (`*`). Ob `webservice/upload.php` im Browser geht, wird beim Schreiben geprüft.

## Reihenfolge (kleine Commits auf main)
1. Erneuerung: Client, Store, Secure Storage und Tests.
2. Detail-Cache im Store und Tests.
3. Lesen: Modelle, Client-Methoden und Tests mit Fixtures, je Bereich (Seiten, Foren, Noten, Kalender, Benachrichtigungen, Tests).
4. UI: Kursseite und Detailansichten, l10n de/en.
5. Schreiben: Abgabe, Forum, gelesen markieren. Jeweils Client, Store, UI und Tests.
6. Datenschutz/README, `flutter analyze`, `flutter test`, Wear-Test.
Version 4.2.0 erst nach Freigabe durch den Nutzer.

## Stand nach der Umsetzung (12.12.2026)
- Abweichungen vom Plan:
  - `readOnlyFunctions` bleibt unverändert. Daneben gibt es die eigene Liste `writeFunctions`, die nur `_write` sendet.
  - Kalender über `core_calendar_get_calendar_upcoming_view`.
  - Die Detail-Modelle parsen die Moodle-Antwort direkt (`listFrom`). Der Store cacht die rohe Antwort.
- Auto-Login für Tests ist **nicht** gebaut. `tool_mobile_get_autologin_key` braucht den `privatetoken` und den User-Agent der Moodle-App, und es ist ratenbegrenzt. Tests und „In Eduvidual öffnen“ öffnen den normalen Link, der Browser kann dabei nach der Anmeldung fragen.
- Inhalte (Seiten, Beiträge, Labels) werden als Text dargestellt, ohne Bilder, Tabellen und Einbettungen.
- Abgabe:
  - Vor der ersten Speicherung kommen die erlaubten Teile aus den `configs` der Aufgabe.
  - Nach „Abgeben“ wird der Status neu gelesen. Nur „submitted“ gilt als abgegeben.
  - Alle Dateien zu entfernen geht in Schulpult nicht (ponytail), das geht nur über Eduvidual.
- Web: Laut `curl` mit `Origin` sendet eduvidual.at CORS `*` auch für `upload.php` und `pluginfile.php`.
- Nicht gegen das echte Eduvidual getestet. Das Schreiben prüft der Nutzer zuerst an einer harmlosen Aufgabe.
