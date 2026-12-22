# Etappe 3: Volle Funktionen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Kursinhalte, Quiz, Sprechstunden, WebUntis-Nachrichten und der Eduvidual-Rest laufen in allen Apps, ohne dass man WebUntis oder Eduvidual öffnen muss.

**Architecture:** Lesen läuft über die Datenschicht aus Etappe 1 (Gespeichertes zuerst), Schreiben geht direkt an den Server und frischt danach den Eintrag auf. Aussehen kommt aus den Rollen der Etappe 2. Quizfragen rendert Moodle als HTML; `assets/quiz/form.js` liest in allen Apps dieselben Felder aus.

**Tech Stack:** Kotlin/Compose, SwiftUI, Angular/TypeScript, Rust. Keine neuen Abhängigkeiten.

**Spec:** `docs/superpowers/specs/2026-12-21-superschulapp-design.md` (Etappe 3), `docs/native/DESIGN.md`.

## Global Constraints

- Gemeinsame Testfälle: `spec/fixtures/superschul.json`. Quizfelder nur über `assets/quiz/form.js`, keine eigene Kopie der Logik. Test: `node tool/check_quiz_form.mjs`.
- **Freigabe:** Eduvidual-Funktionen nur anbieten, wenn ihr Name in `functions` der Site-Info steht. WebUntis-Funktionen nur nach erfolgreicher Antwort. 401, 403, 404 und Rechte-Fehler ergeben „nicht freigegeben“ und blenden den Einstieg aus. Netzfehler tun das nie.
- **Senden und Abgeben nur nach Rückfrage** mit Empfänger bzw. Quizname. Kein automatisches Wiederholen eines Schreibvorgangs. Nach einem Netzfehler steht dort „Unklar, ob es angekommen ist“, und der Server wird neu gelesen.
- Entwürfe (Nachricht, Quizantwort) liegen lokal pro Profil und überleben „Zwischenspeicher leeren“ und App-Neustart. Gelöscht werden sie erst nach bestätigtem Senden.
- Fremdes HTML (Seiten, Fragen, Nachrichten) ist nicht vertrauenswürdig: keine Skripte, keine fremden Server außer dem eigenen Eduvidual, Links öffnen im Browser. Bilder holt die App mit ihrem vorhandenen Dateiweg und setzt sie als `data:` ein (höchstens 5 MB je Bild). Der Token steht nie in HTML, Adressen, Logs oder Cache.
- Kein Passwort im Browser gespeichert. Kein Lila. Texte deutsch und englisch. Bestehende Tests bleiben.
- `server/` nicht ändern.

## Review Focus

1. Netz weg mitten im Quiz: Antworten bleiben, die App sagt es klar, beim Wiederverbinden wird gesichert, nichts geht doppelt raus.
2. Zeitlimit läuft ab, während die App im Hintergrund oder das Gerät im Schlaf ist: Es zählt die Endzeit des Servers. Beim Zurückkehren wird abgegeben bzw. der Stand des Servers gezeigt.
3. Quiz gleichzeitig im Browser weiterbearbeitet oder schon abgegeben: verständliche Meldung, Neuladen vom Server, kein Absturz und kein Überschreiben.
4. Kurs ohne sichtbare Inhalte, gesperrte Aktivität, unbekannter Aktivitätstyp: sichtbar mit Hinweis, unbekannte öffnen im Browser.
5. Schule erlaubt keine Nachrichten, keine Sprechstunden, WebUntis antwortet mit HTML statt JSON: Bereich verschwindet oder zeigt „nicht freigegeben“, der Rest läuft weiter.

---

## Funktionen (für jede Aufgabe gleich)

**A. Kursinhalte** (`core_course_get_contents`)
- Alle Abschnitte mit Text und alle Aktivitäten nach `courseContents.expected`. `opens`: `assign`, `forum`, `quiz` → vorhandene bzw. neue Ansicht in der App; `page` (`mod_page_get_pages_by_courses`), `book` (Kapitel aus den Dateien des Moduls), `glossary` (`mod_glossary_get_entries_by_letter`, `letter=ALL`), `wiki` (`mod_wiki_get_subwiki_pages`), `choice`, `feedback` → Ansicht in der App; `resource`, `folder` → Dateien; `url` → Browser; `label` → Text; `h5pactivity`, `hvp`, `lesson`, `scorm`, `bigbluebuttonbn`, `workshop`, `data` und Unbekanntes → `web`.
- `web`: Android und iOS in einer Web-Ansicht in der App, die nur auf dem eigenen Eduvidual-Host bleibt (Anmeldung macht der Nutzer dort selbst, die App füllt nichts aus). Web und Desktop öffnen den Browser.
- Abhaken: `completion` 1 = `manual`, 2 = `auto`, sonst `none`. Manuell über `core_completion_update_activity_completion_status_manually(cmid, completed)`, sofort sichtbar, bei Fehler zurück.
- Abstimmung: `mod_choice_get_choice_options`, `mod_choice_submit_choice_response(choiceid, responses[])`, Ergebnisse `mod_choice_get_choice_results`. Feedback: `mod_feedback_get_feedback_access_information`, Seiten lesen; Ausfüllen im Browser.
- Kursfilter: laufend, vergangen, künftig.

**B. Quiz**
- Vor dem Start `mod_quiz_get_quiz_access_information` und `mod_quiz_get_quiz_required_qtypes`; Entscheidung nach `quizGate` (`app`, `browser`, `blocked`). Leere Typenliste ergibt `browser`.
- Startdialog nennt Quiz, Zeitlimit, erlaubte und verbrauchte Versuche und dass bei Ablauf automatisch abgegeben wird. Passwortregel: Feld, gesendet als `preflightdata` `quizpassword`, nie gespeichert.
- Laufenden Versuch fortsetzen (`mod_quiz_get_user_attempts`, `status=unfinished`), sonst `mod_quiz_start_attempt`.
- Seite laden `mod_quiz_get_attempt_data(attemptid, page)`, `questions[].html` anzeigen. Fragen mit `needsBrowser` zeigen „Nur im Browser“ mit Link auf denselben Versuch.
- Sichern: 3 s nach der letzten Eingabe `mod_quiz_save_attempt`, davor sofort lokal. Seitenwechsel: `mod_quiz_process_attempt(finishattempt=0)`, dann nächste Seite frisch laden. Nie zwei Schreibvorgänge gleichzeitig.
- Reihenfolge der Seiten folgt `nextpage` und `navmethod` (`sequential` erlaubt kein Zurück).
- Übersicht `mod_quiz_get_attempt_summary` mit offenen Fragen, dann Rückfrage, dann `mod_quiz_process_attempt(finishattempt=1)`. Zeitablauf: `endtime` aus `mod_quiz_get_attempt_access_information`, dann `finishattempt=1&timeup=1`.
- Rückblick `mod_quiz_get_attempt_review`, falls erlaubt; sonst Hinweis von Moodle.
- Android/iOS: Web-Ansicht mit `form.js`, CSP `default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'nonce-…'`, kein Netz- und Dateizugriff, Brücke nur mit `collect`-Ergebnis. Web/Desktop: `iframe` mit `srcdoc`, `sandbox="allow-same-origin"` ohne Skripte, `form.js` läuft im Elternfenster. Gestaltung mit den Rollen des Looks.

**C. WebUntis-Nachrichten** (alle unter `/WebUntis/api/rest/view/`)
- Posteingang aus `incomingMessages` und `readConfirmationMessages`, neueste zuerst (`untisMessages`). Voller Text `v1/messages/{id}` auf allen Plattformen, mit Verlauf `replyHistory`.
- Bestätigen: `POST v1/messages/{id}/read-confirmation`, nur nach Antippen.
- Anhänge: `storageAttachments[].id` → `GET v1/messages/{id des Anhangs}/attachmentstorageurl` → `downloadUrl` mit `additionalHeaders`. Nur `https`, Sitzungs-Cookies und Token gehen nicht an fremde Hosts mit.
- Schreiben: `v1/messages/permissions` (`untisPermissions`), Empfänger `v1/messages/recipients/static/persons` (`untisRecipients`), Senden `POST v2/messages/users` als Multipart nach `untisSend`. Antworten `v2/messages/{id}/reply` nach `untisReply`, nur wenn `isReplyAllowed`. Anhänge bis `maxFileSize` und `maxFileCount`.
- Gesendet: `v1/messages/sent`, falls `showSentTab`. Badge aus `v1/messages/status` (`unreadMessagesCount`).

**D. WebUntis-Rest**
- Stundendetails (`rest/view/v2/calendar-entry/detail`) auf Android und iOS wie in Web und Desktop: Thema, Hausübung, Notizen, Anhänge.
- Sprechstunden, nur ansehen: `/WebUntis/api/public/officehours/classes`, `/settings`, `/hours?date=YYYYMMDD&klasseId=` (eigene Klasse vorausgewählt, Woche wechselbar), Zeilen nach `officeHours.expected`, unbekannte Zeilen überspringen. Frist 7 Tage für Klassen, 15 Minuten für Zeiten.
- Klassendienste `/WebUntis/api/classreg/classservices?startDate&endDate&elementId`, Befreiungen `/WebUntis/api/classreg/exemptions?startDate&endDate&studentId`, Klassenbucheinträge `/WebUntis/api/classreg/classregevents?…&studentId` als Ersatz, wenn die bisherige Abfrage gesperrt ist. Zeilenformat der ersten beiden ist nicht bestätigt: nur erkannte Felder (Name, Datum von/bis, Text, Grund) zeigen, sonst ausblenden.

**E. Eduvidual-Rest**
- Anmeldung im Browser (Bildungsportal) auf allen Plattformen. Referenz: `EduvidualClient.newPassport`, `ssoLaunchUri`, `tokenFromSsoLink` in `packages/schulpult_school/lib/api/eduvidual_client.dart` und ihr Ablauf in `lib/features/eduvidual/`. Signaturprüfung mit dem eigenen `passport` ist Pflicht. Web: Link einfügen, falls die Umleitung nicht zurück in die Seite führt; Token im Web nur für die Sitzung.
- Alle offenen Fristen in einem Aufruf `core_calendar_get_action_events_by_timesort`. Ersetzt auf iOS den Abruf je Kurs, auf Android die Frist nur geöffneter Kurse. Erinnerungen und Startseite benutzen ihn.
- Kommende Termine (`core_calendar_get_calendar_upcoming_view`) auf Android und iOS.
- Notenübersicht aller Kurse (`gradereport_overview_get_course_grades`).
- Direktnachrichten: `core_message_get_conversations`, `core_message_get_conversation_messages`, `core_message_send_messages_to_conversation`, Badge `core_message_get_unread_conversations_count`. Nur bestehende Unterhaltungen.
- Foren: ältere Diskussionen nachladen. Android: Abgaben ohne Entwurfsmodus bearbeitbar, Kommentar und Dateien der Lehrkraft sichtbar.
- Dateien vorausladen nach `filePrefetch` aus Etappe 1, soweit dort noch offen.

### Task 1: Android (`apps/android-native`)
### Task 2: iOS (`apps/ios-native`)
### Task 3: Web, Desktop, Rust-Kern (`libs/ui`, `apps/web`, `apps/desktop`, `crates/schulpult-core`)

Jede Aufgabe:

- [ ] Parser und Entscheidungen als reine Funktionen mit Tests gegen jeden Block von `superschul.json`; zuerst schreiben, müssen fehlschlagen.
- [ ] Netzfunktionen mit Test-Server bzw. Attrappe: Name, Parameter, Fehler, „nicht freigegeben“, kein doppeltes Senden, kein Token an fremde Hosts.
- [ ] Quizablauf als Zustandsmaschine ohne Oberfläche, Tests für Review Focus 1 bis 3.
- [ ] Ansichten A bis E in eigenen Dateien, nicht in den großen Bestandsdateien.
- [ ] Einstiege: „Mehr“ (Sprechstunden, Dienste), Nachrichten mit Reitern Schule und Eduvidual, Kurse mit Inhalten.
- [ ] Alle Tests und Builds der Codebasis grün.
- [ ] Web zusätzlich: `apps/web/test/fake-school.mjs` um diese Schnittstellen erweitern, damit Quiz, Kurs, Nachrichten und Sprechstunden im Browser durchgespielt werden können.

Die Uhren bekommen in dieser Etappe nichts Neues.
