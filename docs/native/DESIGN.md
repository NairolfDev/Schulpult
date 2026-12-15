# Schulpult-Design für alle nativen Apps

Vorbild ist die Flutter-App. Jede native App (Android, Wear OS, iOS/watchOS, Web, Desktop) soll genauso aussehen und sich genauso bedienen lassen.

**Quellen der Wahrheit:**
- **Code:** `lib/core/theme/app_theme.dart` für Farben, Radien und Typografie.
- **Screens:**
  - `lib/features/shell/app_shell.dart` (Navigation)
  - `lib/features/home/home_screen.dart`
  - `lib/features/timetable/` (`week_grid.dart`, `day_list.dart`, `legend.dart`, `lesson_style.dart`, `lesson_details.dart`)
  - `lib/features/tasks/`, `grades/`, `absences/`, `messages/`, `search/`, `settings/`, `onboarding/`, `auth/`
- **Bilder:**
  - `docs/screenshots/store/de-*.png` (Handy)
  - `docs/screenshots/store/de-wear-*.png` (Uhr)
  - `docs/screenshots/laptop-*.png` (Desktop-Layout). Die Akzentfarbe dort ist veraltet: Akzent ist **Blau**, nie Lila oder Violett.

## Farben (hell / dunkel)

| Token | Hell | Dunkel |
|---|---|---|
| canvas | #F5F6FA | #0B0D14 (AMOLED #000000) |
| surface | #FFFFFF | #141722 |
| surfaceNested | #EEF0F6 | #1C2030 |
| border | #E3E6EE | #272C3D |
| textPrimary | #0F1222 | #F2F3F8 |
| textSecondary | #545B6E | #A2A8BA |
| textTertiary | #8A90A2 | #6E7488 |
| Akzent (Standard Blau) | #2563EB | #60A5FA |
| Entfall | #DC2626 | #F87171 |
| Vertretung | #EA580C | #FB923C |
| Raumänderung | #D97706 | #FBBF24 |
| Prüfung | #DB2777 | #F472B6 |
| Sonderstunde | #CA8A04 | #FACC15 |
| Hausübung | #0284C7 | #38BDF8 |

- **Fachfarben:** Jedes Fach bekommt eine stabile Farbe aus der Palette in `app_theme.dart` (ab Zeile ~220). Sie erscheint als linker Balken plus heller Hintergrund-Ton der Stunde.
- **Jetzt-Karte:** Verlauf von Blau #2563EB nach Teal #0D9488, weißer Text, Fortschrittsbalken.
- **Akzentfarben wählbar:** Blau, Teal, Grün, Orange, Pink. Kein Lila.

## Form

- Karten mit Radius 20–24 auf `surface` und dünnem `border`, keine harten Schatten.
- Großzügiges Padding (16–24).
- Fette, große Überschriften: Bildschirmtitel ca. 28–32 sp bold, darunter Untertitel in `textSecondary`.
- Chips und Pillen voll gerundet. Der ausgewählte Tag ist eine blaue Pille.
- Icons im Stil von Material Symbols Outlined (iOS: SF Symbols in entsprechender Form).

## Navigation

- **Handy (schmal, unter 840 dp):** untere Navigationsleiste mit 5 Zielen:
  1. Start
  2. Plan
  3. Aufgaben
  4. Noten
  5. Mehr (mit Badge). „Mehr“ öffnet Fehlzeiten, Nachrichten, Suche & Räume, Einstellungen und Profil.
  - Die aktive Leiste hat einen hellblauen Pillen-Indikator.
- **Desktop/Tablet (breit):** linke Seitenleiste:
  - oben Logo und „Schulpult“, darunter das Suchfeld „Suche  Strg K“
  - dann Start, Plan, Noten, Fehlzeiten, Suche & Räume, Planer, Nachrichten (mit Badge)
  - unten Zahnrad und Avatar
  - Der Inhalt liegt rechts daneben, beim Plan zusätzlich mit Legende rechts.
- Es gibt keine Text-Button-Reihen als Navigation.

## Screens (Mindestumfang)

- **Start:**
  - „Guten Morgen, <Vorname>“, darunter Datum und „Stand …“
  - rechts Suche, Aktualisieren und ein Avatar-Kreis mit Initialen
  - Karten:
    - Prüfungsfragen
    - JETZT-Karte (Verlauf) mit Fach, Raum, Lehrer, Zeit, Fortschritt, „noch X min“ und „Danach: …“
    - Heute: Liste der Stunden mit Zeit, farbigem Balken, Fach-Langname und Raum·Lehrer; die aktuelle Stunde ist umrandet
    - Hausübungen/Abgaben
    - Prüfungen
- **Plan:**
  - Titel „Stundenplan“, darunter „KW n · Datumsbereich“, dazu ‹ › und ein Umschalter Woche/Tag
  - Wochenraster mit Zeitspalte und Tageskopf, der heutige Tag als blaue Pille
  - Stunden-Kacheln mit Fachkürzel fett, Raum und Lehrer, linkem Farbbalken und hellem Fachton
  - vorbei: blass; Entfall: rot umrandet, durchgestrichen, mit ⊘-Badge; Vertretung, Prüfung und Hausübung: Badge rechts oben
  - die aktuelle Uhrzeit als rote Linie mit Punkt
  - Doppelstunden verbunden
  - Legende (Handy: aufklappbar unten; Desktop: rechts)
  - Tag-Ansicht als Liste
  - Antippen öffnet die Stunden-Details als Bottom-Sheet bzw. Dialog
- **Aufgaben:** Tabs Hausübungen / Prüfungen / Planer mit Zählern, Listen-Karten, Abhaken.
- **Noten:** Fächerliste mit Schnitt-Badge, Detail mit Noten und Diagramm.
- **Fehlzeiten, Nachrichten, Suche & Räume, Einstellungen:** im gleichen Kartenstil.
- **Anmeldung (Onboarding):**
  1. Willkommen mit Logo
  2. Schule suchen (Liste mit Name und Ort)
  3. Benutzername und Passwort (oder QR)
  4. Eduvidual (optional, „Überspringen“)
  5. Schulpult-Konto (optional, „Überspringen“)
  6. fertig
  - Jeder Schritt ist ein eigener, zentrierter Screen mit großer Überschrift.
- **Uhr (Wear OS / watchOS):** schwarz, JETZT-Karte (abgerundet, dunkel, blaues Label, großes Fachkürzel, Raum·Lehrer, Fortschritt, „noch X min“), darunter „Heute“ mit Stunden-Chips; dazu Tile und Komplikation im selben Stil.

## Regeln

- Hell/Dunkel folgt dem System, die Einstellung erlaubt Hell, Dunkel, AMOLED und System.
- Alle Texte auf Deutsch und Englisch wie bisher.
- Keine Funktion darf beim Umbau verloren gehen. Bestehende Tests bleiben grün und werden nicht abgeschwächt.
- **Kein Lila oder Violett, nirgends.**
