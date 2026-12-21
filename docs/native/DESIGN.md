# Schulpult-Design für alle Apps

Gemeinsame Quelle für Android, Wear OS, iOS, watchOS, Web und Desktop. Es gibt drei Looks. Man wählt beim ersten Start und kann jederzeit in den Einstellungen wechseln.

- **Werte:** `spec/fixtures/looks.json`. Jede App hält ihre Farben im eigenen Code und prüft sie in einem Test gegen diese Datei. `python tool/check_looks.py` prüft Kontrast (mindestens 4,5:1) und das Lila-Verbot.
- **Entwürfe:** https://claude.ai/artifact/Kiq74n15EsrPt9ErciK6Wf (Start und Plan je Look). Wo Entwurf und `looks.json` abweichen, gilt `looks.json`: Dort sind die Farben für Lesbarkeit nachgezogen.
- **Funktionen und Bedienung:** Die Flutter-App (`lib/features/`) bleibt Referenz dafür, was ein Screen können muss, nicht dafür, wie er aussieht.

## Die drei Looks

| Schlüssel | Name | Idee |
|---|---|---|
| `linie` (Standard) | Linienplan | Der Tag ist eine Linie, jede Stunde eine Station. Gelber Kopf, große schwarze Zahl. |
| `heft` | Schulheft | Kariertes Papier, die aktuelle Stunde ist ein Heft mit Etikett, die Zeit ein Lineal. |
| `block` | Farbblöcke | Die Fachfarbe der aktuellen Stunde füllt den oberen Bildschirm, der Rest sind volle Farbbänder. |

Ein Look ändert nur: Farben, Schrift, Radien und die Bausteine unten. Aufbau, Reihenfolge, Texte, Navigation und Funktionen sind in allen Looks gleich. Kein Screen wird dreifach gebaut.

## Rollen

| Rolle | Verwendung |
|---|---|
| `canvas`, `surface`, `nested`, `border` | Grund, Karte, Fläche in der Karte und Eingabefeld, dünner Rand |
| `text1`, `text2` | Haupttext, Nebentext. Eine dritte, blassere Textfarbe gibt es nicht mehr, sie war zu schwach lesbar. |
| `accent` / `onAccent` | Knöpfe, Links, Auswahl |
| `header` / `onHeader` | Kopf des Screens samt Statusleiste |
| `nav` / `onNav`, `navActive` / `onNavActive` | untere Leiste bzw. Seitenleiste, aktives Ziel |
| `now` / `onNow` | die laufende Stunde. In `block` tritt die Fachfarbe an ihre Stelle, `now` gilt nur ohne Fach. |
| `past` | vergangene Stunden (Linie, Kachel), Text darauf wie unten |
| `cancelled`, `substitution`, `roomChange`, `exam`, `homework`, `success` | Status als Text oder Symbol. Nie nur Farbe: immer auch Wort oder Symbol. |
| `gridLine`, `margin`, `note`, `ruler` … | nur `heft` |

- **AMOLED** = `dark` mit den Werten aus `amoled` darüber.
- **Fachfarbe:** Index = FNV-1a des großgeschriebenen Kürzels modulo 9, wie bisher. Paare aus `subjects`: Füllung und Text darauf. Eine von WebUntis gelieferte oder selbst gewählte Fachfarbe hat Vorrang. Dann ist der Text darauf Schwarz oder Weiß, je nachdem, was mehr Kontrast hat. Liegt der Farbton zwischen 240° und 325°, wird stattdessen die eigene Palette benutzt (kein Lila).
- **Akzentfarbe:** Die alte Auswahl (Blau, Teal, Grün, Orange, Pink) entfällt. Der Look bringt seinen Akzent mit. Der gespeicherte Wert wird nicht mehr gelesen, aber auch nicht gelöscht.

## Schrift

| Look | Überschrift | Text |
|---|---|---|
| `linie` | Overpass 900 | Overpass 400, 600, 800 |
| `heft` | Playpen Sans 700 | Atkinson Hyperlegible 400, 700 |
| `block` | Archivo 900, Breite 125 % | Archivo 400 bis 800 |

- Dateien: `assets/fonts` (`.ttf` für Android und Apple, `.woff` für Web und Desktop), gebaut mit `tool/build_fonts.py`. Feste Schnitte, keine variablen Achsen. `archivo_wide_black` ist der breite Titelschnitt. Fehlt ein seltenes Zeichen, zeichnet es das System; Playpen Sans hat keine gleich breiten Ziffern und wird nicht für Uhrzeiten benutzt.
- Schriften liegen in der App, nie von einem fremden Server. Alle vier stehen unter der SIL Open Font License, der Lizenztext kommt in die Lizenzliste der App.
- Größen: Titel 28 bis 32, Zwischentitel 18 bis 20, Text 15 bis 17, kleinste Schrift 13. Uhrzeiten mit Ziffern gleicher Breite.
- Die Schriftgröße des Systems gilt. Bei großer Schrift bricht Text um oder wird gekürzt, er überlappt nie.

## Bausteine je Look

**Jetzt** (oben auf Start, in Widgets und auf der Uhr)

- `linie`: gelber Kopf. Riesige Zahl „25 Minuten“, darunter „bis Mathematik in Raum 112“. Vor Schulbeginn zählt sie bis zur ersten Stunde, nach Schulschluss steht dort „Frei“ und die erste Stunde des nächsten Schultags.
- `heft`: Heft in Fachfarbe mit dunklerem Rücken und versetzter Kante, weißes Etikett mit Fach, Raum, Lehrkraft, darunter „noch 25 Minuten“ und das Lineal: 0 bis Stundenlänge, vergangener Teil dunkler, rote Marke bei jetzt.
- `block`: Fläche in Fachfarbe über die volle Breite bis unter die Statusleiste. Kürzel riesig, darunter Name, Raum, Lehrkraft, „noch 25 min“ und „bis 10:45“. Der vergangene Anteil ist von links leicht abgedunkelt.

**Tagesliste**

- `linie`: senkrechte Linie, Abschnitt je Stunde in Fachfarbe (14 breit), weiße Stationen mit dunklem Ring, Marke „Du bist hier, 10:20“, am Ende gefüllte Station „15:25 Schulschluss“. Vergangenes in `text2`. Entfall: Linie gestrichelt, Name durchgestrichen, Wort „entfällt“.
- `heft`: Zeilen auf dem Karo mit Zeit, kleinem Heftrücken in Fachfarbe, Name, Raum.
- `block`: volle Bänder in Fachfarbe ohne Abstand, Höhe mindestens 64. Vergangenes auf `past` mit `text2`, Entfall ohne Füllung mit Rand in `cancelled`.

**Stundenkachel im Wochenplan**

- `linie`: Linie je Tag, Station am Stundenbeginn, Kürzel und Raum rechts daneben. Status als gelbe Station plus Wort, Entfall als rote Station und gestrichelte Linie.
- `heft`: gefüllte Kachel mit dunklerem linkem Rücken, Status als gelber Zettel unten.
- `block`: gefüllte Kachel ohne Radius, Status als dunkle Pille, jetzt mit 4 breitem Innenrand.

Gleichzeitige Stunden stehen in jedem Look nebeneinander. Reicht die Breite nicht, zeigt der Plan die Tagesansicht.

**Alles andere** (Noten, Fehlzeiten, Nachrichten, Eduvidual, Einstellungen) benutzt dieselben Karten, Zeilen, Knöpfe und Felder mit den Rollen oben. `heft` zeigt das Karo auf dem Grund, `linie` den gelben Kopf, `block` flächige Karten ohne Rand.

## Form

- Radien aus `radius`. Keine Schatten außer den zwei versetzten Kanten in `heft` (Heft und Zettel).
- Abstände 4, 8, 12, 16, 20, 24. Seitenrand 16 bis 20, in `heft` links 42 (rechts vom Rand des Papiers).
- Antippbares ist mindestens 44 × 44 (Android 48 × 48).
- Symbole: Material Symbols Outlined, auf Apple SF Symbols.

## Bewegung

- Neue Inhalte tauschen sich an Ort und Stelle, ohne Sprung und ohne Ausblenden des alten Stands.
- Erlaubt: Tab- und Wochenwechsel (höchstens 200 ms), Fortschritt der laufenden Stunde, Häkchen beim Abhaken.
- „Bewegung reduzieren“ schaltet alles davon ab.

## Navigation

- **Handy (schmal, unter 840 dp):** untere Navigationsleiste mit 5 Zielen:
  1. Start
  2. Plan
  3. Aufgaben
  4. Noten
  5. Mehr (mit Badge). „Mehr“ öffnet Fehlzeiten, Nachrichten, Suche & Räume, Einstellungen und Profil.
  - Das aktive Ziel steht auf `navActive`.
- **Desktop/Tablet (breit):** linke Seitenleiste:
  - oben Logo und „Schulpult“, darunter das Suchfeld „Suche  Strg K“
  - dann Start, Plan, Noten, Fehlzeiten, Suche & Räume, Planer, Nachrichten (mit Badge)
  - unten Zahnrad und Avatar
  - Der Inhalt liegt rechts daneben, beim Plan zusätzlich mit Legende rechts.
- Es gibt keine Text-Button-Reihen als Navigation.

## Screens (Mindestumfang)

- **Start:** Gruß, Datum, „Stand …“, Suche, Aktualisieren. Dann Jetzt, der Rest des Tages, Abgaben und Hausübungen, Prüfungen. Reihenfolge und Sichtbarkeit bleiben einstellbar.
- **Plan:** „Stundenplan“, „KW n, Datumsbereich“, vor und zurück, Woche oder Tag, Legende. Antippen öffnet die Details.
- **Aufgaben:** Hausübungen, Prüfungen, Planer mit Zählern, Abhaken.
- **Noten:** Fächerliste mit Schnitt, Detail mit Noten und Diagramm.
- **Fehlzeiten, Nachrichten, Suche & Räume, Eduvidual, Einstellungen.**
- **Look wählen:** drei große Vorschauen mit echten Bausteinen und Beispieldaten (nicht als Bild), Name und ein Satz, ein Knopf „Diesen nehmen“. Kommt beim ersten Start vor der Schulsuche. Bestehende Nutzer sehen die Auswahl einmal nach dem Update und können sie schließen, dann gilt `linie`. In den Einstellungen unter „Aussehen“.
- **Anmeldung (Onboarding):**
  1. Willkommen mit Logo
  2. Schule suchen (Liste mit Name und Ort)
  3. Benutzername und Passwort (oder QR)
  4. Eduvidual (optional, „Überspringen“)
  5. Schulpult-Konto (optional, „Überspringen“)
  6. fertig
  - Jeder Schritt ist ein eigener, zentrierter Screen mit großer Überschrift.
- **Uhr:** immer dunkel. Jetzt als Zahl und Fach im gewählten Look, darunter „Heute“. Kachel, Komplikation und Handy-Widgets benutzen dieselben Farben.

## Regeln

- Hell und Dunkel folgen dem System. Einstellbar: Hell, Dunkel, AMOLED, System. Gilt für jeden Look.
- `look` wird als `linie`, `heft` oder `block` gespeichert und mit dem Schulpult-Konto abgeglichen. Unbekannte Werte ergeben `linie`.
- Zustände wie in `spec/fixtures/cache_policy.json`: Vorschau, Inhalt, leer, nicht freigegeben, Fehler. Nie ein Ladebildschirm.
- Alle Texte auf Deutsch und Englisch.
- Keine Funktion geht beim Umbau verloren. Bestehende Tests bleiben grün und werden nicht abgeschwächt.
- **Kein Lila oder Violett, nirgends.**
