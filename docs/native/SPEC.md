# Funktionsvertrag für native Schulpult-Apps

Stand: Flutter-Referenz auf `main` bei `8edafcecea5c78248e88660da409085a8ece83ed`, Schulpult-App 4.2.0 mit vollständiger Eduvidual-Integration. Dieses Dokument beschreibt beobachtetes Verhalten und den angestrebten gemeinsamen Funktionsumfang. Es behauptet keine bereits abgeschlossene native Umsetzung. Schulfreigaben, Betriebssystemberechtigungen und tatsächliche Serverfunktionen begrenzen die Verfügbarkeit. Technische Schnittstellen, Datenformate und Firebase-Kompatibilität: [API.md](API.md).

## Gemeinsame Anforderungen

- Texte und Bedienung vollständig auf Deutsch und Englisch, einschließlich Fehlern, Leerzuständen, Pluralformen, Widgets und Uhr. Sprache System, Deutsch oder Englisch. Systemgerechte Datums- und Zeitformate. Barrierefreie Beschriftungen, Skalierung, Tastaturbedienung und reduzierbare Bewegung unterstützen.
- Native Zielvorgabe: Primär `#2563EB`, sekundär `#0D9488`, betonter Primärzustand `#1D4ED8`. Flutter erlaubt Blau, Türkis, Grün, Orange, Pink und Systemakzent, aber keinen frei wählbaren Farbton. Hell, dunkel und System sowie reines Schwarz und die vorhandenen Akzent- und Fachfarboptionen anbieten. Status durch Text/Symbol zusätzlich zur Farbe unterscheiden.
- Pro Schulprofil isolierte Daten und Zugangsdaten, gespeicherten Stand zuerst anzeigen, Aktualisierung und Zeitstempel sichtbar machen. Offline, veraltet, noch nicht gespeichert, keine Daten, nicht freigegeben, nicht angeboten und Fehler unterscheiden. Wiederholen ermöglichen. Nicht stillschweigend erfolgreiches Speichern oder Absenden behaupten.
- Native Zielvorgabe: Zugangsdaten im jeweiligen sicheren Gerätespeicher. Keine Schul- oder Eduvidual-Zugangsdaten in Gerätesynchronisierung, Backups, Logs oder Uhren-Payload. App-Sperre mit Geräteauthentifizierung und wählbarer Verzögerung, sofern verfügbar. Keine Sicherheitsmechanismen umgehen.

## Navigation und Screens

| Bereich | Verhalten und Aktionen |
|---|---|
| Start und Einrichtung | Willkommensseite mit Sprache, Schulsuche ab drei Zeichen nach Name/Ort/Kürzel, Treffer- und Fehlerzustände, manuelle Schuleingabe. Login mit Schule, Benutzername, Passwort, Server und Schulkennung. Passwortanzeige, Profilwechsel und erneute Anmeldung. QR-Zugang scannen oder `untis://setschool`-Link einfügen, auch ohne Kamera. Demo-/Startzustand und Ladezustand beachten. |
| Profile | Mehrere Schulen hinzufügen, auswählen und verwalten. Zuletzt genutztes und aktives Profil anzeigen. Abmelden entfernt das Passwort, das Profil bleibt. Profilentfernung nach Bestätigung entfernt zugehörige lokale Daten und Noten. |
| Startseite | Begrüßung. Aktuelle/nächste Stunde, Fortschritt, Pause, Schulschluss bzw. Nächster Schultag. Tagesplan, Änderungen, nächste Prüfung, Hausübungen, fällige Aufgaben, Schulnachrichten, Fehlstunden, Ferien-Countdown, ungelesene Nachrichten, Eduvidual-Abgaben und offene Notenfragen. Karten umsortieren und ausblenden. Sprung zu Details. Uhr-Installationshinweis, wo unterstützt. |
| Stundenplan | Wochen- und Tagesansicht, vor/zurück, heute und Datum wählen, aktualisieren, Wochenende/Nächstwoche, Freistunden und Pausen, aktuelle Zeit, verbundene Doppelstunden, Status und Legende. Details: Fach, Zeit, Lehrkraft, Raum, Klasse, Gruppe, Lehrstoff, Stunden-/Vertretungsinfo, ursprüngliche Werte, Prüfung und Hausübung. Verweise zu Lehrkraft-, Raum- und Klassenplänen und freien Räumen. Stunden-/Fachnotizen, Stunde oder Wochenbild teilen. ICS für angezeigte Woche oder vier Wochen, optional Prüfungen, nur Prüfungen und entfallene Stunden auslassen. Noch nie offline geladene Woche explizit kennzeichnen. Die nächsten vier Wochen vorladen. |
| Suche & Räume | Stammdaten nach Lehrkraft, Klasse, Raum und Fach suchen. Wochenpläne öffnen. Freie Räume und Lehrkräfte mit aktuellem/nächstem Einsatz aus dem geladenen Schultagesplan berechnen, Tagesplan nachladen und aktualisieren. Fehlende Schulfreigaben anzeigen. |
| Globale Suche | Aktionen, eigene Aufgaben, Prüfungen, Hausübungen, Unterlagen, Fächer, Lehrkräfte, Räume, Klassen, Nachrichten, Notizen, Noten und Einstellungsseiten durchsuchen. Schnellaktionen für Entschuldigung und Abwesenheit. |
| Planer – Prüfungen | Kommende/vergangene Prüfungen, Countdown, Details, Teilen und Einschätzung. Eduvidual-Tests. Optional Lernplan bis zum Vortag erzeugen/entfernen, Einheiten als eigene Aufgaben. |
| Planer – Hausübungen | Offene/alle und erledigte Hausübungen, Fälligkeit, Lehrkraft, lokales Abhaken. Eduvidual-Abgaben ergänzen, tatsächliche Abgabe nicht durch lokales Häkchen ersetzen. |
| Planer – Meine | Eigene Aufgaben erstellen, bearbeiten, löschen und rückgängig machen, erledigen und erledigte entfernen. Titel, Fach, Fälligkeit, Erinnerungszeit, Notiz und Checkliste. |
| Planer – Unterlagen und Klassenbuch | Materialien nach Fach/Kurs, neue Kennzeichnung, gespeicherte Dateien und Links öffnen. Klassenbucheinträge anzeigen. |
| Nachrichten | Liste, ungelesener Stand und Detail mit Absender, Text und Anhängen. Offline-Vorschau kenntlich machen und bei Bedarf in WebUntis öffnen. |
| Noten | Übersicht, Einträge und Statistik. Manuelle und importierte WebUntis-Noten, Prüfungseinschätzung und Ergebnis, Note und/oder Prozent, Fach, Kategorie, Titel und Datum. Bearbeiten/Löschen. Kategorien Schularbeit, Test, mündlich, Mitarbeit, Hausübung, Projekt, sonstiges. Gewichtung und absteigender Prozent-Notenschlüssel. Fach-/Kategorie-/Gesamtschnitt, Zielnotenrechner, Verlauf, Einschätzung gegen Ergebnis, Trefferquote und Abweichung. Nach Prüfung Einschätzung bzw. Ergebnis erfragen, später/nicht bewerten anbieten. CSV-Export. |
| Fehlzeiten | Schuljahr, entschuldigte/unentschuldigte Stunden, Ampel und Grenze, Filter offen/entschuldigt/alle, Fristen und überfällige Einträge. Abwesenheit mit Zeitraum, ganztägig/Uhrzeit, Grund und Notiz an WebUntis melden, sofern erlaubt. Deutsche Entschuldigung als PDF drucken/teilen: Auswahl Tag/alle/leeres Formular, Gründe und Schüler-/Schuldaten, passende Unterschrift. CSV-Export. |
| Eduvidual | Verbindungs-, Übersichts-, Kurs-, Inhalts-, Foren-, Diskussions-, Noten-, Test-, Abgabe-, Material- und Detailansichten gemäß unten. |
| Einstellungen, Diagnose und Hilfe | Alle unten genannten Einstellungen, Verbindungsdiagnose pro WebUntis-Bereich, Tastenkürzel, Version, Updateprüfung und Hinweis auf inoffiziellen Client. |

## Eduvidual in Schulpult 4.2.0

- Verbindung je Schulprofil mit eigenem Eduvidual-Benutzernamen/E-Mail und Passwort, Status, Benutzername, Zeitpunkt des letzten Abgleichs, manuellem Abgleich, Neuverbinden und bestätigtem Trennen. Bildungsportal-only-SSO ist in der Referenz noch nicht implementiert. Nicht als verfügbar ausgeben. Dauerhafte Anmeldung durch sichere lokale Speicherung und erneute Anmeldung bei abgelaufener Sitzung. Ein widerrufener Zugang verlangt erneute Eingabe. Netzwerkfehler, Wartung, verweigerten App-Zugriff und ungültige Anmeldung getrennt anzeigen. Dauerhafte Anmeldung ist nicht gegen Passwortänderung, Widerruf oder fehlenden Schlüsselbund garantiert.
- Übersicht mit Kursen, Fortschritt, Mitteilungen und ungelesener Zahl, anstehenden Terminen und Abgaben. Kurs mit Abschnitten und sichtbaren Inhalten, Foren und Bewertungen einschließlich Kursgesamtwert. Aktivitätsdetails, Texte, Seiten, Links und Dateien öffnen. Tests samt Zeitlimit, erlaubten und bisherigen Versuchen, Punkten und Schließzeit anzeigen und zum Durchführen im Browser öffnen.
- Abgaben mit Status offen, Entwurf, abgegeben oder überarbeiten. Frist und letzte Abgabemöglichkeit, Bewertung und Feedback. Online-Text und Dateien bearbeiten, Entwurf speichern und nach ausdrücklicher Bestätigung abgeben. Geforderte Eigenständigkeitserklärung beachten. Gesperrte Abgaben nicht bearbeiten. Foren, angeheftete Themen, Beiträge und Antworten anzeigen. Neues Thema und Antwort nur durch explizites Absenden erstellen.
- Abgleich liest Daten. Schreibaktionen erfolgen nur auf ausdrückliche Nutzeraktion. Offline eingegebene Texte bleiben lokal als Entwurf, sind aber nicht auf Eduvidual gespeichert oder abgegeben. Keine automatische Übermittlung als Erfolg darstellen. Offene überfällige Abgaben bleiben sichtbar, solange Abgabe möglich ist, höchstens 14 Tage.
- Pro Profil werden Kontoinformation, Kurse, Abgaben, Termine, schlanke Kursinhalte und bereits geladene Aktivitätsdetails für Offline-Nutzung zwischengespeichert. Dateien nur nach Download offline verfügbar. Detailcache ist begrenzt und entfernt älteste Einträge. Noch nie geladene Details zeigen einen entsprechenden Zustand. Zwischenspeicher leeren entfernt Daten und geladene Unterlagen, behält lokale Häkchen und Textentwürfe. Trennen löscht gespeicherte Eduvidual-Daten und Zugang, behält Häkchen. Große Dateien vor Download bestätigen, Speicherverwaltung und Leeren anbieten.
- Optionaler Unterlagenordner: Schuljahr/Kurs/Abschnitt, Dateien sowie Seiten/Texte/Links als Markdown. Bei offener App nach Abgleich höchstens alle drei Stunden, manuell auslösbar, niemals Dateien löschen. Größenlimit standardmäßig 200 MB pro Datei, veränderbar oder unbegrenzt. Ergebnis, übersprungene und fehlgeschlagene Dateien sowie Zugriffsfehler anzeigen. Windows/Linux nutzen standardmäßig Dokumente/Schulpult, macOS benötigt Ordnerwahl. Android nur auf Chromebook/Googlebook oder externem Monitor mit Systemordnerwahl. IOS und Web bieten diese Ordnersynchronisierung in der Referenz nicht an.

## Einstellungen und Daten

- Profil: Schülername, Klassenlehrkraft, Schulname und Adresse mit automatisch erkannten Werten und Überschreibung. Eigenberechtigung für Unterschrift. Andere Profile und Abmelden.
- Darstellung: Sprache, System/hell/dunkel, AMOLED-Schwarz, Akzent inkl. Systemfarbe, Schulpult- oder WebUntis-Fachfarben, kompakt, Bewegung reduzieren und Haptik.
- Stundenplan: Standardansicht, Doppelstunden verbinden, Vergangenes abdunkeln, Zeit- oder Stundenachse, lange Lehrkraftnamen, Legende und Start-Tab.
- Fehlzeiten: Grenze unentschuldigter Stunden und Entschuldigungsfrist. Noten: Prüfungsfragen und Notenschlüssel. Sicherheit: App-Sperre, sofort oder nach gewählter Zeit.
- Hintergrundabgleich und Intervall. Einzelne Änderungsbenachrichtigungen für Entfall, Vertretung, Raumänderung und neue Prüfungen. Erinnerungen und deren Parameter siehe unten. Uhr-Synchronisierung, Kalenderintegration, automatische/manuelle Updateprüfung und Windows-Autostart.
- Kalenderintegration erstellt einen eigenen Geräte-Kalender für Prüfungen, Entfälle, Vertretungen, späteren Beginn und Abgabefristen. Berechtigung erfragen, beim Ausschalten Kalender entfernen. ICS-Export ist separat.
- Cache löschen, Diagnose, Noten- und vollständige Sicherung exportieren/importieren, Datei oder eingefügter JSON-Text. Vollständige Sicherung umfasst lokale Noten, Planer und Notizen. Ungültige Sicherung melden. Gerätesynchronisierung optional mit eigenem Firebase-Konto: Registrierung, Anmeldung, Passwort zurücksetzen, Abmelden, Status und Fehler. Einstellungen, Startseite, Noten, Planer, Notizen und Hausübungshäkchen zusammenführen. Zugangsdaten bleiben lokal. Kompatible eigene Firebase-App-Konfiguration und bestehende Autorisierungsregeln verwenden. Keine fremden App-Identitäten oder Geheimnisse übernehmen. Details und Konfliktregeln siehe [API.md](API.md).

## Benachrichtigungen und Erinnerungen

Änderungen: Entfall, Vertretung, Raumänderung, neue Prüfung. Mehrere Änderungen zusammenfassen. Lokal geplante Erinnerungen nach jedem Abgleich aktualisieren: Morgenübersicht zu wählbarer Uhrzeit mit Stunden, erstem Raum, Entfällen, Änderungen, Hausübungen, Prüfungen, Aufgaben und Eduvidual-Fristen. Nächste Stunde mit Vorlauf und Raum. Prüfung wählbare Tage vorher. Hausübung am Vorabend. Eigene Aufgabe zur individuellen Zeit. Entschuldigungsfrist am Vorabend. Eduvidual-Abgabe am Vorabend und zwei Stunden vorher. Abendzeit einstellbar. Laufende Stunde als fortlaufende Anzeige mit Restzeit und nächster Stunde, wo unterstützt. Test-Erinnerung und Anzahl geplanter Erinnerungen anzeigen. Benachrichtigungsberechtigung und Systemrestriktionen respektieren. Keine garantierte Zustellung versprechen. Referenz: Änderungsbenachrichtigungen und Hintergrundabgleich Android. Linux-Erinnerungen nur während laufender App.

## Systemoberflächen und Plattformen

| Oberfläche | Referenz und Erwartung |
|---|---|
| Android Homescreen | Fünf Widgets: Tagesstundenplan, Wochenstundenplan, Jetzt & Danach, Prüfungen & Hausübungen, Fehlstunden inkl. Entschuldigung drucken. Aktuellen/nächsten Unterricht, Status, freie Zeit, Schulschluss und nächste Schultage soweit relevant darstellen. Daten nach Abgleich aktualisieren, letzte verfügbare Daten offline verwenden. |
| Android Schnelleinstellungen | Kachel für nächste Stunde. App-Shortcuts zu Stundenplan, neuer Aufgabe und Entschuldigung. |
| Wear OS | Eigenständige Uhr-App mit aktueller Stunde und Fortschritt, nächster Stunde, restlichem Tag, folgenden Schultagen, nächster Prüfung und Fehlstunden. Scrollen über Krone/Lünette und runde Displays. Jetzt/Als-Nächstes-Kachel und Nächste-Stunde-Komplikation. Telefon überträgt nach Abgleich. Uhr speichert letzte Kopie und funktioniert ohne nahes Telefon. Zusammengehörige Apps benötigen passende Identität und Signierung. |
| watchOS | Eigenständige SwiftUI-Uhransicht mit demselben übertragenen Payload, Jetzt/Nächste, Unterricht, Prüfung und Fehlstunden sowie lokal gespeicherter letzter Kopie. Fehlende Daten erklären. Eine watchOS-Komplikation oder Widget ist aus der Referenz nicht belegt und darf nicht als vorhanden ausgegeben werden. |
| Desktop Windows/macOS/Linux | Breite Layouts, Menü, Tastenkürzel, Suche, Dateiöffnen/-export und Ordnersynchronisierung. Windows-Infobereich mit Öffnen/Beenden und optionalem unsichtbarem Autostart. Updateprüfung nach Plattform. Linux benötigt einen verfügbaren Schlüsselbund für dauerhaft gespeicherte Anmeldung. Keine Android-Homescreen-Widgets auf Desktop voraussetzen. |
| iOS/Web | Plattformberechtigungen und verfügbare Systemintegrationen beachten. WebUntis im Browser kann CORS-Proxy benötigen. Die native Umsetzung benötigt keinen Web-Proxy. Android-spezifische Hintergrund- und Widget-Funktionen nicht pauschal für iOS/Web behaupten. |

## Nachvollziehbarkeit und Abnahme

Die [offenen Abnahmepunkte pro App](PARITY.md) ergänzen den Funktionsvertrag.

Referenz: `lib/features/` für Screens und Aktionen. `lib/l10n/app_de.arb` und `app_en.arb` für Texte. `lib/state/` und `lib/core/services/` für Zustand, Cache, Erinnerungen und Plattformdienste. `packages/schulpult_school/` für Schulmodelle und Clients. `android/app/src/main/`, `apps/wear/`, `ios/UnitsWatch/` für Systemoberflächen. Für jede native Plattform sind die zutreffenden Zeilen mit Online-, Offline-, leerem, Fehler-, fehlender Berechtigung- und Mehrprofilzustand sowie Deutsch/Englisch zu prüfen. Ausnahmen und Betriebssystembeschränkungen müssen in den jeweiligen Implementierungs-PRs explizit nachgewiesen werden.

## Prüfbarkeit: UserSettings der Flutter-Referenz

Diese Tabelle erfasst jedes serialisierte Feld aus `packages/schulpult_school/lib/models/user_settings.dart`. Werte sind Konstruktor-Defaults. Bereiche nennen die Grenzen beim Einlesen und nicht notwendigerweise die auswählbaren UI-Werte. Die nativen Apps sollen die Werte und ihre Bedeutung für die Kompatibilität berücksichtigen. Sie belegen keine Freigabe durch Dienste oder Plattformbetreiber.

| Feld | Default | Werte und Bedeutung |
|---|---|---|
| `themeMode` | `system` | `system`, `light`, `dark` |
| `languageCode` | `system` | `system`, `de`, `en` |
| `accentColor` | `blue` | `blue`, `teal`, `green`, `orange`, `pink`, `system` |
| `subjectColorSource` | `units` | `units`, `webuntis` |
| `compactDensity` | `false` | Kompakte Darstellung |
| `defaultTimetableView` | `week` | `week`, `day` |
| `mergeDoubleLessons` | `true` | Doppelstunden verbinden |
| `dimPastLessons` | `true` | Vergangenes abdunkeln |
| `timeAxisMode` | `time` | `time`, `periods` |
| `showLegend` | `true` | Legende zeigen |
| `preferLongTeacherNames` | `false` | Lange Lehrkraftnamen |
| `startTab` | `/home` | `/home`, `/timetable`, `/grades`, `/absences`, `/tasks`, `/messages`, `/filter` |
| `absenceThresholdHours` | `32` | Eingelesen 1–500 Stunden. UI 4–200 in Zweierschritten |
| `excuseDeadlineDays` | `7` | 1–60 Tage |
| `backgroundSyncEnabled` | `true` | Hintergrundabgleich |
| `syncIntervalMinutes` | `30` | Eingelesen 15–1440 Minuten. UI 15, 30, 60, 120, 240 |
| `notifyCancellations` | `true` | Entfall |
| `notifySubstitutions` | `true` | Vertretungen |
| `notifyRoomChanges` | `true` | Raumänderungen |
| `notifyNewExams` | `true` | Neue Prüfungen |
| `gradePromptsEnabled` | `true` | Nach Prüfungen fragen |
| `corsProxyUrl` | leer | Web-Proxy |
| `checkForUpdates` | `true` | Updateprüfung |
| `syncToWatch` | `true` | Daten an Uhr senden |
| `calendarSync` | `false` | Gerätekalender |
| `homeCardOrder` | `now`, `day`, `news`, `absences`, `exams`, `changes`, `homework`, `eduvidual`, `holidays`, `messages` | Reihenfolge bekannter Karten. Fehlende bekannte IDs werden beim Einlesen ergänzt |
| `homeHiddenCards` | `[]` | Verborgene bekannte Karten |
| `remindBriefing` | `false` | Morgenübersicht |
| `remindBriefingMinutes` | `405` | 06:45 Uhr. 0–1439 Minuten nach Mitternacht |
| `remindNextLesson` | `false` | Vor jeder Stunde |
| `remindNextLessonLead` | `5` | Eingelesen 1–30 Minuten. UI 2, 5, 10, 15 |
| `remindExams` | `true` | Prüfungserinnerung |
| `remindExamDays` | `1` | Eingelesen 1–7 Tage. UI 1, 2, 3, 5, 7 |
| `remindHomework` | `true` | Hausübungen am Vorabend |
| `remindTodos` | `true` | Eigene Aufgaben. Im untersuchten Einstellungsbildschirm kein eigener Schalter |
| `remindExcuse` | `true` | Entschuldigungsfrist |
| `remindEveningMinutes` | `1080` | 18:00 Uhr. 0–1439 Minuten nach Mitternacht |
| `liveLesson` | `false` | Laufende Stunde auf Android |
| `amoledDark` | `false` | Reines Schwarz |
| `accentHue` | `265` | Eingelesen 0–359. Ein historisches Feld für `custom`, das nicht in der aktuellen `accentColors`-Auswahl enthalten ist |
| `appLock` | `false` | App-Sperre |
| `appLockMinutes` | `0` | Eingelesen 0–60. UI sofort, 1, 5, 15 Minuten |
| `reduceMotion` | `false` | Bewegung reduzieren |
| `haptics` | `true` | Haptisches Feedback |

## Prüfbarkeit: sichtbare Einstellungsaktionen

Die folgenden Punkte bilden `lib/features/settings/settings_screen.dart` ab. „Erweitert“ bezeichnet die dort einklappbaren Bereiche. Plattform- und Zustandsbedingungen gelten zusätzlich.

| Bereich | Sichtbare Felder und Aktionen |
|---|---|
| Profil | Schülername, Klassenlehrkraft, Eigenberechtigung, Schulname, Schuladresse, anderes Profil wählen, Profil hinzufügen, abmelden und Profil entfernen |
| Eduvidual | Bei aktivem Nicht-Demo-Profil verbinden, neu verbinden, jetzt abgleichen, Kurse öffnen und nach Bestätigung trennen. Unterlagenordner wählen oder erneut wählen, öffnen, synchronisieren, Synchronisierung entfernen und Dateigrößenlimit einstellen. Geladene Unterlagen ansehen und löschen |
| Darstellung | Sprache, Design und Akzent. Erweitert: reines Schwarz außer im hellen Modus, Fachfarben, kompakte Darstellung, Bewegung reduzieren und Haptik außerhalb Web |
| Gerätesynchronisierung | Anmelden, Konto erstellen, Passwort zurücksetzen, Abgleich auslösen, Status und Fehler anzeigen, abmelden |
| Benachrichtigungen und Sync | Hintergrundabgleich. Erweitert und bei aktiviertem Hintergrundabgleich Intervall und vier Änderungsarten. Uhrübertragung auf Android/iOS. Kalenderintegration bei unterstütztem Gerät. Windows-Autostart, wenn unterstützt |
| Über | Version und Hinweis auf inoffiziellen Client, außerhalb Web Updateprüfung jetzt. Erweitert automatische Updateprüfung außerhalb Web, Tastenkürzel und Lizenzen |
| Stundenplan, erweitert | Standardansicht, Doppelstunden, Vergangenes abdunkeln, Zeitachse, lange Lehrkraftnamen, Legende, Start-Tab und Startseite anpassen |
| Sicherheit, erweitert | Bei Unterstützung App-Sperre und bei aktivierter Sperre Sperrverzögerung. Aktivierung verlangt Geräteauthentifizierung |
| Erinnerungen, erweitert | Bei unterstützten Benachrichtigungen Morgenübersicht und Uhrzeit, nächste Stunde und Vorlauf, Prüfung und Vorlauf, Hausübung, Entschuldigungsfrist, Abendzeit, Test senden und Anzahl geplanter Erinnerungen. Laufende Stunde nur Android. Ein Schalter für eigene Aufgaben ist hier nicht vorhanden |
| Fehlzeiten, erweitert | Grenze und Frist |
| Noten, erweitert | Prüfungsfragen, Notenschlüssel bearbeiten und Noten als CSV exportieren |
| Sicherung, erweitert | Sicherung exportieren und aus Datei oder eingefügtem Text importieren, Fehlzeiten als CSV exportieren |
| Daten, erweitert | Verbindungsdiagnose bei Anmeldung, Cache leeren, CORS-Proxy im Web |

Die Flutter-Referenz nutzt Gerätespeicher für Geheimnisse mit plattformspezifischen Grenzen. Insbesondere muss bei fehlendem Linux-Schlüsselbund ein Fehler angezeigt werden. Die oben formulierte sichere Speicherung ist eine native Zielvorgabe und keine Zusicherung, dass jede Referenzplattform gleich arbeitet. Die drei Markenfarben sind ebenfalls native Zielvorgaben und keine Aussage über sämtliche Flutter- oder Uhrenfarben.
