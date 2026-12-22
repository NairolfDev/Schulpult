# Superschulapp: Design

Stand 21.12.2026, Basis `main` bei `9ce26d2` (5.0.1). Status: **freigegeben am 21.12.2026**, alle drei Etappen samt Veröffentlichung und Play-Store-Update (Android).

## Ziel

Schulpult ersetzt die Apps von WebUntis und Eduvidual vollständig, fühlt sich nie nach Laden an und sieht unverwechselbar aus. Auf allen Plattformen gleichzeitig: Android, Wear OS, iOS, watchOS, Web und Desktop.

Vom Nutzer entschieden:

- Alle Plattformen gleichzeitig.
- Keine Ladebildschirme.
- Drei Looks (Schulheft, Linienplan, Farbblöcke), Auswahl beim ersten Start.
- Schalter, ob auch über mobile Daten vorausgeladen wird.
- Vorrang bei den Funktionen: Tests und Quiz, Kursinhalte, Sprechstunden.
- „Anmeldung merken“ ist auf Android und iOS standardmäßig eingeschaltet und beim Anmelden abschaltbar.
- Kein Schülerausweis.
- Kein Lila.

## Warum es sich heute langsam anfühlt (im Code geprüft)

| Plattform | Ursache |
|---|---|
| Android | Tabs und Wochenpfeile sind gesperrt, bis rund 19 Anfragen nacheinander fertig sind (`MainActivity.kt` 330–383, 725). Die nächste Woche wird geladen, aber nicht gespeichert. |
| Android, iOS | Ohne „Anmeldung merken“ wird nichts gespeichert. Der Schalter ist standardmäßig aus (`Onboarding.kt:65`, `SchoolView.swift:43`). |
| iOS | Prüfungen, Hausübungen und Fehlzeiten werden bei jedem Besuch geleert (`UntisModulesView.swift:207`). |
| Web, Desktop | Der Plan wird vor jedem Laden geleert, Klicks auf andere Seiten werden währenddessen ignoriert (`school-shell.ts:2851`, `2875`). WebUntis-Daten werden nie gespeichert. |
| Desktop | Eine Sperre um den WebUntis-Client lässt alle Anfragen nacheinander laufen (`main.rs:254`). Der fertige `SnapshotStore` wird nirgends benutzt. |
| Web | Kein Service Worker: Offline startet die App gar nicht. |

## Etappen

Drei eigenständige Vorhaben. Jede Etappe kommt auf allen Plattformen, mit eigenem Plan.

### 1. Sofort da

Regeln für jede Plattform und jede Datenart:

1. **Gespeichertes zuerst.** Der letzte Stand erscheint sofort, die Aktualisierung läuft unsichtbar dahinter. Inhalte werden nie geleert, um zu laden.
2. **Kein Ladebildschirm, kein Spinner über Inhalten, keine gesperrte Navigation.** Nur was noch nie geladen wurde, zeigt eine ruhige Vorschau in der Form des Inhalts.
3. **Ehrlicher Stand.** „Stand 10:18“ ist der Zeitpunkt der Daten, nicht die Uhrzeit. „Noch nie geladen“, „nicht freigegeben“ und „leer“ sind verschiedene Zustände. Ein Fehler lässt den alten Stand stehen.
4. **Eine laufende Anfrage pro Datensatz.** Gleichzeitige Aufrufe teilen sich das Ergebnis.
5. **Parallel statt nacheinander,** höchstens 4 gleichzeitig, damit die Schulserver geschont werden.

Frische (Vorbild ist die Flutter-App):

| Daten | Neu laden nach | Vorausladen |
|---|---|---|
| Eigener Stundenplan | 5 min | Wochen −1 bis +4 |
| Prüfungen, Hausübungen, Fehlzeiten, Nachrichten, Neuigkeiten, Noten | 5 min | beim Start |
| Eduvidual: Kurse, Fristen, Inhalte, Foren, Noten, Kalender | 15 min beim Öffnen | alle Kurse, höchstens alle 6 h |
| Lehrkräfte, Räume, Klassen, Fächer, Zeitraster, Ferien | 7 Tage | beim Start |
| Pläne anderer, freie Räume | 15 min | nein |

Vorausladen, Einstellung pro Gerät: Daten immer. Eduvidual-Dateien „Nur WLAN“ (Standard), „Auch mobil“ oder „Aus“, dazu eine Speichergrenze (Standard 500 MB, Web 200 MB). Im Web und am Desktop lässt sich mobiles Internet nicht zuverlässig erkennen. Dort heißt die Einstellung „Dateien vorausladen: Ein/Aus“, Standard Aus.

Beim Zurückkehren in die App wird aktualisiert, was älter als seine Frist ist.

Mit erledigt, weil es dieselben Stellen betrifft: überlagerte Stunden im Web-Wochenraster, Tastenkürzel im Web, falscher Nachrichtentext beim schnellen Wechsel (Android), Android-Widgets mit nicht unterstütztem `ScrollView`, WebUntis-Nachrichten mit Lesebestätigung, die heute **unsichtbar** sind.

Sicherheit: Gespeicherte Schuldaten liegen im privaten App-Speicher pro Profil, Passwörter weiter nur im Schlüsselspeicher des Geräts. Abmelden löscht nur das eigene Profil. Ungesendete Entwürfe überleben „Zwischenspeicher leeren“. Im Browser wird nie ein Passwort gespeichert.

### 2. Drei Looks

- `docs/native/DESIGN.md` wird neu geschrieben und ist danach die gemeinsame Quelle: ein Satz Rollen (Grund, Fläche, Text, Kopf, Akzent, Form, Schrift, Fachfarben) mit Werten für jeden Look, jeweils hell, dunkel und AMOLED.
- Ein Look ändert Farben, Schrift, Formen und drei Bausteine: Jetzt-Karte, Tagesliste, Stundenkachel. Aufbau und Navigation bleiben gleich, damit nichts dreifach gebaut wird.
- Auswahl beim ersten Start und in den Einstellungen, im Geräte-Sync als `look`. Bestehende Nutzer sehen die Auswahl einmal nach dem Update.
- Widgets und Uhr übernehmen den Look.
- Entwürfe: https://claude.ai/artifact/Kiq74n15EsrPt9ErciK6Wf
- Die README-Bilder zeigen noch Lila und „Units“ und werden ersetzt.

### 3. Volle Funktionen

1. **Kursinhalte:** Aufgaben, Foren, Tests, Seiten und Links im Kurs antippbar, auch auf iOS, Web und Desktop. Seiten und Bücher in der App lesen. Dann Glossar, Wiki, Abstimmung, Feedback, Abhaken. H5P in einer Web-Ansicht.
2. **Tests und Quiz** in der App: starten, Antworten sichern, abgeben, Rückblick. Abgabe nur nach Rückfrage. Nicht unterstützte Fragetypen öffnen den Browser, bevor ein Versuch beginnt.
3. **Sprechstunden** ansehen, sofern die Schule sie freigibt.
4. **WebUntis-Rest:** Stundendetails auf Android und iOS, Nachrichten schreiben, beantworten, bestätigen und Anhänge, Klassendienste, Befreiungen.
5. **Eduvidual-Rest:** Anmeldung über das Bildungsportal auf allen Plattformen, Fristen in einem Abruf, Kalender, Direktnachrichten.

Ob Schule und Eduvidual die einzelnen Funktionen für Schülerkonten freigeben, ist ungeprüft. Jede Funktion fragt die Berechtigung ab und blendet sich aus, wenn sie fehlt.

## Betrachtete Wege

- **A, gewählter Vorschlag: eine kleine Datenschicht je Codebasis** nach denselben Regeln: Kotlin, Swift und eine für Web und Desktop zusammen (Hülle um `SchoolGateway`, Ablage in IndexedDB bzw. `SnapshotStore`). Schnell sichtbar, jede App bleibt lauffähig. Nachteil: Regeln stehen dreimal im Code. Ein gemeinsamer Satz Testfälle in `spec/fixtures` hält sie gleich.
- **B: alles auf den Rust-Kern umstellen.** Eine Logik für alle, aber vor dem ersten sichtbaren Ergebnis müssten Android und iOS komplett umgebaut werden.
- **C: zurück zu Flutter.** Hat heute den besten Cache, verwirft aber die native 5.0.

## Nicht Teil davon

`server/light*` und der Raspberry Pi. 

## Veröffentlichung

Eine geänderte Version in `pubspec.yaml` auf `main` startet automatisch ein Release bis in den Play Store. Die Version wird deshalb erst erhöht, wenn Tests und CI grün sind.

## Fertig ist Etappe 1, wenn

- jeder Bildschirm nach dem ersten Laden ohne Netz und ohne Warten Inhalte zeigt,
- man während jeder Aktualisierung alles antippen kann,
- Tests pro Codebasis belegen: gespeichert zuerst, Fehler behält den alten Stand, geteilte Anfrage, Frist, Trennung der Profile,
- alle bestehenden Tests und die CI grün sind.

Im Browser kann das hier gemessen werden. iOS baut nur in der CI. Android, iPhone und Uhren mit echtem Konto muss der Nutzer selbst prüfen.
