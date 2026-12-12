# API-Vertrag für native Clients

Stand: Schulpult-App 4.2.0 mit vollständiger Eduvidual-Integration. Die Versionsnummer bezeichnet die App und keine Moodle-Serverversion. Dieser Vertrag beschreibt beobachtetes Clientverhalten, keine Zusage der jeweiligen Serverbetreiber. Berechtigungen und verfügbare Funktionen hängen vom Konto und der Schule ab. Referenzimplementierungen: [WebUntis](../../packages/schulpult_school/lib/api/webuntis_client.dart), [Schulsuche](../../lib/core/api/school_search_client.dart), [Eduvidual](../../packages/schulpult_school/lib/api/eduvidual_client.dart), [Gerätesynchronisierung](../../lib/core/sync/device_sync.dart). Beispiele verwenden ausschließlich Platzhalter; IDs sind künstlich. Wo nicht anders angegeben, sind JSON-Beispiele synthetisch und aus der jeweiligen Implementierung abgeleitet.

## WebUntis

Alle folgenden Pfade beziehen sich auf den konfigurierten Schulserver `https://untis.example`. Die Schulsuche sendet JSON-RPC `searchSchool` an den konfigurierten mobilen Suchendpunkt `/ms/schoolquery2`, mit `params: [{"search":"…"}]`; unter drei Zeichen wird keine Anfrage gesendet. `result.schools` enthält Treffer, Fehlercode `-6003` bedeutet zu viele Treffer.

Anmeldung mit Passwort: `POST /WebUntis/jsonrpc.do?school=<kodierter-loginname>`, JSON-RPC `authenticate`, `params: {user, password, client: "Schulpult"}`. `result.sessionId`, `personId`, `personType`, `klasseId` und Set-Cookie bilden die Sitzung; falls nötig wird `JSESSIONID` aus `sessionId` ergänzt. Bei QR-App-Anmeldung erstellt der Client aus dem vom Benutzer bereitgestellten App-Secret einen zeitabhängigen OTP und sendet `getUserData2017` an `POST /WebUntis/jsonrpc_intern.do?m=getUserData2017&school=<…>&v=i2.2` mit `params: [{auth: {clientTime, user, otp}}]`. Hier stammt die Sitzung aus dem Cookie und die Person aus `result.userData`; falls die Person fehlt, wird bei vorhandenem Bearer-Token `app/data` abgefragt. Für REST wird zusätzlich `GET /WebUntis/api/token/new` versucht; ein Fehlschlag ist bei der Anmeldung nicht fatal. Tokens und Cookies gehören in sicheren gerätespezifischen Speicher.

Synthetische Passwortanfrage:

```json
{"id":"1","method":"authenticate","params":{"user":"<benutzer>","password":"<passwort>","client":"Schulpult"},"jsonrpc":"2.0"}
```

Weitere JSON-RPC-Aufrufe erfolgen mit Sitzung an `jsonrpc.do?school=…`, jeweils als `{id, method, params, jsonrpc: "2.0"}`. `logout` beendet die Sitzung.

| Methode | Parameter und Zweck |
| --- | --- |
| `getTimetable` | `options.element` mit `id`, `type`, `startDate`, `endDate` im Format `YYYYMMDD`; Info-, Vertretungs-, Lehrstoff-, Stunden- und Gruppenflags sowie Felder für Klassen, Räume, Fächer und Lehrkräfte |
| `getTeachers`, `getKlassen`, `getRooms`, `getSubjects`, `getTimegridUnits` | `{}`; Stammdaten bzw. Zeitraster; eingeschränkte Stammdaten können leer sein |
| `getCurrentSchoolyear`, `getHolidays` | `{}`; Schuljahr bzw. Ferien |
| `getClassregEvents` | `startDate`, `endDate`; bei nicht unterstützter RPC-Antwort REST-Fallback, Auth-, Netzwerk- und Berechtigungsfehler werden weitergegeben |

REST-Aufrufe verwenden Sitzungs-Cookies und, sofern verfügbar, Bearer-Token. Zeiträume sind, sofern nicht anders angegeben, `YYYYMMDD`.

| Methode und Pfad unter `/WebUntis/api` | Zweck / Parameter |
| --- | --- |
| GET `/classreg/absences/students` | `startDate`, `endDate`, `studentId`, `excuseStatusId=-1` |
| POST `/classreg/absences/students` | Selbstmeldung: `studentId`, Datums- und Zeitgrenzen, `reason`, `text`; nur auf Nutzeraktion |
| GET `/exams` | Zeitraum, optional `studentId`, `klasseId=-1`, `withGrades=true` |
| GET `/homeworks/lessons` | Zeitraum; Hausaufgaben und Unterrichtsbezüge |
| GET `/classreg/events` | Zeitraum; optionaler Fallback für Klassenbucheinträge |
| GET `/public/news/newsWidgetData` | `date`; Schulnachrichten |
| GET `/rest/view/v2/calendar-entry/detail` | `elementId`, `elementType`, ISO-`startDateTime`, ISO-`endDateTime`, `homeworkOption=DUE`; Unterrichtsdetails und Anhänge |
| GET `/rest/view/v1/app/data` | Kontodaten und Schulkontext |
| GET `/public/timetable/weekly/pageconfig` | `type=1`, ISO-`date`, `isMyTimetableSelected=true`; Klassenelemente |
| GET `/classreg/grade/gradeList` | `personId`, Zeitraum; freigegebene Noten |
| GET `/rest/view/v1/messages` | Posteingang |
| GET `/rest/view/v1/messages/{id}` | Nachrichtendetail; der Server markiert sie dabei als gelesen |

Optionale, teils undokumentierte Endpunkte können fehlen oder 403 liefern; Antworten werden defensiv interpretiert. Ein Lesen des Nachrichtendetails hat die genannte Servernebenwirkung. Siehe [WebUntis-Tests](../../test/webuntis_client_test.dart) für Testantworten und Fehlerfälle.

## Eduvidual / Moodle

Basis-URL ist die konfigurierte Moodle-Site `https://moodle.example`. Passwortlogin: `POST /login/token.php` als Formular mit `username`, `password`, `service=moodle_mobile_app`; niemals Zugangsdaten in der URL. Alternativ Browser-SSO über `/admin/tool/mobile/launch.php` mit `service`, zufälligem `passport` und `urlscheme=moodlemobile`; der Client prüft den zurückgegebenen Passport-Bezug und ruft danach Site-Info ab. Bei `invalidtoken` bzw. anderen im Client definierten Sitzungscodes erfolgt höchstens eine gemeinsame Token-Erneuerung mit gespeicherten Zugangsdaten und ein erneuter Aufruf. Timeouts werden insbesondere bei Schreiboperationen nicht automatisch wiederholt.

Die Tokenantwort unten ist aus [token_ok.json](../../test/fixtures/eduvidual/token_ok.json) übernommen; der Token ist ein Dummy:

```json
{"token":"dummy-wstoken-0001","privatetoken":null}
```

Moodle-Aufrufe: `POST /webservice/rest/server.php`, Formularfelder `wstoken`, `wsfunction`, `moodlewsrestformat=json` und Funktionsparameter. Verschachtelte Werte werden als Moodle-Formularschlüssel abgeflacht, z. B. `courseids[0]=1`. Moodle-Fehler sind JSON-Objekte mit `exception` und `errorcode`; ein Beispiel liegt in [invalidtoken.json](../../test/fixtures/eduvidual/invalidtoken.json). HTTP 403/404 bedeutet Schnittstelle nicht verfügbar; 429/5xx und Timeouts werden als Netzwerkfehler behandelt. Site-Info prüft, soweit eine Funktionsliste vorhanden ist, die erforderlichen Kurs- und Aufgabenfunktionen.

### Lesefunktionen

| `wsfunction` | Parameter / Funktion |
| --- | --- |
| `core_webservice_get_site_info` | `{}`; Identität und angebotene Funktionen |
| `core_course_get_enrolled_courses_by_timeline_classification` | `classification` (`inprogress` oder `all`), `limit=50`, `offset`; Paging bis leere Seite oder fehlendem/nicht steigendem `nextoffset`, höchstens 40 Seiten |
| `mod_assign_get_assignments` | `courseids`; nie mit leerer Liste aufrufen, da Moodle sonst alle liefern kann |
| `mod_assign_get_submission_status` | `assignid`; Abgabe- und Bewertungsstatus |
| `core_calendar_get_action_events_by_timesort` | `timesortfrom` als Unix-Sekunden, `limitnum` |
| `core_course_get_contents` | `courseid`; Abschnitte, Aktivitäten, Dateien |
| `gradereport_overview_get_course_grades` | `{}`; Kursgesamtnoten |
| `mod_page_get_pages_by_courses`, `mod_forum_get_forums_by_courses`, `mod_quiz_get_quizzes_by_courses` | `courseids`; Seiten, Foren bzw. Tests |
| `mod_forum_get_forum_discussions` | `forumid`, `sortorder=-1`, `page=0`, `perpage` |
| `mod_forum_get_discussion_posts` | `discussionid` |
| `mod_quiz_get_user_attempts` | `quizid`, `status=all` |
| `gradereport_user_get_grade_items` | `courseid`, `userid` |
| `core_calendar_get_calendar_upcoming_view` | `{}`; Kalender |
| `message_popup_get_popup_notifications` | `useridto`, `limit`, `offset=0`, `newestfirst=1` |

Kurs-, Aufgaben- und Site-Info-Antworten sowie Paginierung und Fehler sind in [test/fixtures/eduvidual](../../test/fixtures/eduvidual) und [eduvidual_client_test.dart](../../test/eduvidual_client_test.dart) belegt. Weitere Detailantworten und Schreibfälle stehen in den Eduvidual-Tests; für nicht vorhandene Fixtures ist die Implementierung maßgeblich.

### Nutzerinitiierte Änderungen und Dateien

Synchronisierung verwendet ausschließlich die Leseliste oben. Änderungen erfolgen nur durch explizite Aktionen:

| Aufruf | Parameter / Wirkung |
| --- | --- |
| `mod_assign_save_submission` | `assignmentid`, `plugindata` mit optional `onlinetext_editor` (`text`, `format=1`, `itemid=0`) und `files_filemanager`; bei deaktivierten Entwürfen kann das Speichern bereits abgeben |
| `mod_assign_submit_for_grading` | `assignmentid`, `acceptsubmissionstatement` |
| `mod_forum_add_discussion_post` | `postid`, `subject`, `message`, `messageformat=1` |
| `mod_forum_add_discussion` | `forumid`, `subject`, `message`, `messageformat=1` |
| `core_message_mark_notification_read` | `notificationid` |

Warnungen in Schreibantworten gelten als fehlgeschlagene Änderung. Datei-Upload erfolgt zunächst als Multipart-`POST /webservice/upload.php` mit `token`, `filearea=draft`, `itemid=0`, Dateien `file_1` usw.; die zurückgegebene `itemid` wird für die vollständige neue Dateiliste beim Speichern verwendet. Upload allein gibt nicht ab. Datei-Downloads nutzen HTTPS und ausschließlich denselben Site-Host, optional mit/ohne `www.`; `pluginfile.php` wird zu `webservice/pluginfile.php` und das Token als Queryparameter ergänzt. Das Token darf nicht an fremde Hosts gehen. JSON-Fehler und Login-HTML sind keine Dateien.

## Firebase und Firestore

Die bestehende geräteübergreifende Synchronisierung verwendet Firebase Auth REST: `accounts:signUp`, `accounts:signInWithPassword`, `accounts:sendOobCode` und `securetoken.googleapis.com/v1/token` für Refresh. Firestore wird mit Firebase-ID-Token über REST gelesen (`GET` Dokument) und mittels `documents:commit` geschrieben. Die öffentliche Clientkonfiguration ersetzt keine Autorisierung. Es werden Einstellungen und pro aktivem Schulprofil Noten und Planerdaten synchronisiert; Schul-Zugangsdaten gehören nicht in diesen Vertrag.

Pfade: `users/{uid}/schulpult/settings` und `users/{uid}/schulpult/p_<20 lowercase Hex-Zeichen>`. Die Profil-ID entsteht aus den normalisierten Werten Server-Host, Schul-Loginname und Benutzername, mit `|` verbunden, als erste 20 Hex-Zeichen von SHA-1. Jedes dynamische Feld enthält `{t: int, v: string|null}`; `null` ist ein Löschmarker. Lokale und entfernte Felder werden zeitstempelbasiert zusammengeführt. `updateMask` und `currentDocument` (`exists=false` oder `updateTime`) schützen parallele Änderungen; bei Konflikten wird erneut gelesen und begrenzt wiederholt. Synchronisiert wird beim Start, Wiederaufnehmen, im Vordergrund alle zwei Minuten und nach lokalen Änderungen mit kurzer Entprellung. Details und Konfliktfälle: [device_sync.dart](../../lib/core/sync/device_sync.dart), [sync_merge.dart](../../lib/core/sync/sync_merge.dart), [Tests](../../test/device_sync_test.dart).

Die bestehenden [Firestore-Regeln](../../firestore.rules) erlauben Eigentümern `list` auf der Schulpult-Unterkollektion und `get/create/update/delete` nur für `settings` oder `p_[0-9a-f]{20}`. Tiefere Unterkollektionen sind nicht freigegeben; diese Schulpult-Regel hat keine Build-Sperre. Die Regeln validieren weder jedes dynamische Feld noch dessen Inhalt; das Dokument unterliegt dem Firestore-Größenlimit. Native Clients müssen dieselben Regeln und Datenformen einhalten. Diese Phase ändert keine Regeln.

## Kanonische Anfragebeispiele

Die folgenden Beispiele sind synthetisch und aus den oben verlinkten Clientimplementierungen abgeleitet. Sie verwenden ausschließlich Platzhalter und künstliche Werte. Jedes Objekt bezeichnet genau einen Aufruf. Bei GET sind `query` und `headers` die URL-Parameter und Header, kein JSON-Body. Bei Formularen zeigt `form` die tatsächlichen Zeichenketten vor der URL-Kodierung. HTTP- und JSON-RPC-Hüllen sind bei wiederholten Aufrufen jeweils angegeben. Die Beispiele legen keine zusätzlichen Serverfunktionen fest.

### WebUntis Anmeldung und JSON-RPC

```json
[
  {"aufruf":"Schulsuche", "method":"POST", "path":"/ms/schoolquery2", "body":{"id":"units-1","method":"searchSchool","params":[{"search":"Beispiel"}],"jsonrpc":"2.0"}},
  {"aufruf":"Passwortanmeldung", "method":"POST", "path":"/WebUntis/jsonrpc.do?school=<schule>", "body":{"id":"1","method":"authenticate","params":{"user":"<benutzer>","password":"<passwort>","client":"Schulpult"},"jsonrpc":"2.0"}},
  {"aufruf":"QR-Anmeldung", "method":"POST", "path":"/WebUntis/jsonrpc_intern.do?m=getUserData2017&school=<schule>&v=i2.2", "body":{"id":"2","method":"getUserData2017","params":[{"auth":{"clientTime":1800000000000,"user":"<benutzer>","otp":123456}}],"jsonrpc":"2.0"}},
  {"aufruf":"Bearer-Token", "method":"GET", "path":"/WebUntis/api/token/new", "headers":{"Cookie":"JSESSIONID=<sitzung>","Accept":"text/plain, application/json"}},
  {"aufruf":"Stundenplan", "method":"POST", "path":"/WebUntis/jsonrpc.do?school=<schule>", "body":{"id":"3","jsonrpc":"2.0","method":"getTimetable","params":{"options":{"element":{"id":1,"type":5},"startDate":20270111,"endDate":20270117,"showInfo":true,"showSubstText":true,"showLsText":true,"showLsNumber":true,"showStudentgroup":true,"klasseFields":["id","name","longname"],"roomFields":["id","name","longname"],"subjectFields":["id","name","longname"],"teacherFields":["id","name","longname"]}}}},
  {"aufruf":"Lehrkräfte", "method":"POST", "path":"/WebUntis/jsonrpc.do?school=<schule>", "body":{"id":"4","jsonrpc":"2.0","method":"getTeachers","params":{}}},
  {"aufruf":"Klassen", "method":"POST", "path":"/WebUntis/jsonrpc.do?school=<schule>", "body":{"id":"5","jsonrpc":"2.0","method":"getKlassen","params":{}}},
  {"aufruf":"Räume", "method":"POST", "path":"/WebUntis/jsonrpc.do?school=<schule>", "body":{"id":"6","jsonrpc":"2.0","method":"getRooms","params":{}}},
  {"aufruf":"Fächer", "method":"POST", "path":"/WebUntis/jsonrpc.do?school=<schule>", "body":{"id":"7","jsonrpc":"2.0","method":"getSubjects","params":{}}},
  {"aufruf":"Zeitraster", "method":"POST", "path":"/WebUntis/jsonrpc.do?school=<schule>", "body":{"id":"8","jsonrpc":"2.0","method":"getTimegridUnits","params":{}}},
  {"aufruf":"Schuljahr", "method":"POST", "path":"/WebUntis/jsonrpc.do?school=<schule>", "body":{"id":"9","jsonrpc":"2.0","method":"getCurrentSchoolyear","params":{}}},
  {"aufruf":"Ferien", "method":"POST", "path":"/WebUntis/jsonrpc.do?school=<schule>", "body":{"id":"10","jsonrpc":"2.0","method":"getHolidays","params":{}}},
  {"aufruf":"Klassenbuch", "method":"POST", "path":"/WebUntis/jsonrpc.do?school=<schule>", "body":{"id":"11","jsonrpc":"2.0","method":"getClassregEvents","params":{"startDate":20270111,"endDate":20270117}}},
  {"aufruf":"Abmeldung", "method":"POST", "path":"/WebUntis/jsonrpc.do?school=<schule>", "body":{"id":"12","jsonrpc":"2.0","method":"logout","params":{}}}
]
```

Sitzungsgebundene JSON-RPC-Aufrufe senden den Cookie-Header. Der Token-Endpunkt kann reinen Text, einen JSON-String oder ein Objekt mit `token`, `jwt` oder `result` zurückgeben. HTTP 401 und RPC-Code `-8520` lösen höchstens eine erneute Anmeldung und Wiederholung aus. `-8509` steht für fehlende Berechtigung und `-32601` für eine fehlende Methode. Die lokale Sitzung wird bei der Abmeldung auch bei fehlgeschlagenem Serveraufruf gelöscht.

### WebUntis REST

Alle Beispiele nutzen den Präfix `/WebUntis/api`. Der Client sendet `Accept: application/json`, vorhandene Sitzungscookies und gegebenenfalls `Authorization: Bearer <token>`. JSON-POSTs senden zusätzlich `Content-Type: application/json`.

```json
[
  {"aufruf":"Fehlzeiten", "method":"GET", "path":"/classreg/absences/students", "query":{"startDate":20270111,"endDate":20270117,"studentId":1,"excuseStatusId":-1}},
  {"aufruf":"Fehlzeit melden", "method":"POST", "path":"/classreg/absences/students", "body":{"studentId":1,"startDate":20270111,"endDate":20270111,"startTime":0,"endTime":2359,"reason":"Krankheit","text":""}},
  {"aufruf":"Prüfungen", "method":"GET", "path":"/exams", "query":{"startDate":20270111,"endDate":20270117,"studentId":1,"klasseId":-1,"withGrades":true}},
  {"aufruf":"Hausaufgaben", "method":"GET", "path":"/homeworks/lessons", "query":{"startDate":20270111,"endDate":20270117}},
  {"aufruf":"Klassenbuch-Fallback", "method":"GET", "path":"/classreg/events", "query":{"startDate":20270111,"endDate":20270117}},
  {"aufruf":"Schulnachrichten", "method":"GET", "path":"/public/news/newsWidgetData", "query":{"date":20270111}},
  {"aufruf":"Unterrichtsdetails", "method":"GET", "path":"/rest/view/v2/calendar-entry/detail", "query":{"elementId":1,"elementType":5,"startDateTime":"2027-01-11T08:00:00","endDateTime":"2027-01-11T08:50:00","homeworkOption":"DUE"}},
  {"aufruf":"App-Daten", "method":"GET", "path":"/rest/view/v1/app/data", "query":{}},
  {"aufruf":"Klassenkonfiguration", "method":"GET", "path":"/public/timetable/weekly/pageconfig", "query":{"type":1,"date":"2027-01-11","isMyTimetableSelected":true}},
  {"aufruf":"Noten", "method":"GET", "path":"/classreg/grade/gradeList", "query":{"personId":1,"startDate":20270111,"endDate":20270117}},
  {"aufruf":"Nachrichten", "method":"GET", "path":"/rest/view/v1/messages", "query":{}},
  {"aufruf":"Nachrichtendetail", "method":"GET", "path":"/rest/view/v1/messages/1", "query":{}}
]
```

Bei Prüfungen entfällt `studentId`, wenn die Personen-ID null ist. Wenn die QR-Antwort keine Personen-ID enthält, wird App-Daten mit Bearer-Token und Cookie als Fallback abgefragt. Für Klassenbuchereignisse folgt REST auf eine unbrauchbare RPC-Antwort. 401 wird einmal nach erneuter Anmeldung wiederholt. REST 403 bedeutet fehlende Berechtigung, 404 und 501 stehen für nicht verfügbare Endpunkte. Bei Fehlzeitmeldungen wird auch 405 als fehlende Berechtigung behandelt.

### Eduvidual Anmeldung und REST-Funktionen

```json
[
  {"aufruf":"Passwortlogin", "method":"POST", "path":"/login/token.php", "form":{"username":"<benutzer>","password":"<passwort>","service":"moodle_mobile_app"}},
  {"aufruf":"Browserlogin", "method":"GET", "path":"/admin/tool/mobile/launch.php", "query":{"service":"moodle_mobile_app","passport":"<zufaelliger-passport>","urlscheme":"moodlemobile"}}
]
```

Die nächsten Objekte enthalten jeweils die vollständigen variablen Formularparameter. Sie werden bei jedem `POST /webservice/rest/server.php` mit `{"wstoken":"<token>","moodlewsrestformat":"json"}` ergänzt. Die Darstellung zeigt die tatsächlichen abgeflachten Formularkeys.

```json
[
  {"aufruf":"Site-Info", "form":{"wsfunction":"core_webservice_get_site_info"}},
  {"aufruf":"Kurse", "form":{"wsfunction":"core_course_get_enrolled_courses_by_timeline_classification","classification":"inprogress","limit":"50","offset":"0"}},
  {"aufruf":"Aufgaben", "form":{"wsfunction":"mod_assign_get_assignments","courseids[0]":"1"}},
  {"aufruf":"Abgabestatus und Abgabedetails", "form":{"wsfunction":"mod_assign_get_submission_status","assignid":"2"}},
  {"aufruf":"Fristen", "form":{"wsfunction":"core_calendar_get_action_events_by_timesort","timesortfrom":"1800000000","limitnum":"50"}},
  {"aufruf":"Kursinhalte", "form":{"wsfunction":"core_course_get_contents","courseid":"1"}},
  {"aufruf":"Kursnoten", "form":{"wsfunction":"gradereport_overview_get_course_grades"}},
  {"aufruf":"Seiten", "form":{"wsfunction":"mod_page_get_pages_by_courses","courseids[0]":"1"}},
  {"aufruf":"Foren", "form":{"wsfunction":"mod_forum_get_forums_by_courses","courseids[0]":"1"}},
  {"aufruf":"Diskussionen", "form":{"wsfunction":"mod_forum_get_forum_discussions","forumid":"3","sortorder":"-1","page":"0","perpage":"50"}},
  {"aufruf":"Beiträge", "form":{"wsfunction":"mod_forum_get_discussion_posts","discussionid":"4"}},
  {"aufruf":"Tests", "form":{"wsfunction":"mod_quiz_get_quizzes_by_courses","courseids[0]":"1"}},
  {"aufruf":"Testversuche", "form":{"wsfunction":"mod_quiz_get_user_attempts","quizid":"5","status":"all"}},
  {"aufruf":"Notenbericht", "form":{"wsfunction":"gradereport_user_get_grade_items","courseid":"1","userid":"6"}},
  {"aufruf":"Kalender", "form":{"wsfunction":"core_calendar_get_calendar_upcoming_view"}},
  {"aufruf":"Benachrichtigungen", "form":{"wsfunction":"message_popup_get_popup_notifications","useridto":"6","limit":"50","offset":"0","newestfirst":"1"}},
  {"aufruf":"Abgabe speichern", "form":{"wsfunction":"mod_assign_save_submission","assignmentid":"2","plugindata[onlinetext_editor][text]":"<p>Beispiel</p>","plugindata[onlinetext_editor][format]":"1","plugindata[onlinetext_editor][itemid]":"0","plugindata[files_filemanager]":"7"}},
  {"aufruf":"Abgabe einreichen", "form":{"wsfunction":"mod_assign_submit_for_grading","assignmentid":"2","acceptsubmissionstatement":"1"}},
  {"aufruf":"Forenantwort", "form":{"wsfunction":"mod_forum_add_discussion_post","postid":"8","subject":"Beispiel","message":"<p>Text</p>","messageformat":"1"}},
  {"aufruf":"Diskussion erstellen", "form":{"wsfunction":"mod_forum_add_discussion","forumid":"3","subject":"Beispiel","message":"<p>Text</p>","messageformat":"1"}},
  {"aufruf":"Benachrichtigung gelesen", "form":{"wsfunction":"core_message_mark_notification_read","notificationid":"9"}}
]
```

Beim Speichern sind Text und Dateiliste unabhängig optional. Ein nicht gesendeter Wert bleibt unverändert. Datei-Upload und Download haben eigene Transportformen:

```json
[
  {"aufruf":"Datei in Entwurf hochladen", "method":"POST", "path":"/webservice/upload.php", "multipart":{"token":"<token>","filearea":"draft","itemid":"0","file_1":{"filename":"beispiel.txt","bytes":"<dateiinhalt>"}}},
  {"aufruf":"Kursdatei herunterladen", "method":"GET", "path":"/webservice/pluginfile.php/<dateipfad>", "query":{"token":"<token>"}}
]
```

Der Downloadpfad ist nur ein Platzhalter. Der Client übernimmt den von Moodle gelieferten Pfad nach Host- und HTTPS-Prüfung. Das Token in der URL darf nicht in Logs oder Diagnoseberichte gelangen.

### Firebase Auth und Firestore

Die API-Schlüssel und Tokens unten sind Platzhalter. Firebase Auth erhält JSON bei Registrierung, Anmeldung und Passwortreset. Der Token-Refresh erhält ein Formular.

```json
[
  {"aufruf":"Firebase-Konto erstellen", "method":"POST", "path":"/v1/accounts:signUp?key=<api-key>", "body":{"email":"person@example.invalid","password":"<passwort>","returnSecureToken":true}},
  {"aufruf":"Firebase anmelden", "method":"POST", "path":"/v1/accounts:signInWithPassword?key=<api-key>", "body":{"email":"person@example.invalid","password":"<passwort>","returnSecureToken":true}},
  {"aufruf":"Passwort zurücksetzen", "method":"POST", "path":"/v1/accounts:sendOobCode?key=<api-key>", "body":{"requestType":"PASSWORD_RESET","email":"person@example.invalid"}},
  {"aufruf":"Firebase-Token erneuern", "method":"POST", "path":"/v1/token?key=<api-key>", "form":{"grant_type":"refresh_token","refresh_token":"<refresh-token>"}},
  {"aufruf":"Firestore-Dokument lesen", "method":"GET", "path":"/v1/projects/<projekt>/databases/(default)/documents/users/<uid>/schulpult/settings", "headers":{"Authorization":"Bearer <id-token>"}},
  {"aufruf":"Firestore-Felder schreiben", "method":"POST", "path":"/v1/projects/<projekt>/databases/(default)/documents:commit", "headers":{"Authorization":"Bearer <id-token>"}, "body":{"writes":[{"update":{"name":"projects/<projekt>/databases/(default)/documents/users/<uid>/schulpult/settings","fields":{"themeMode":{"mapValue":{"fields":{"t":{"integerValue":"1800000000000"},"v":{"stringValue":"\"dark\""}}}}}},"updateMask":{"fieldPaths":["`themeMode`"]},"currentDocument":{"updateTime":"<zuvor-gelesene-updateTime>"}}]}}
]
```

Bei einem noch nicht vorhandenen Dokument lautet die Schreibbedingung `{"exists":false}`. Ein Löschmarker wird als `{"nullValue":null}` im Feld `v` übertragen. Das Feld `v.stringValue` enthält den JSON-Text des Werts, bei `themeMode` also `"dark"` einschließlich der Anführungszeichen. Die Clienttests belegen den Abgleich zwischen zwei Installationen. [Gemeinsame Firestore-Fixture](../../spec/fixtures/firestore_wire.json), [Firestore-Regeltests](../../firebase/rules-test/rules.test.js), [Gerätesynchronisierungstests](../../test/device_sync_test.dart).

`settings` verwendet die Feldnamen von `UserSettings.toJson()`. `appLock`, `appLockMinutes`, `corsProxyUrl`, `syncToWatch`, `calendarSync`, `checkForUpdates`, `backgroundSyncEnabled` und `syncIntervalMinutes` gelten pro Gerät. Beim Lesen bleiben lokale Werte für diese Felder erhalten. Einstellungen unbekannter Versionen werden serverseitig erhalten. [UserSettings-Modell](../../packages/schulpult_school/lib/models/user_settings.dart), [SyncShape](../../lib/core/sync/sync_merge.dart).

Das Profildokument speichert Noteneinträge als `g:<id>`, Standardgewichte und Notenschlüssel als `gk:<feld>`, Fachgewichte, Fachnotenschlüssel und Zielnoten als `gw:<fach>`, `gg:<fach>` und `gt:<fach>`, verworfene Prüfungsfragen als `gd:<id>`, Aufgaben als `t:<id>`, Notizen als `n:<schlüssel>` und Hausübungshäkchen als `h:<id>`. Das Profil wird erst nach abgeschlossener lokaler Umschaltung synchronisiert. Die App wiederholt einen Commit nach `FAILED_PRECONDITION`, `ALREADY_EXISTS` oder `ABORTED` höchstens dreimal mit erneutem Lesen und Zusammenführen. [SyncShape](../../lib/core/sync/sync_merge.dart), [DeviceSync](../../lib/core/sync/device_sync.dart).
