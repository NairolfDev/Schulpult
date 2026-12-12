// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appName => 'Schulpult';

  @override
  String get appTagline => 'Dein Stundenplan. Klar, schnell, überall.';

  @override
  String get commonCancel => 'Abbrechen';

  @override
  String get commonSave => 'Speichern';

  @override
  String get commonDelete => 'Löschen';

  @override
  String get commonClose => 'Schließen';

  @override
  String get commonBack => 'Zurück';

  @override
  String get commonNext => 'Weiter';

  @override
  String get commonDone => 'Fertig';

  @override
  String get commonRetry => 'Erneut versuchen';

  @override
  String get commonEdit => 'Bearbeiten';

  @override
  String get commonAdd => 'Hinzufügen';

  @override
  String get commonReset => 'Zurücksetzen';

  @override
  String get commonSkip => 'Überspringen';

  @override
  String get commonDetails => 'Details';

  @override
  String get commonShare => 'Teilen';

  @override
  String get commonToday => 'Heute';

  @override
  String get commonTomorrow => 'Morgen';

  @override
  String get commonYesterday => 'Gestern';

  @override
  String get commonNow => 'Jetzt';

  @override
  String get commonNone => 'Keine';

  @override
  String get commonUnknown => 'Unbekannt';

  @override
  String get commonAutomatic => 'Automatisch';

  @override
  String get commonOn => 'An';

  @override
  String get commonOff => 'Aus';

  @override
  String get commonSearch => 'Suchen';

  @override
  String get commonLoading => 'Lädt …';

  @override
  String get commonOffline => 'Offline';

  @override
  String get commonMore => 'Mehr';

  @override
  String get commonOk => 'OK';

  @override
  String get commonYes => 'Ja';

  @override
  String get commonNo => 'Nein';

  @override
  String commonMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Minuten',
      one: '1 Minute',
    );
    return '$_temp0';
  }

  @override
  String commonMinutesShort(int count) {
    return '$count min';
  }

  @override
  String commonHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Stunden',
      one: '1 Stunde',
    );
    return '$_temp0';
  }

  @override
  String commonDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage',
      one: '1 Tag',
    );
    return '$_temp0';
  }

  @override
  String commonInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count Tagen',
      one: 'morgen',
      zero: 'heute',
    );
    return '$_temp0';
  }

  @override
  String commonDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'vor $count Tagen',
      one: 'gestern',
      zero: 'heute',
    );
    return '$_temp0';
  }

  @override
  String commonLastSynced(String time) {
    return 'Aktualisiert $time';
  }

  @override
  String get commonNeverSynced => 'Noch nicht synchronisiert';

  @override
  String commonPeriodRange(int from, int to) {
    return '$from.–$to. Stunde';
  }

  @override
  String commonPeriodSingle(int number) {
    return '$number. Stunde';
  }

  @override
  String get navHome => 'Start';

  @override
  String get navTimetable => 'Plan';

  @override
  String get navGrades => 'Noten';

  @override
  String get navAbsences => 'Fehlzeiten';

  @override
  String get navMore => 'Mehr';

  @override
  String get navFilter => 'Suche & Räume';

  @override
  String get navTasks => 'Aufgaben';

  @override
  String get navMessages => 'Nachrichten';

  @override
  String get navSettings => 'Einstellungen';

  @override
  String get errorAuth =>
      'Anmeldung fehlgeschlagen. Bitte Benutzername und Passwort prüfen.';

  @override
  String get errorNetwork =>
      'Keine Verbindung zu WebUntis. Es werden gespeicherte Daten angezeigt.';

  @override
  String get errorNetworkShort => 'Keine Verbindung';

  @override
  String get errorServer => 'WebUntis hat einen Fehler gemeldet.';

  @override
  String get errorGeneric => 'Etwas ist schiefgelaufen.';

  @override
  String get issueForbidden =>
      'Deine Schule gibt diese Daten für Schüler:innen nicht frei.';

  @override
  String get issueUnavailable =>
      'Dieser Bereich wird von deinem WebUntis-Server nicht angeboten.';

  @override
  String get issueOffline => 'Offline – zuletzt gespeicherte Daten.';

  @override
  String get issueFailed => 'Konnte nicht geladen werden.';

  @override
  String get statusCancelled => 'Entfall';

  @override
  String get statusSubstitution => 'Vertretung';

  @override
  String get statusRoomChange => 'Raumänderung';

  @override
  String get statusExam => 'Prüfung';

  @override
  String get statusSpecial => 'Sonderstunde';

  @override
  String get statusAdditional => 'Zusatzstunde';

  @override
  String get statusCurrent => 'Läuft gerade';

  @override
  String get statusPast => 'Vorbei';

  @override
  String get statusRegular => 'Regulär';

  @override
  String get statusHomework => 'Hausübung';

  @override
  String get statusInfo => 'Info';

  @override
  String get timeJustNow => 'gerade eben';

  @override
  String timeMinutesAgo(int count) {
    return 'vor $count min';
  }

  @override
  String weekLabel(int week) {
    return 'KW $week';
  }

  @override
  String get timetableTitle => 'Stundenplan';

  @override
  String get timetableViewWeek => 'Woche';

  @override
  String get timetableViewDay => 'Tag';

  @override
  String get timetablePrevWeek => 'Vorherige Woche';

  @override
  String get timetableNextWeek => 'Nächste Woche';

  @override
  String get timetablePrevDay => 'Vorheriger Tag';

  @override
  String get timetableNextDay => 'Nächster Tag';

  @override
  String get timetableToCurrentWeek => 'Zur aktuellen Woche';

  @override
  String get timetableEmptyWeek => 'Keine Stunden in dieser Woche';

  @override
  String get timetableEmptyWeekHint =>
      'Vielleicht Ferien? Wische zur nächsten Woche.';

  @override
  String get timetableNotStored => 'Offline nicht gespeichert';

  @override
  String get timetableNotStoredHint =>
      'Diese Woche wurde noch nie geladen. Mit Internet holt Schulpult sie – und die nächsten vier Wochen gleich mit.';

  @override
  String get timetableEmptyDay => 'Keine Stunden an diesem Tag';

  @override
  String get timetableFreePeriod => 'Freistunde';

  @override
  String timetableBreak(int minutes) {
    return 'Pause · $minutes min';
  }

  @override
  String get timetableNextWeekHint =>
      'Wochenende – du siehst schon die nächste Woche.';

  @override
  String get timetableRefresh => 'Aktualisieren';

  @override
  String get timetableExport => 'Kalender-Export (.ics)';

  @override
  String get legendTitle => 'Legende';

  @override
  String get legendShow => 'Legende anzeigen';

  @override
  String get legendStatusSection => 'Status';

  @override
  String get legendSubjectsSection => 'Fächer diese Woche';

  @override
  String get legendCurrent => 'Aktuelle Stunde';

  @override
  String get legendPast => 'Bereits vorbei';

  @override
  String get legendHomework => 'Hausübung fällig';

  @override
  String get legendMerged => 'Doppelstunde (verbunden)';

  @override
  String get legendNowLine => 'Aktuelle Uhrzeit';

  @override
  String get detailsTeacher => 'Lehrkraft';

  @override
  String get detailsRoom => 'Raum';

  @override
  String get detailsClass => 'Klasse';

  @override
  String get detailsGroup => 'Gruppe';

  @override
  String get detailsInfo => 'Info';

  @override
  String get detailsLessonText => 'Lehrstoff';

  @override
  String get detailsSubstText => 'Vertretungstext';

  @override
  String detailsInsteadOf(String name) {
    return 'statt $name';
  }

  @override
  String get detailsExams => 'Prüfungen';

  @override
  String get detailsHomework => 'Hausübungen';

  @override
  String get detailsTeacherPlan => 'Plan dieser Lehrkraft';

  @override
  String get detailsRoomPlan => 'Plan dieses Raums';

  @override
  String get detailsClassPlan => 'Plan dieser Klasse';

  @override
  String get detailsFreeRooms => 'Freie Räume jetzt';

  @override
  String detailsDuration(int minutes) {
    return '$minutes min';
  }

  @override
  String detailsRemaining(int minutes) {
    return 'noch $minutes min';
  }

  @override
  String detailsStartsIn(int minutes) {
    return 'beginnt in $minutes min';
  }

  @override
  String get shortcutsTitle => 'Tastenkürzel';

  @override
  String get shortcutPrevNext => 'Woche/Tag zurück/vor';

  @override
  String get shortcutToday => 'Zu heute springen';

  @override
  String get shortcutRefresh => 'Aktualisieren';

  @override
  String get shortcutTabs => 'Bereiche wechseln';

  @override
  String get shortcutHelp => 'Diese Übersicht';

  @override
  String get shortcutViewToggle => 'Woche/Tag umschalten';

  @override
  String get shortcutPrint => 'Entschuldigung drucken';

  @override
  String get exportTitle => 'Kalender exportieren';

  @override
  String get exportHint =>
      'Erstellt eine .ics-Datei für Google Kalender, Outlook & Co.';

  @override
  String get exportThisWeek => 'Angezeigte Woche';

  @override
  String get exportFourWeeks => 'Nächste 4 Wochen';

  @override
  String get exportExamsOnly => 'Nur Prüfungen';

  @override
  String get exportIncludeExams => 'Prüfungen einschließen';

  @override
  String get exportSkipCancelled => 'Entfallene Stunden weglassen';

  @override
  String get exportButton => 'Exportieren & teilen';

  @override
  String get exportFailed => 'Export fehlgeschlagen.';

  @override
  String get welcomeTitle => 'Willkommen bei Schulpult';

  @override
  String get welcomeSubtitle =>
      'Der schnelle, schöne Stundenplan für WebUntis.';

  @override
  String get welcomeFeature1 => 'Stundenplan mit Änderungen auf einen Blick';

  @override
  String get welcomeFeature2 =>
      'Fehlstunden, Entschuldigungen & Noten im Griff';

  @override
  String get welcomeFeature3 => 'Mehrere Schulen & Profile';

  @override
  String get welcomeLanguage => 'Sprache';

  @override
  String get welcomeChooseSchool => 'Schule auswählen';

  @override
  String get welcomePrivacy =>
      'Deine Zugangsdaten bleiben verschlüsselt auf diesem Gerät.';

  @override
  String get languageSystem => 'Systemsprache';

  @override
  String get languageSystemShort => 'System';

  @override
  String get languageGerman => 'Deutsch';

  @override
  String get languageEnglish => 'English';

  @override
  String get schoolSearchTitle => 'Schule suchen';

  @override
  String get schoolSearchHint => 'Name, Ort oder Kürzel der Schule';

  @override
  String get schoolSearchMinChars => 'Mindestens 3 Zeichen eingeben';

  @override
  String get schoolSearchTooMany => 'Zu viele Treffer – bitte genauer suchen.';

  @override
  String get schoolSearchNoResults => 'Keine Schule gefunden';

  @override
  String get schoolSearchUnavailable =>
      'Die Schulsuche ist gerade nicht erreichbar.';

  @override
  String get schoolSearchManual => 'Schule nicht gefunden? Manuell eingeben';

  @override
  String get schoolSearchManualTitle => 'Manuelle Eingabe';

  @override
  String get loginTitle => 'Anmelden';

  @override
  String get loginReauthTitle => 'Bitte erneut anmelden';

  @override
  String get loginReauthHint =>
      'Dein Passwort ist auf diesem Gerät nicht (mehr) gespeichert.';

  @override
  String get loginSchool => 'Schule';

  @override
  String get loginChangeSchool => 'Ändern';

  @override
  String get loginUsername => 'Benutzername';

  @override
  String get loginPassword => 'Passwort';

  @override
  String get loginShowPassword => 'Passwort anzeigen';

  @override
  String get loginHidePassword => 'Passwort verbergen';

  @override
  String get loginSubmit => 'Anmelden';

  @override
  String get loginAdvanced => 'Erweitert';

  @override
  String get loginServer => 'Server';

  @override
  String get loginServerHint => 'z. B. schule.webuntis.com';

  @override
  String get loginSchoolName => 'Schul-Kürzel (Login-Name)';

  @override
  String get loginProxy => 'CORS-Proxy (nur Web)';

  @override
  String get loginProxyHint => 'Wird später über Firebase bereitgestellt';

  @override
  String get loginRequired => 'Pflichtfeld';

  @override
  String get loginOtherProfile => 'Anderes Profil wählen';

  @override
  String get loginRemoveProfile => 'Profil entfernen';

  @override
  String get loginWebHint =>
      'Im Browser blockiert WebUntis direkte Anfragen (CORS). Nutze die Android-App oder einen Proxy.';

  @override
  String get profilesTitle => 'Welche Schule?';

  @override
  String get profilesSubtitle => 'Wähle dein Profil für diese Sitzung.';

  @override
  String get profilesAdd => 'Schule hinzufügen';

  @override
  String get profilesManage => 'Profile verwalten';

  @override
  String get profilesSwitch => 'Profil wechseln';

  @override
  String profilesLastUsed(String date) {
    return 'Zuletzt: $date';
  }

  @override
  String profilesRemoveConfirm(String name) {
    return 'Profil „$name“ mit allen gespeicherten Daten und Noten entfernen?';
  }

  @override
  String get profilesActive => 'Aktiv';

  @override
  String get profilesSignOut => 'Abmelden';

  @override
  String get splashLoading => 'Schulpult startet …';

  @override
  String homeGreetingMorning(String name) {
    return 'Guten Morgen, $name';
  }

  @override
  String homeGreetingDay(String name) {
    return 'Hallo, $name';
  }

  @override
  String homeGreetingEvening(String name) {
    return 'Guten Abend, $name';
  }

  @override
  String get homeNow => 'Jetzt';

  @override
  String get homeNext => 'Danach';

  @override
  String get homeUpNext => 'Als Nächstes';

  @override
  String homeRemaining(int minutes) {
    return 'noch $minutes min';
  }

  @override
  String homeStartsIn(int minutes) {
    return 'in $minutes min';
  }

  @override
  String get homeBreak => 'Pause';

  @override
  String homeBreakUntil(String time) {
    return 'Pause bis $time';
  }

  @override
  String get homeBeforeSchool => 'Gleich geht\'s los';

  @override
  String get homeSchoolOver => 'Schulschluss';

  @override
  String get homeSchoolOverHint => 'Für heute hast du es geschafft.';

  @override
  String get homeNoSchoolToday => 'Heute kein Unterricht';

  @override
  String homeNextSchoolDay(String day) {
    return 'Nächster Schultag: $day';
  }

  @override
  String get homeToday => 'Heute';

  @override
  String homeTodayCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Stunden',
      one: '1 Stunde',
      zero: 'Keine Stunden',
    );
    return '$_temp0';
  }

  @override
  String get homeChanges => 'Änderungen';

  @override
  String get homeChangesEmpty => 'Keine Änderungen in den nächsten Tagen';

  @override
  String homeChangesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen',
      one: '1 Änderung',
    );
    return '$_temp0';
  }

  @override
  String get homeNextExam => 'Nächste Prüfung';

  @override
  String get homeNoExams => 'Keine Prüfungen eingetragen';

  @override
  String homeExamIn(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'in $days Tagen',
      one: 'Morgen',
      zero: 'Heute!',
    );
    return '$_temp0';
  }

  @override
  String homeMoreExams(int count) {
    return '+$count weitere';
  }

  @override
  String get homeHomework => 'Hausübungen';

  @override
  String get homeHomeworkEmpty => 'Nichts fällig';

  @override
  String homeMessages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ungelesene Nachrichten',
      one: '1 ungelesene Nachricht',
    );
    return '$_temp0';
  }

  @override
  String homeGradePrompts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Fragen zu deinen Prüfungen',
      one: '1 Frage zu deinen Prüfungen',
    );
    return '$_temp0';
  }

  @override
  String get homeGradePromptsAction => 'Jetzt beantworten';

  @override
  String get homeWatchTitle => 'Schulpult gibt es auch für deine Uhr';

  @override
  String get homeWatchText =>
      'Stundenplan, nächste Stunde und Raum direkt am Handgelenk.';

  @override
  String get homeWatchInstall => 'Auf der Uhr installieren';

  @override
  String get homeWatchOpened =>
      'Schau auf deine Uhr: dort ist der Play Store offen.';

  @override
  String get homeOpenTimetable => 'Zum Stundenplan';

  @override
  String homeSynced(String time) {
    return 'Stand $time';
  }

  @override
  String get absencesUnexcusedTitle => 'Unentschuldigt';

  @override
  String absencesHoursOf(int hours, int limit) {
    return '$hours / $limit Std.';
  }

  @override
  String get absencesLevelNone => 'Alles entschuldigt – super!';

  @override
  String get absencesLevelLow => 'Noch im grünen Bereich.';

  @override
  String get absencesLevelElevated =>
      'Behalte das im Auge und entschuldige bald.';

  @override
  String absencesLevelHigh(int left) {
    return 'Achtung: nur noch $left Stunden bis zur Grenze! Bitte jetzt entschuldigen.';
  }

  @override
  String absencesLevelCritical(int limit) {
    return '$limit unentschuldigte Stunden erreicht! Entschuldige SOFORT – sonst droht die Abmeldung vom Schulbesuch.';
  }

  @override
  String get absencesExcuseNow => 'Jetzt entschuldigen';

  @override
  String absencesOpenEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count offene Einträge',
      one: '1 offener Eintrag',
      zero: 'keine offenen Einträge',
    );
    return '$_temp0';
  }

  @override
  String get gradesTitle => 'Noten';

  @override
  String get gradesTabOverview => 'Übersicht';

  @override
  String get gradesTabEntries => 'Einträge';

  @override
  String get gradesTabStats => 'Statistik';

  @override
  String get gradesOverall => 'Gesamtschnitt';

  @override
  String get gradesNoGrades => 'Noch keine Noten';

  @override
  String get gradesNoGradesHint =>
      'Nach jeder Prüfung fragt Schulpult, wie es gelaufen ist. Du kannst auch selbst Noten eintragen.';

  @override
  String get gradesAdd => 'Note eintragen';

  @override
  String get gradesEdit => 'Eintrag bearbeiten';

  @override
  String get gradesSubject => 'Fach';

  @override
  String get gradesCategory => 'Kategorie';

  @override
  String get gradesTitleField => 'Bezeichnung';

  @override
  String get gradesDate => 'Datum';

  @override
  String get gradesGrade => 'Note';

  @override
  String get gradesPercent => 'Prozent';

  @override
  String get gradesEstimate => 'Deine Einschätzung';

  @override
  String get gradesResult => 'Ergebnis';

  @override
  String get gradesGradeOrPercent => 'Note und/oder Prozent';

  @override
  String gradesPercentMeans(String grade) {
    return 'entspricht Note $grade';
  }

  @override
  String get gradesNeedValue => 'Gib eine Note oder Prozent an.';

  @override
  String gradesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Noten',
      one: '1 Note',
      zero: 'keine Noten',
    );
    return '$_temp0';
  }

  @override
  String gradesPendingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count offen',
      one: '1 offen',
    );
    return '$_temp0';
  }

  @override
  String get gradesSourceWebUntis => 'aus WebUntis';

  @override
  String get gradesSourceExam => 'Prüfung';

  @override
  String get gradesSourceManual => 'manuell';

  @override
  String get gradesStatusAwaitingEstimate => 'Einschätzung offen';

  @override
  String get gradesStatusAwaitingResult => 'Ergebnis offen';

  @override
  String get gradesStatusDone => 'Fertig';

  @override
  String get gradesStatusSkipped => 'Nicht bewertet';

  @override
  String get gradesCategorySchoolwork => 'Schularbeit';

  @override
  String get gradesCategoryTest => 'Test';

  @override
  String get gradesCategoryOral => 'Mündlich';

  @override
  String get gradesCategoryParticipation => 'Mitarbeit';

  @override
  String get gradesCategoryHomework => 'Hausübung';

  @override
  String get gradesCategoryProject => 'Projekt';

  @override
  String get gradesCategoryOther => 'Sonstiges';

  @override
  String get gradesWeights => 'Gewichtung';

  @override
  String get gradesWeightsHint =>
      'Wie stark zählt jede Kategorie in diesem Fach?';

  @override
  String get gradesWeightsDefault => 'Standard-Gewichtung';

  @override
  String get gradesWeightsReset => 'Auf Standard zurücksetzen';

  @override
  String get gradesWhatDoINeed => 'Was brauche ich?';

  @override
  String get gradesTarget => 'Zielnote';

  @override
  String get gradesNextIn => 'Nächste Leistung';

  @override
  String gradesNeedResult(String grade, String percent) {
    return 'Du brauchst mindestens eine $grade (≈ $percent %).';
  }

  @override
  String get gradesNeedSafe => 'Das Ziel ist sicher – selbst mit einer 5.';

  @override
  String get gradesNeedUnreachable =>
      'Mit einer Leistung nicht mehr erreichbar – selbst eine 1 reicht nicht.';

  @override
  String get gradesNeedNoData => 'Trage zuerst Noten in diesem Fach ein.';

  @override
  String get gradesByCategory => 'Nach Kategorie';

  @override
  String gradesEntriesIn(String subject) {
    return 'Einträge in $subject';
  }

  @override
  String get gradesDeleteConfirm => 'Diesen Eintrag löschen?';

  @override
  String gradesUntisImported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Noten aus WebUntis übernommen',
      one: '1 Note aus WebUntis übernommen',
    );
    return '$_temp0';
  }

  @override
  String get gradesKey => 'Notenschlüssel';

  @override
  String get gradesKeyHint => 'Mindestprozent für jede Note';

  @override
  String gradesKeyFrom(int grade) {
    return 'Note $grade ab';
  }

  @override
  String get gradesStatsAccuracy => 'Treffsicherheit';

  @override
  String get gradesStatsAccuracyHint =>
      'Wie nah deine Einschätzung am echten Ergebnis liegt';

  @override
  String get gradesStatsHitRate => 'Treffer (± 0,5)';

  @override
  String get gradesStatsMeanError => 'Ø Abweichung';

  @override
  String gradesStatsPessimistic(String value) {
    return 'Du schätzt dich im Schnitt um $value Noten zu schlecht ein.';
  }

  @override
  String gradesStatsOptimistic(String value) {
    return 'Du schätzt dich im Schnitt um $value Noten zu gut ein.';
  }

  @override
  String get gradesStatsSpotOn =>
      'Deine Einschätzungen sind im Schnitt genau richtig.';

  @override
  String get gradesStatsEmpty => 'Noch keine Statistik';

  @override
  String get gradesStatsEmptyHint =>
      'Sobald du Prüfungen eingeschätzt und das Ergebnis erhalten hast, siehst du hier, wie gut du dich einschätzt.';

  @override
  String get gradesStatsScatter => 'Einschätzung vs. Ergebnis';

  @override
  String get gradesStatsScatterHint =>
      'Punkte auf der Linie = perfekt eingeschätzt';

  @override
  String get gradesStatsTrend => 'Notenverlauf';

  @override
  String get gradesStatsPerSubject => 'Genauigkeit pro Fach';

  @override
  String gradesStatsPairs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'aus $count Prüfungen',
      one: 'aus 1 Prüfung',
    );
    return '$_temp0';
  }

  @override
  String get gradesAxisEstimate => 'Einschätzung';

  @override
  String get gradesAxisResult => 'Ergebnis';

  @override
  String get promptEstimateTitle => 'Wie ist es gelaufen?';

  @override
  String promptEstimateQuestion(String title) {
    return 'Wie schätzt du „$title“ ein?';
  }

  @override
  String get promptResultTitle => 'Schon zurück?';

  @override
  String promptResultQuestion(String title) {
    return 'Hast du „$title“ schon zurückbekommen? Wie war es wirklich?';
  }

  @override
  String promptYourEstimate(String value) {
    return 'Deine Einschätzung: $value';
  }

  @override
  String get promptNotYet => 'Noch nicht';

  @override
  String get promptDontTrack => 'Nicht bewerten';

  @override
  String get promptLater => 'Später';

  @override
  String promptProgress(int current, int total) {
    return '$current von $total';
  }

  @override
  String get promptAllDone => 'Danke! Alles eingetragen.';

  @override
  String promptCompare(String estimate, String actual) {
    return 'Geschätzt $estimate · Echt $actual';
  }

  @override
  String get gradesStatsDeviation => 'Wie weit lagst du daneben?';

  @override
  String get gradesStatsDeviationHint =>
      'Einschätzung minus Ergebnis, in Noten';

  @override
  String get gradesStatsTooOptimistic => '← zu optimistisch';

  @override
  String get gradesStatsTooPessimistic => 'zu pessimistisch →';

  @override
  String gradesStatsExams(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Prüfungen',
      one: '1 Prüfung',
    );
    return '$_temp0';
  }

  @override
  String get gradesStatsRecent => 'Letzte Vergleiche';

  @override
  String gradesStatsAvgOff(String value) {
    return 'Ø $value daneben';
  }

  @override
  String get gradesSubjectAverage => 'Schnitt';

  @override
  String gradesWeightPercent(int value) {
    return '$value %';
  }

  @override
  String get gradesEstimateOptional => 'Einschätzung (optional)';

  @override
  String get gradesInvalidKey =>
      'Die Grenzen müssen absteigend sein (Note 1 am höchsten).';

  @override
  String widgetNow(String subject, int minutes) {
    return 'Jetzt: $subject · noch $minutes min';
  }

  @override
  String widgetNext(String subject, int minutes) {
    return 'Als Nächstes: $subject in $minutes min';
  }

  @override
  String get widgetSchoolOver => 'Unterricht für heute vorbei';

  @override
  String get widgetNoLessons => 'Heute kein Unterricht';

  @override
  String widgetNextDay(String day) {
    return 'Nächster Schultag: $day';
  }

  @override
  String get widgetCancelled => 'entfällt';

  @override
  String get widgetSubstitution => 'Vertretung';

  @override
  String get widgetExam => 'Prüfung';

  @override
  String get widgetWeekTitle => 'Wochenplan';

  @override
  String get widgetAbsencesTitle => 'Fehlstunden';

  @override
  String widgetAbsenceUnit(int limit) {
    return 'unentschuldigt · Grenze $limit';
  }

  @override
  String get widgetQuickPrint => 'Entschuldigung drucken';

  @override
  String get notifyChannelName => 'Stundenplan-Änderungen';

  @override
  String get notifyChannelDescription =>
      'Entfall, Vertretung, Raumänderung und neue Prüfungen';

  @override
  String notifyTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Stundenplan-Änderungen',
      one: 'Stundenplan-Änderung',
    );
    return '$_temp0';
  }

  @override
  String notifyCancelled(String subject, String day, String time) {
    return '$subject entfällt ($day, $time)';
  }

  @override
  String notifySubstitution(String subject, String day, String time) {
    return 'Vertretung in $subject ($day, $time)';
  }

  @override
  String notifyRoomChange(
    String subject,
    String room,
    String day,
    String time,
  ) {
    return '$subject: Raum $room ($day, $time)';
  }

  @override
  String notifyNewExam(String subject, String day) {
    return 'Neue Prüfung: $subject am $day';
  }

  @override
  String notifyMore(int count) {
    return '+$count weitere';
  }

  @override
  String get absencesTitle => 'Fehlzeiten';

  @override
  String get absencesExcused => 'Entschuldigt';

  @override
  String absencesHoursUnit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Std.',
      one: '1 Std.',
    );
    return '$_temp0';
  }

  @override
  String absencesSchoolYear(String year) {
    return 'Schuljahr $year';
  }

  @override
  String get absencesFilterOpen => 'Offen';

  @override
  String get absencesFilterExcused => 'Entschuldigt';

  @override
  String get absencesFilterAll => 'Alle';

  @override
  String get absencesEmpty => 'Keine Fehlzeiten';

  @override
  String get absencesEmptyHint =>
      'Hier erscheinen deine Fehlzeiten aus WebUntis.';

  @override
  String get absencesEmptyOpen => 'Nichts offen – alles entschuldigt.';

  @override
  String get absencesStatusOpen => 'offen';

  @override
  String get absencesStatusExcused => 'entschuldigt';

  @override
  String absencesOverdue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge sind älter als die Frist',
      one: '1 Eintrag ist älter als die Frist',
    );
    return '$_temp0';
  }

  @override
  String absencesDeadlineIn(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'noch $days Tage Frist',
      one: 'noch 1 Tag Frist',
      zero: 'Frist läuft heute ab',
    );
    return '$_temp0';
  }

  @override
  String get absencesReport => 'Abwesenheit melden';

  @override
  String get absencesReportFrom => 'Von';

  @override
  String get absencesReportTo => 'Bis';

  @override
  String get absencesReportReason => 'Grund';

  @override
  String get absencesReportNote => 'Notiz (optional)';

  @override
  String get absencesReportSubmit => 'An WebUntis senden';

  @override
  String get absencesReportSent => 'Abwesenheit gemeldet';

  @override
  String get absencesReportForbidden =>
      'Deine Schule erlaubt keine Meldung über die App. Du kannst aber eine Entschuldigung drucken.';

  @override
  String get absencesReportPrintInstead =>
      'Stattdessen als Entschuldigung drucken';

  @override
  String get absencesPrint => 'Entschuldigung drucken';

  @override
  String get absencesPrintDay => 'Für diesen Tag drucken';

  @override
  String absencesPrintSummary(int days, int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days Tage',
      one: '1 Tag',
    );
    return '$_temp0 · $hours Schulstunden';
  }

  @override
  String get absencesPrintEmptyForm => 'Leeres Formular';

  @override
  String get absencesPrintAll => 'Alle Abwesenheiten drucken';

  @override
  String get absencesPrintReasonTitle => 'Abwesenheitsgrund';

  @override
  String get absencesReasonIllness => 'Krankheit';

  @override
  String get absencesReasonDoctor => 'Arzttermin';

  @override
  String get absencesReasonPrivate => 'Privater Grund';

  @override
  String get absencesReasonBlank => 'Leer lassen';

  @override
  String get absencesReasonCustom => 'Eigener Grund (optional)';

  @override
  String get absencesReasonCustomHint => 'z. B. Facharzttermin';

  @override
  String absencesPrintFailed(String error) {
    return 'PDF konnte nicht erstellt werden: $error';
  }

  @override
  String get absencesPrintPdfNote =>
      'Das Formular ist auf Deutsch, weil es in der Schule abgegeben wird.';

  @override
  String get absencesMissingTeacher =>
      'Klassenlehrkraft fehlt auf der Entschuldigung.';

  @override
  String get absencesMissingTeacherAction => 'Eintragen';

  @override
  String get absencesSettingsHint =>
      'Grenze und Frist änderst du in den Einstellungen.';

  @override
  String absencesMinutes(String time) {
    return '$time h';
  }

  @override
  String get filterTitle => 'Suche & Räume';

  @override
  String get filterModePlans => 'Pläne';

  @override
  String get filterModeFreeRooms => 'Freie Räume';

  @override
  String get filterModeTeachers => 'Lehrkräfte finden';

  @override
  String get filterCategoryTeacher => 'Lehrkraft';

  @override
  String get filterCategoryClass => 'Klasse';

  @override
  String get filterCategoryRoom => 'Raum';

  @override
  String get filterCategorySubject => 'Fach';

  @override
  String get filterSearchHint => 'Suchen nach Kürzel oder Name…';

  @override
  String get filterNoMasterData => 'Keine Stammdaten';

  @override
  String get filterNoMasterDataHint =>
      'Deine Schule gibt diese Liste nicht frei oder sie wurde noch nicht geladen.';

  @override
  String get filterNoResults => 'Keine Treffer';

  @override
  String get filterNoResultsHint => 'Versuch es mit einem anderen Suchbegriff.';

  @override
  String get filterBackToSearch => 'Zurück zur Suche';

  @override
  String get filterPlanEmpty => 'In dieser Woche keine Stunden';

  @override
  String filterAt(String time) {
    return 'Stand $time';
  }

  @override
  String filterFreeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Räume frei',
      one: '1 Raum frei',
      zero: 'kein Raum frei',
    );
    return '$_temp0';
  }

  @override
  String filterFreeUntil(String time) {
    return 'frei bis $time';
  }

  @override
  String get filterFreeRestOfDay => 'den restlichen Tag frei';

  @override
  String get filterLoadDay => 'Tagesplan laden';

  @override
  String get filterRefresh => 'Aktualisieren';

  @override
  String get filterDayNotLoaded =>
      'Für freie Räume und Lehrkräfte wird der Tagesplan der Schule benötigt.';

  @override
  String filterTeacherNow(String room, String subject) {
    return 'jetzt in $room · $subject';
  }

  @override
  String filterTeacherNext(String time, String room) {
    return 'ab $time in $room';
  }

  @override
  String get filterTeacherFree => 'gerade keine Stunde';

  @override
  String get filterTeacherDone => 'heute keine Stunden mehr';

  @override
  String filterTeachersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Lehrkräfte',
      one: '1 Lehrkraft',
    );
    return '$_temp0';
  }

  @override
  String get filterOpenPlan => 'Plan öffnen';

  @override
  String get tasksTitle => 'Planer';

  @override
  String get tasksTabExams => 'Prüfungen';

  @override
  String get tasksTabHomework => 'Hausübungen';

  @override
  String get tasksTabDocs => 'Unterlagen';

  @override
  String get tasksTabClassReg => 'Klassenbuch';

  @override
  String get tasksExamsEmpty => 'Keine Prüfungen eingetragen';

  @override
  String get tasksExamsEmptyHint =>
      'Sobald in WebUntis Prüfungen stehen, siehst du sie hier – mit Countdown.';

  @override
  String get tasksHomeworkEmpty => 'Keine Hausübungen';

  @override
  String get tasksHomeworkEmptyHint => 'Aktuell ist nichts eingetragen.';

  @override
  String get tasksClassRegEmpty => 'Keine Einträge';

  @override
  String get tasksClassRegEmptyHint =>
      'Im Klassenbuch gibt es für dich gerade keine Einträge.';

  @override
  String get tasksUpcoming => 'Bevorstehend';

  @override
  String get tasksPast => 'Vergangen';

  @override
  String tasksDue(String day) {
    return 'fällig $day';
  }

  @override
  String get tasksDone => 'erledigt';

  @override
  String get tasksOverdue => 'überfällig';

  @override
  String get tasksExamCountdownToday => 'Heute!';

  @override
  String get tasksExamCountdownTomorrow => 'Morgen';

  @override
  String tasksExamCountdownDays(int days) {
    return 'in $days Tagen';
  }

  @override
  String get tasksExamRate => 'Einschätzen';

  @override
  String tasksExamTime(String start, String end) {
    return '$start–$end';
  }

  @override
  String get messagesTitle => 'Nachrichten';

  @override
  String get messagesEmpty => 'Keine Nachrichten';

  @override
  String get messagesEmptyHint => 'Mitteilungen aus WebUntis erscheinen hier.';

  @override
  String messagesUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ungelesen',
      one: '1 ungelesen',
      zero: 'alles gelesen',
    );
    return '$_temp0';
  }

  @override
  String messagesFrom(String sender) {
    return 'von $sender';
  }

  @override
  String get messagesNoBody => 'Diese Nachricht hat keinen Text.';

  @override
  String get messagesSelect => 'Wähle eine Nachricht aus.';

  @override
  String get settingsTitle => 'Einstellungen';

  @override
  String get settingsSectionProfile => 'Profil';

  @override
  String get settingsSectionAppearance => 'Darstellung';

  @override
  String get settingsSectionTimetable => 'Stundenplan';

  @override
  String get settingsSectionAbsences => 'Fehlzeiten & Entschuldigung';

  @override
  String get settingsSectionGrades => 'Noten';

  @override
  String get settingsSectionNotifications => 'Benachrichtigungen & Sync';

  @override
  String get settingsSectionData => 'Daten & Diagnose';

  @override
  String get settingsSectionAbout => 'Über Schulpult';

  @override
  String get settingsSectionDisplay => 'Anzeige und Bedienung';

  @override
  String get settingsAdvanced => 'Erweiterte Einstellungen';

  @override
  String get settingsAdvancedHide => 'Erweiterte Einstellungen ausblenden';

  @override
  String get settingsOtherProfiles => 'Weitere Profile';

  @override
  String get settingsStudentName => 'Name auf der Entschuldigung';

  @override
  String get settingsClassTeacher => 'Klassenlehrkraft';

  @override
  String settingsAutoDetected(String value) {
    return 'Automatisch erkannt: $value';
  }

  @override
  String get settingsNotDetected =>
      'Nicht automatisch erkannt – bitte eintragen.';

  @override
  String get settingsOverrideHint => 'Leer lassen für den erkannten Wert';

  @override
  String get settingsSelfAuthorized => 'Ich bin eigenberechtigt (18+)';

  @override
  String get settingsSelfAuthorizedHint =>
      'Ändert das Unterschriftsfeld auf der Entschuldigung.';

  @override
  String get settingsSchoolName => 'Schulname';

  @override
  String get settingsSchoolAddress => 'Schuladresse';

  @override
  String get settingsSchoolHint => 'Erscheint im Kopf der Entschuldigung.';

  @override
  String get settingsSignOut => 'Abmelden';

  @override
  String get settingsSignOutHint =>
      'Passwort vergessen, Profil bleibt erhalten';

  @override
  String get settingsLanguage => 'Sprache';

  @override
  String get settingsTheme => 'Design';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Hell';

  @override
  String get settingsThemeDark => 'Dunkel';

  @override
  String get settingsAccent => 'Akzentfarbe';

  @override
  String get settingsSubjectColors => 'Fachfarben';

  @override
  String get settingsSubjectColorsUnits => 'Schulpult';

  @override
  String get settingsSubjectColorsWebUntis => 'WebUntis';

  @override
  String get settingsSubjectColorsHint =>
      'Schulpult nutzt ruhige Farben, die sich nicht mit den Statusfarben beißen.';

  @override
  String get settingsCompact => 'Kompakte Darstellung';

  @override
  String get settingsDefaultView => 'Standardansicht';

  @override
  String get settingsMerge => 'Doppelstunden verbinden';

  @override
  String get settingsMergeHint =>
      'Gleiche Stunden direkt hintereinander werden ein Block.';

  @override
  String get settingsDimPast => 'Vergangenes abdunkeln';

  @override
  String get settingsDimPastHint =>
      'Im Stundenplan, auf der Startseite und in den Widgets';

  @override
  String get settingsTimeAxis => 'Zeitachse';

  @override
  String get settingsTimeAxisTime => 'Uhrzeit';

  @override
  String get settingsTimeAxisPeriods => 'Stundennummer';

  @override
  String get settingsLongTeacherNames => 'Lange Lehrernamen';

  @override
  String get settingsShowLegend => 'Legende anzeigen';

  @override
  String get settingsStartTab => 'Start-Tab';

  @override
  String get settingsThreshold => 'Grenze unentschuldigter Stunden';

  @override
  String settingsThresholdHint(int hours) {
    return 'Ab $hours Stunden wird alles knallrot.';
  }

  @override
  String get settingsDeadline => 'Frist zum Entschuldigen';

  @override
  String settingsDeadlineValue(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days Tage',
      one: '1 Tag',
    );
    return '$_temp0';
  }

  @override
  String get settingsGradePrompts => 'Nach Prüfungen fragen';

  @override
  String get settingsGradePromptsHint =>
      '„Wie ist es gelaufen?“ beim nächsten Öffnen der App';

  @override
  String get settingsGradeKey => 'Notenschlüssel';

  @override
  String get settingsExportGrades => 'Sicherung exportieren';

  @override
  String get settingsImportGrades => 'Sicherung importieren';

  @override
  String get settingsImportGradesHint =>
      'Füge hier den Inhalt der Sicherungsdatei (JSON) ein.';

  @override
  String get settingsImportFailed =>
      'Das sieht nicht nach einer Schulpult-Sicherung aus.';

  @override
  String settingsImported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge importiert',
      one: '1 Eintrag importiert',
    );
    return '$_temp0';
  }

  @override
  String get settingsBackgroundSync => 'Im Hintergrund aktualisieren';

  @override
  String get settingsBackgroundSyncHint =>
      'Für Widgets und Benachrichtigungen (Android)';

  @override
  String get settingsInterval => 'Intervall';

  @override
  String settingsIntervalValue(int minutes) {
    return 'alle $minutes min';
  }

  @override
  String get settingsNotifyCancellations => 'Entfall';

  @override
  String get settingsNotifySubstitutions => 'Vertretungen';

  @override
  String get settingsNotifyRooms => 'Raumänderungen';

  @override
  String get settingsNotifyExams => 'Neue Prüfungen';

  @override
  String get settingsNotifyAndroidOnly =>
      'Benachrichtigungen gibt es derzeit nur in der Android-App.';

  @override
  String get settingsClearCache => 'Zwischenspeicher leeren';

  @override
  String get settingsClearCacheHint =>
      'Gespeicherte Stundenpläne, Unterlagen und Daten dieses Profils';

  @override
  String get settingsCacheCleared => 'Zwischenspeicher geleert';

  @override
  String get settingsDiagnostics => 'Verbindungsdiagnose';

  @override
  String get settingsDiagnosticsHint =>
      'Zeigt, welche WebUntis-Bereiche deine Schule freigibt';

  @override
  String get settingsDiagnosticsOk => 'OK';

  @override
  String get settingsShortcuts => 'Tastenkürzel';

  @override
  String settingsVersion(String version) {
    return 'Version $version';
  }

  @override
  String get settingsAboutText =>
      'Ein schneller, schöner WebUntis-Client. Nicht offiziell mit Untis verbunden.';

  @override
  String get settingsProxy => 'CORS-Proxy (Web)';

  @override
  String get updateTitle => 'Update verfügbar';

  @override
  String updateBody(String version, String current) {
    return 'Schulpult $version ist da – du nutzt $current.';
  }

  @override
  String get updateWhatsNew => 'Neu in dieser Version';

  @override
  String get updateNow => 'Jetzt aktualisieren';

  @override
  String get updateLater => 'Später';

  @override
  String get updateSkip => 'Diese Version überspringen';

  @override
  String get updateHintAndroid =>
      'Die APK wird im Browser heruntergeladen. Tippe sie danach an und bestätige „Installieren“ – deine Daten bleiben erhalten.';

  @override
  String get updateHintWindows =>
      'Lade das Setup herunter und starte es – es ersetzt die alte Version.';

  @override
  String get updateHintMacos =>
      'Lade die DMG herunter und ziehe Schulpult in den Ordner „Programme“, um die alte Version zu ersetzen.';

  @override
  String get updateHintLinux =>
      'Lade das Archiv herunter und entpacke es über die alte Version.';

  @override
  String get updateHintIos =>
      'Installiere die neue Version wie beim ersten Mal (AltStore, Sideloadly oder Xcode) – die Anleitung steht auf der Release-Seite.';

  @override
  String updateUpToDate(String version) {
    return 'Du hast die neueste Version ($version).';
  }

  @override
  String get updateCheckFailed =>
      'Update-Prüfung fehlgeschlagen. Bist du online?';

  @override
  String get settingsCheckUpdates => 'Automatisch nach Updates suchen';

  @override
  String get settingsCheckUpdatesHint =>
      'Beim Start, höchstens zweimal am Tag – über GitHub bzw. Google Play.';

  @override
  String get settingsCheckNow => 'Jetzt nach Updates suchen';

  @override
  String get settingsSyncWatch => 'An Smartwatch senden';

  @override
  String get settingsSyncWatchHint =>
      'Stundenplan der nächsten Tage für die Schulpult-App auf Wear OS und Apple Watch.';

  @override
  String get settingsCalendarSync => 'In den Kalender eintragen';

  @override
  String get settingsCalendarSyncHint =>
      'Prüfungen, Entfälle, Supplierungen, späterer Schulbeginn und Abgabefristen landen im eigenen Kalender „Schulpult“ auf dem Gerät. Ausschalten entfernt den Kalender wieder.';

  @override
  String get settingsCalendarDenied =>
      'Ohne Zugriff auf den Kalender geht das nicht. Du kannst ihn in den Systemeinstellungen erlauben.';

  @override
  String get filterNow => 'Jetzt';

  @override
  String filterSlot(String name, String time) {
    return '$name. · $time';
  }

  @override
  String get absencesPrintFailedShort => 'PDF konnte nicht erstellt werden.';

  @override
  String get diagStatusForbidden => 'nicht freigegeben';

  @override
  String get diagStatusMissing => 'nicht vorhanden';

  @override
  String get diagStatusOffline => 'keine Verbindung';

  @override
  String get diagStatusError => 'Fehler';

  @override
  String get messagesAttachments => 'Anhänge';

  @override
  String get messagesAttachment => 'Anhang';

  @override
  String get messagesPreviewOnly =>
      'Nur Vorschau – der volle Text lädt, sobald eine Verbindung besteht.';

  @override
  String get messagesOpenInWebUntis => 'In WebUntis öffnen';

  @override
  String absencesDeadlinePassed(String date) {
    return 'Frist abgelaufen am $date';
  }

  @override
  String get absencesReportWholeDay => 'Ganzer Tag';

  @override
  String get absencesReportFromTime => 'ab';

  @override
  String get absencesReportToTime => 'bis';

  @override
  String get tasksTabMine => 'Meine';

  @override
  String get todoAdd => 'Neue Aufgabe';

  @override
  String get todoEmpty => 'Noch keine eigenen Aufgaben';

  @override
  String get todoEmptyHint =>
      'Plane Referate, Lernen oder Erledigungen. Deine Aufgaben bleiben nur auf diesem Gerät.';

  @override
  String get todoEdit => 'Aufgabe bearbeiten';

  @override
  String get todoTitle => 'Titel';

  @override
  String get todoTitleHint => 'Was ist zu tun?';

  @override
  String get todoSubject => 'Fach';

  @override
  String get todoNoSubject => 'Kein Fach';

  @override
  String get todoDue => 'Fällig';

  @override
  String get todoNoDue => 'Kein Datum';

  @override
  String get todoRemind => 'Erinnerung';

  @override
  String get todoNoRemind => 'Keine Erinnerung';

  @override
  String get todoNote => 'Notiz';

  @override
  String get todoChecklist => 'Checkliste';

  @override
  String get todoChecklistAdd => 'Schritt hinzufügen';

  @override
  String get todoDeleted => 'Aufgabe gelöscht';

  @override
  String get todoUndo => 'Rückgängig';

  @override
  String get todoClearDone => 'Erledigte entfernen';

  @override
  String get todoSectionOpen => 'Offen';

  @override
  String get todoSectionDone => 'Erledigt';

  @override
  String get todoToggleDone => 'Erledigt umschalten';

  @override
  String get studyPlanCreate => 'Lernplan erstellen';

  @override
  String get studyPlanRemove => 'Lernplan entfernen';

  @override
  String get studyPlanActive => 'Lernplan aktiv';

  @override
  String studyPlanSessions(int count) {
    return 'Lerneinheiten: $count';
  }

  @override
  String get studyPlanHint =>
      'Schulpult verteilt die Einheiten bis zum Vortag der Prüfung und legt sie unter „Meine“ an.';

  @override
  String studyPlanStep(String subject, int step, int total) {
    return '$subject: lernen ($step/$total)';
  }

  @override
  String studyPlanFinal(String subject) {
    return '$subject: wiederholen';
  }

  @override
  String studyPlanCreated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Lerneinheiten angelegt',
      one: '1 Lerneinheit angelegt',
    );
    return '$_temp0';
  }

  @override
  String get studyPlanTooLate => 'Für einen Lernplan ist die Zeit zu knapp.';

  @override
  String get homeworkMarkDone => 'Als erledigt markieren';

  @override
  String get homeworkMarkOpen => 'Als offen markieren';

  @override
  String get homeworkFilterOpen => 'Offen';

  @override
  String get homeworkFilterAll => 'Alle';

  @override
  String homeworkTeacher(String teacher) {
    return 'von $teacher';
  }

  @override
  String get homeworkAllDone => 'Alles erledigt';

  @override
  String get homeworkAllDoneHint =>
      'Keine offenen Hausübungen. Erledigte findest du unter „Alle“.';

  @override
  String get notesLesson => 'Notiz zu dieser Stunde';

  @override
  String get notesSubject => 'Notiz zum Fach';

  @override
  String get notesHint => 'Nur auf diesem Gerät gespeichert';

  @override
  String get notesHasNote => 'Notiz vorhanden';

  @override
  String get detailsTopic => 'Lehrstoff';

  @override
  String get detailsLessonNotes => 'Stundeninfo';

  @override
  String get detailsLoadingTopic => 'Lehrstoff wird geladen…';

  @override
  String holidayCountdown(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Noch $days Schultage',
      one: 'Noch 1 Schultag',
      zero: 'Ab morgen frei',
    );
    return '$_temp0';
  }

  @override
  String holidayNow(String date) {
    return 'Bis $date';
  }

  @override
  String holidayFrom(String start, String end) {
    return '$start – $end';
  }

  @override
  String holidayNoSchool(String name) {
    return '$name: keine Schule';
  }

  @override
  String get homeNewsTitle => 'Heute an der Schule';

  @override
  String get homeDueTitle => 'Heute fällig';

  @override
  String get homeDueTomorrow => 'Morgen fällig';

  @override
  String homeDueOverdue(int count) {
    return '$count überfällig';
  }

  @override
  String get homeHolidayTitle => 'Ferien';

  @override
  String get searchTitle => 'Suche';

  @override
  String get searchHint => 'Fächer, Lehrkräfte, Räume, Aufgaben …';

  @override
  String searchNoResults(String query) {
    return 'Keine Treffer für „$query“';
  }

  @override
  String get searchQuick => 'Schnellzugriff';

  @override
  String get searchGroupAction => 'Aktionen';

  @override
  String get searchGroupTodo => 'Meine Aufgaben';

  @override
  String get searchGroupExam => 'Prüfungen';

  @override
  String get searchGroupHomework => 'Hausübungen';

  @override
  String get searchGroupMaterial => 'Unterlagen';

  @override
  String get searchGroupSubject => 'Fächer';

  @override
  String get searchGroupTeacher => 'Lehrkräfte';

  @override
  String get searchGroupRoom => 'Räume';

  @override
  String get searchGroupClass => 'Klassen';

  @override
  String get searchGroupMessage => 'Nachrichten';

  @override
  String get searchGroupNote => 'Notizen';

  @override
  String get searchGroupGrade => 'Noten';

  @override
  String get searchGroupSetting => 'Seiten & Einstellungen';

  @override
  String get searchActionPrint => 'Entschuldigung drucken';

  @override
  String get searchActionReport => 'Abwesenheit melden';

  @override
  String get searchKeywordsAppearance =>
      'design theme dunkel hell farbe akzent schrift dark mode';

  @override
  String get searchKeywordsTimetable =>
      'stundenplan raster anzeige doppelstunden legende';

  @override
  String get searchKeywordsNotifications =>
      'benachrichtigung erinnerung push ton';

  @override
  String get searchKeywordsData =>
      'cache export import backup löschen speicher';

  @override
  String get searchKeywordsGrades => 'noten schnitt rechner gewichtung';

  @override
  String get searchKeywordsAbsences =>
      'fehlstunden grenze frist entschuldigung';

  @override
  String get shortcutSearch => 'Suchen';

  @override
  String get homeCustomize => 'Startseite anpassen';

  @override
  String get homeCustomizeHint =>
      'Ziehe die Karten in deine Reihenfolge und blende aus, was du nicht brauchst.';

  @override
  String get homeCardNow => 'Jetzt & Nächste';

  @override
  String get homeCardDay => 'Heute';

  @override
  String get homeCardAbsences => 'Fehlstunden';

  @override
  String get homeCardDue => 'Heute fällig';

  @override
  String get homeCardNews => 'Heute an der Schule';

  @override
  String get homeCardExams => 'Nächste Prüfung';

  @override
  String get homeCardChanges => 'Änderungen';

  @override
  String get homeCardHomework => 'Hausübungen';

  @override
  String get homeCardHolidays => 'Ferien-Countdown';

  @override
  String get homeCardMessages => 'Ungelesene Nachrichten';

  @override
  String get timetableJumpToDate => 'Datum wählen';

  @override
  String get timetableShareImage => 'Woche als Bild teilen';

  @override
  String get timetableShareImageFailed =>
      'Das Bild konnte nicht erstellt werden.';

  @override
  String get shareLesson => 'Stunde teilen';

  @override
  String get shareExam => 'Prüfung teilen';

  @override
  String shareRoom(String room) {
    return 'Raum $room';
  }

  @override
  String get gradesCategoryAverages => 'Schnitt nach Kategorie';

  @override
  String get gradesExportCsv => 'Noten als CSV exportieren';

  @override
  String get absencesExportCsv => 'Fehlzeiten als CSV exportieren';

  @override
  String get settingsImportFromFile => 'Aus Datei importieren';

  @override
  String get settingsBackup => 'Sicherung (Noten, Planer, Notizen)';

  @override
  String get settingsBackupHint =>
      'Exportiert alles, was nur auf diesem Gerät liegt, als Datei.';

  @override
  String get settingsBackupExport => 'Sicherung exportieren';

  @override
  String get settingsBackupImport => 'Sicherung importieren';

  @override
  String get deviceSyncTitle => 'Geräte synchronisieren';

  @override
  String get deviceSyncHint =>
      'Gleicht Einstellungen, Startseite, Noten, Planer, Notizen und abgehakte Hausübungen zwischen deinen Geräten ab (über Firebase). Zugangsdaten zu WebUntis und Eduvidual bleiben auf dem Gerät.';

  @override
  String get deviceSyncSignIn => 'Anmelden';

  @override
  String get deviceSyncSignOut => 'Abmelden (Daten bleiben)';

  @override
  String get deviceSyncCreate => 'Konto erstellen';

  @override
  String get deviceSyncForgot => 'Passwort vergessen?';

  @override
  String get deviceSyncLoginHint =>
      'Auf allen Geräten mit derselben E-Mail anmelden. Neu hier? Passwort wählen (mind. 6 Zeichen) und „Konto erstellen“.';

  @override
  String get deviceSyncEmail => 'E-Mail';

  @override
  String get deviceSyncPassword => 'Passwort';

  @override
  String get deviceSyncRunning => 'Wird abgeglichen …';

  @override
  String get deviceSyncNever => 'Noch nicht abgeglichen';

  @override
  String deviceSyncLast(String time) {
    return 'Abgeglichen um $time';
  }

  @override
  String get deviceSyncResetSent => 'E-Mail zum Zurücksetzen verschickt.';

  @override
  String get deviceSyncErrorNetwork =>
      'Keine Verbindung, wird später abgeglichen.';

  @override
  String get deviceSyncErrorCredentials => 'E-Mail oder Passwort stimmt nicht.';

  @override
  String get deviceSyncErrorExists =>
      'Für diese E-Mail gibt es schon ein Konto: Anmelden.';

  @override
  String get deviceSyncErrorWeak =>
      'Das Passwort braucht mindestens 6 Zeichen.';

  @override
  String get deviceSyncErrorEmail => 'Ungültige E-Mail-Adresse.';

  @override
  String get deviceSyncErrorSignedOut => 'Abgemeldet, bitte neu anmelden.';

  @override
  String get deviceSyncErrorKeyring =>
      'Kein Schlüsselbund verfügbar, die Anmeldung kann nicht gespeichert werden.';

  @override
  String deviceSyncErrorOther(String code) {
    return 'Abgleich fehlgeschlagen ($code).';
  }

  @override
  String get settingsStartTabTasks => 'Planer';

  @override
  String get settingsStartTabMessages => 'Nachrichten';

  @override
  String get settingsStartTabFilter => 'Suche & Filter';

  @override
  String get csvGradesHeader =>
      'Datum;Fach;Kategorie;Titel;Einschätzung;Ergebnis;Status';

  @override
  String get csvAbsencesHeader =>
      'Datum;Von;Bis;Bis Datum;Stunden;Grund;Notiz;Entschuldigt';

  @override
  String get settingsPasteInstead => 'Text einfügen';

  @override
  String get settingsImportChoose => 'Datei wählen';

  @override
  String reminderBriefingTitle(String weekday, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Stunden',
      one: '1 Stunde',
    );
    return '$weekday: $_temp0';
  }

  @override
  String reminderBriefingAllCancelled(String weekday) {
    return '$weekday: Alle Stunden entfallen';
  }

  @override
  String reminderBriefingStart(String details) {
    return 'Beginn $details';
  }

  @override
  String reminderBriefingCancelled(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Entfälle',
      one: '1 Entfall',
    );
    return '$_temp0';
  }

  @override
  String reminderBriefingChanges(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen',
      one: '1 Änderung',
    );
    return '$_temp0';
  }

  @override
  String reminderBriefingHomework(String subjects) {
    return 'HÜ fällig: $subjects';
  }

  @override
  String reminderBriefingExam(String subjects) {
    return 'Prüfung: $subjects';
  }

  @override
  String reminderBriefingTodos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben fällig',
      one: '1 Aufgabe fällig',
    );
    return '$_temp0';
  }

  @override
  String reminderNextTitle(String subject, int minutes) {
    return '$subject in $minutes min';
  }

  @override
  String reminderLiveUntil(String time) {
    return 'bis $time';
  }

  @override
  String reminderLiveNext(String lesson) {
    return 'danach $lesson';
  }

  @override
  String reminderExamTomorrow(String subject) {
    return 'Morgen Prüfung: $subject';
  }

  @override
  String reminderExamInDays(String subject, int days) {
    return 'In $days Tagen Prüfung: $subject';
  }

  @override
  String reminderHomeworkTitle(String subjects) {
    return 'Morgen fällig: $subjects';
  }

  @override
  String reminderExcuseTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Entschuldigungen bis morgen abgeben',
      one: 'Entschuldigung bis morgen abgeben',
    );
    return '$_temp0';
  }

  @override
  String get reminderChannelBriefing => 'Morgen-Übersicht';

  @override
  String get reminderChannelLessons => 'Nächste Stunde';

  @override
  String get reminderChannelPlanner => 'Prüfungen, HÜ und Aufgaben';

  @override
  String get reminderChannelLive => 'Laufende Stunde';

  @override
  String get reminderChannelExcuse => 'Entschuldigungsfristen';

  @override
  String get settingsSectionReminders => 'Erinnerungen';

  @override
  String get settingsRemindersHint =>
      'Werden lokal auf diesem Gerät geplant und nach jedem Abgleich aktualisiert.';

  @override
  String get settingsRemindersLinuxHint =>
      'Unter Linux erscheinen Erinnerungen nur, solange Schulpult läuft.';

  @override
  String get settingsRemindBriefing => 'Morgen-Übersicht';

  @override
  String get settingsRemindBriefingHint =>
      'Stunden, erster Raum, Entfälle, HÜ und Prüfungen des Tages';

  @override
  String settingsRemindAt(String time) {
    return 'Um $time';
  }

  @override
  String get settingsRemindNextLesson => 'Vor jeder Stunde';

  @override
  String settingsRemindNextLessonHint(int minutes) {
    return '$minutes Minuten vorher, mit Raum';
  }

  @override
  String get settingsRemindExams => 'Vor Prüfungen';

  @override
  String settingsRemindExamDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days Tage vorher',
      one: 'Am Abend davor',
    );
    return '$_temp0';
  }

  @override
  String get settingsRemindHomework => 'HÜ am Vorabend';

  @override
  String get settingsRemindTodos => 'Eigene Aufgaben';

  @override
  String get settingsRemindTodosHint => 'Zur Erinnerungszeit der Aufgabe';

  @override
  String get settingsRemindExcuse => 'Entschuldigungsfrist';

  @override
  String get settingsRemindExcuseHint => 'Am Abend vor Fristende';

  @override
  String get settingsRemindEvening => 'Uhrzeit für Abend-Erinnerungen';

  @override
  String get settingsLiveLesson => 'Live-Stunde';

  @override
  String get settingsLiveLessonHint =>
      'Laufende Benachrichtigung mit Restzeit und nächster Stunde';

  @override
  String get settingsRemindTest => 'Test-Erinnerung senden';

  @override
  String get settingsRemindTestBody =>
      'So sehen Erinnerungen von Schulpult aus.';

  @override
  String settingsRemindPlanned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Erinnerungen geplant',
      one: '1 Erinnerung geplant',
      zero: 'Keine Erinnerung geplant',
    );
    return '$_temp0';
  }

  @override
  String settingsRemindDaysShort(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days Tage',
      one: '1 Tag',
    );
    return '$_temp0';
  }

  @override
  String get qrLoginButton => 'Mit QR-Code anmelden';

  @override
  String get qrLoginTitle => 'Anmelden mit QR-Code';

  @override
  String get qrLoginHint =>
      'Funktioniert auch bei Schulen mit Microsoft- oder Schul-Login. Öffne WebUntis im Browser: Profil → Freigaben → Datenzugang → „Anzeigen“.';

  @override
  String get qrLoginScan => 'Halte die Kamera auf den QR-Code';

  @override
  String get qrLoginNoCamera =>
      'Kamera nicht verfügbar – füge stattdessen den Link ein.';

  @override
  String get qrLoginPaste => 'Link einfügen (untis://setschool…)';

  @override
  String get qrLoginPasteButton => 'Aus Zwischenablage';

  @override
  String get qrLoginInvalid => 'Das ist kein gültiger WebUntis-Zugangscode.';

  @override
  String qrLoginFound(String user, String school) {
    return '$user bei $school';
  }

  @override
  String get qrLoginSubmit => 'Anmelden';

  @override
  String get qrLoginSecretBadge => 'Angemeldet per QR-Code';

  @override
  String get lockReason =>
      'Entsperre Schulpult, um deinen Stundenplan zu sehen';

  @override
  String get lockTitle => 'Schulpult ist gesperrt';

  @override
  String get lockHint =>
      'Mit Fingerabdruck, Gesicht oder Geräte-PIN entsperren.';

  @override
  String get lockFailed => 'Nicht entsperrt. Versuch es noch einmal.';

  @override
  String get lockUnlock => 'Entsperren';

  @override
  String get accentIndigo => 'Indigo';

  @override
  String get accentBlue => 'Blau';

  @override
  String get accentTeal => 'Türkis';

  @override
  String get accentGreen => 'Grün';

  @override
  String get accentOrange => 'Orange';

  @override
  String get accentPink => 'Pink';

  @override
  String get accentSystem => 'Systemfarbe';

  @override
  String get accentSystemHint =>
      'Passt sich deinem Hintergrundbild bzw. der Systemakzentfarbe an.';

  @override
  String get accentCustom => 'Eigene Farbe';

  @override
  String get accentHue => 'Farbton';

  @override
  String get settingsAmoled => 'Reines Schwarz';

  @override
  String get settingsAmoledHint =>
      'Dunkles Design mit schwarzem Hintergrund, spart Akku bei OLED-Displays.';

  @override
  String get settingsReduceMotion => 'Bewegung reduzieren';

  @override
  String get settingsReduceMotionHint =>
      'Schaltet Animationen und Seitenübergänge ab.';

  @override
  String get settingsHaptics => 'Haptisches Feedback';

  @override
  String get settingsHapticsHint =>
      'Kurze Vibration beim Abhaken und Umschalten.';

  @override
  String get settingsSectionSecurity => 'Sicherheit';

  @override
  String get settingsAppLock => 'App-Sperre';

  @override
  String get settingsAppLockHint =>
      'Beim Öffnen Fingerabdruck, Gesicht oder Geräte-PIN abfragen.';

  @override
  String get settingsAppLockUnavailable =>
      'Richte zuerst eine Bildschirmsperre auf diesem Gerät ein.';

  @override
  String get settingsAppLockAfter => 'Sperren nach';

  @override
  String get settingsAppLockImmediately => 'Sofort';

  @override
  String settingsAppLockMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get settingsAppLockConfirm =>
      'Bestätige, um die App-Sperre einzuschalten';

  @override
  String get commonOfflineRetry =>
      'Offline. Tippen, um es erneut zu versuchen.';

  @override
  String get offlineStaleHint =>
      'Du warst länger offline – Daten könnten veraltet sein.';

  @override
  String get offlineSyncNow => 'Jetzt synchronisieren';

  @override
  String widgetMinutesLeft(int minutes) {
    return 'noch $minutes min';
  }

  @override
  String get widgetNowLabel => 'Jetzt';

  @override
  String get widgetThenLabel => 'Danach';

  @override
  String get widgetFreeNow => 'Gerade frei';

  @override
  String get widgetAgendaTitle => 'Prüfungen & HÜ';

  @override
  String get widgetAgendaExams => 'Prüfungen';

  @override
  String get widgetAgendaHomework => 'Hausübungen';

  @override
  String get widgetAgendaNoExams => 'Keine Prüfungen in Sicht';

  @override
  String get widgetAgendaNoHomework => 'Alles erledigt';

  @override
  String get shortcutTimetable => 'Stundenplan';

  @override
  String get shortcutNewTask => 'Neue Aufgabe';

  @override
  String get shortcutPrintExcuse => 'Entschuldigung drucken';

  @override
  String get menuGo => 'Gehe zu';

  @override
  String get menuWindow => 'Fenster';

  @override
  String get menuSearch => 'Suchen …';

  @override
  String get menuSettings => 'Einstellungen …';

  @override
  String get menuRefresh => 'Aktualisieren';

  @override
  String get errorKeychain =>
      'Kein Schlüsselbund gefunden. Installiere z. B. gnome-keyring oder KWallet und starte Schulpult neu, damit deine Anmeldung sicher gespeichert werden kann.';

  @override
  String reminderBriefingEduvidual(String names) {
    return 'Eduvidual: $names';
  }

  @override
  String reminderEduvidualTitle(String name) {
    return 'Morgen fällig: $name';
  }

  @override
  String reminderEduvidualSoonTitle(String name) {
    return 'In 2 Stunden fällig: $name';
  }

  @override
  String eduvidualDueAt(String date) {
    return 'fällig $date';
  }

  @override
  String get eduvidualTitle => 'Eduvidual';

  @override
  String get eduvidualConnect => 'Mit Eduvidual verbinden';

  @override
  String get eduvidualConnectHint =>
      'Abgaben, Fristen, Kurse und Bewertungen aus Eduvidual direkt in Schulpult, mit Erinnerungen und offline verfügbar. Dein Passwort bleibt verschlüsselt im Schlüsselbund des Geräts, damit du dich nie erneut anmelden musst.';

  @override
  String get eduvidualUsername => 'Benutzername oder E-Mail';

  @override
  String get eduvidualPassword => 'Eduvidual-Passwort';

  @override
  String get eduvidualSsoHint =>
      'Das klappt nur mit einem eigenen Eduvidual-Passwort. Meldest du dich ausschließlich über das Bildungsportal an, folgt die Anmeldung im Browser in einem späteren Update.';

  @override
  String eduvidualConnected(String name) {
    return 'Verbunden als $name';
  }

  @override
  String get eduvidualNotConnected => 'Nicht verbunden';

  @override
  String get eduvidualDisconnect => 'Trennen';

  @override
  String get eduvidualDisconnectConfirm =>
      'Eduvidual trennen? Die gespeicherten Eduvidual-Daten werden gelöscht, deine Häkchen bleiben.';

  @override
  String get eduvidualReconnect => 'Neu verbinden';

  @override
  String get eduvidualSyncNow => 'Jetzt abgleichen';

  @override
  String eduvidualLastSync(String time) {
    return 'Zuletzt abgeglichen $time';
  }

  @override
  String get eduvidualNeverSynced => 'Noch nicht abgeglichen';

  @override
  String get eduvidualErrorAuth =>
      'Eduvidual hat die Anmeldung abgelehnt. Bitte neu verbinden.';

  @override
  String get eduvidualErrorUnavailable =>
      'Eduvidual erlaubt für dieses Konto keinen App-Zugriff.';

  @override
  String get eduvidualErrorMaintenance =>
      'Eduvidual wird gerade gewartet. Versuch es später noch einmal.';

  @override
  String get eduvidualErrorNetwork =>
      'Keine Verbindung zu Eduvidual. Es werden gespeicherte Daten angezeigt.';

  @override
  String get eduvidualStateOpen => 'Offen';

  @override
  String get eduvidualStateDraft => 'Entwurf';

  @override
  String get eduvidualStateSubmitted => 'Abgegeben';

  @override
  String get eduvidualStateReopened => 'Überarbeiten';

  @override
  String eduvidualGrade(String grade) {
    return 'Bewertung: $grade';
  }

  @override
  String get eduvidualFeedback => 'Feedback';

  @override
  String get eduvidualNoDeadline => 'Ohne Frist';

  @override
  String eduvidualCutoff(String date) {
    return 'Letzte Abgabe $date';
  }

  @override
  String get eduvidualOpen => 'In Eduvidual öffnen';

  @override
  String get eduvidualOtherDeadlines => 'Weitere Fristen';

  @override
  String get examsEduvidualQuizzes => 'Tests auf Eduvidual';

  @override
  String get homeworkConnectEduvidual => 'Eduvidual-Abgaben auch hier zeigen';

  @override
  String get eduvidualCourses => 'Kurse';

  @override
  String get eduvidualCoursesEmpty => 'Keine laufenden Kurse';

  @override
  String eduvidualCourseProgress(int percent) {
    return '$percent % erledigt';
  }

  @override
  String get eduvidualCourseEmpty =>
      'Dieser Kurs hat keine sichtbaren Inhalte.';

  @override
  String get eduvidualDoneHint =>
      'Erledigt ist die Aufgabe erst, wenn deine Abgabe auf Eduvidual eingereicht ist.';

  @override
  String get homeCardEduvidual => 'Eduvidual-Abgaben';

  @override
  String get eduvidualDocsTitle => 'Unterlagen-Ordner';

  @override
  String get eduvidualDocsHint =>
      'Lädt die Dateien aller Kurse in einen Ordner, sortiert nach Schuljahr, Kurs und Abschnitt (etwa 2026-27 › DBI › 01 Woche 1). Seiten, Texte und Links werden als .md gespeichert. Läuft bei offener App höchstens alle 3 Stunden nach einem Abgleich, löscht nie etwas.';

  @override
  String get eduvidualDocsChoose => 'Ordner wählen';

  @override
  String get eduvidualDocsNone => 'Kein Ordner gewählt';

  @override
  String get eduvidualDocsSyncNow => 'Unterlagen jetzt laden';

  @override
  String get eduvidualDocsRemove => 'Nicht mehr synchronisieren';

  @override
  String get eduvidualDocsOpen => 'Ordner öffnen';

  @override
  String get filesNoApp =>
      'Keine App auf diesem Gerät kann diese Datei öffnen.';

  @override
  String get materialsConnectTitle => 'Unterlagen aus Eduvidual';

  @override
  String get materialsConnectHint =>
      'Verbinde Eduvidual, dann findest du hier die Dateien und Links deiner Kurse – nach Fach sortiert.';

  @override
  String get materialsEmpty => 'Noch keine Unterlagen';

  @override
  String get materialsEmptyHint =>
      'Schulpult holt die Kursinhalte beim nächsten Abgleich.';

  @override
  String materialsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Unterlagen',
      one: '1 Unterlage',
      zero: 'Keine Unterlagen',
    );
    return '$_temp0';
  }

  @override
  String materialsNewCount(int count) {
    return '$count neu';
  }

  @override
  String get materialsNew => 'neu';

  @override
  String get materialsOtherCourses => 'Weitere Kurse';

  @override
  String get materialsAllSubjects => 'Alle Fächer';

  @override
  String get materialsNone => 'In diesem Kurs liegen keine Dateien oder Links.';

  @override
  String get materialsOffline => 'Offline nicht verfügbar';

  @override
  String get materialsSaved => 'Auf dem Gerät gespeichert';

  @override
  String get materialsLargeTitle => 'Große Datei';

  @override
  String materialsLargeBody(String size) {
    return 'Diese Datei ist $size groß. Trotzdem laden?';
  }

  @override
  String get materialsDownload => 'Laden';

  @override
  String materialsAll(int count) {
    return 'Alle Unterlagen ($count)';
  }

  @override
  String get materialsStorage => 'Geladene Unterlagen';

  @override
  String get materialsStorageEmpty => 'Noch keine Dateien auf diesem Gerät';

  @override
  String get materialsStorageClear => 'Leeren';

  @override
  String eduvidualDocsResult(int files, int notes, int unchanged) {
    return '$files Dateien und $notes Notizen neu, $unchanged aktuell';
  }

  @override
  String eduvidualDocsFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dateien konnten nicht geladen werden',
      one: '1 Datei konnte nicht geladen werden',
    );
    return '$_temp0';
  }

  @override
  String eduvidualDocsSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dateien übersprungen (zu groß)',
      one: '1 Datei übersprungen (zu groß)',
    );
    return '$_temp0';
  }

  @override
  String get eduvidualDocsLimit => 'Größenlimit pro Datei';

  @override
  String get eduvidualDocsLimitNone => 'Ohne';

  @override
  String get eduvidualDocsChooseAgain => 'Ordner neu wählen';

  @override
  String get eduvidualDocsNoAccess =>
      'Schulpult darf diesen Ordner nicht mehr verwenden.';

  @override
  String get eduvidualDocsNotWritable =>
      'In diesen Ordner kann Schulpult nicht schreiben. Cloud-Ordner wie Drive gehen oft nicht, ein Ordner im internen Speicher schon.';

  @override
  String get eduvidualDocsNeedsDesktop =>
      'Abgleich nur am Monitor oder auf dem Chromebook bzw. Googlebook.';

  @override
  String get eduvidualDocsInternal => 'Interner Speicher';

  @override
  String get eduvidualDocsPicked => 'Über Android gewählter Ordner';

  @override
  String get eduvidualDocsOfferTitle =>
      'Unterlagen als Ordner synchronisieren?';

  @override
  String get eduvidualDocsOfferDefault =>
      'Schulpult legt die Dateien deiner Kurse unter Dokumente › Schulpult ab, sortiert nach Schuljahr, Kurs und Abschnitt, und hält den Ordner aktuell.';

  @override
  String get eduvidualDocsOfferPick =>
      'Schulpult legt die Dateien deiner Kurse in einen Ordner deiner Wahl, sortiert nach Schuljahr, Kurs und Abschnitt, und hält ihn aktuell.';

  @override
  String get eduvidualDocsOfferSetUp => 'Einrichten';

  @override
  String get eduvidualDocsOfferOther => 'Anderen Ordner wählen';

  @override
  String get eduvidualDocsOfferLater => 'Nicht jetzt';

  @override
  String get trayOpen => 'Öffnen';

  @override
  String get trayQuit => 'Beenden';

  @override
  String get trayHint =>
      'Schulpult läuft im Infobereich weiter. Beenden kannst du es über das Symbol dort.';

  @override
  String get trayAutostart => 'Mit Windows starten';

  @override
  String get settingsAutostartHint =>
      'Startet nach der Anmeldung unsichtbar im Infobereich, damit Erinnerungen und Abgleich laufen.';

  @override
  String get updateHintWindowsAuto =>
      'Schulpult lädt das Update, installiert es und startet neu.';

  @override
  String get updateDownloading => 'Update wird geladen';

  @override
  String get updateRestarting =>
      'Schulpult wird aktualisiert und startet gleich neu.';

  @override
  String get absencesColDate => 'Datum';

  @override
  String get absencesColLessons => 'Stunden';

  @override
  String get absencesColTime => 'Zeit';

  @override
  String get absencesColReason => 'Grund';

  @override
  String get absencesColStatus => 'Status';

  @override
  String get eduvidualNotifications => 'Mitteilungen';

  @override
  String get eduvidualNotificationsEmpty => 'Keine Mitteilungen';

  @override
  String get eduvidualUpcoming => 'Termine';

  @override
  String get eduvidualUpcomingEmpty => 'Keine anstehenden Termine';

  @override
  String get eduvidualShowAll => 'Alle';

  @override
  String get eduvidualTabContent => 'Inhalt';

  @override
  String get eduvidualTabForums => 'Foren';

  @override
  String get eduvidualTabGrades => 'Noten';

  @override
  String get eduvidualForumsEmpty => 'Dieser Kurs hat keine Foren.';

  @override
  String get eduvidualDiscussionsEmpty => 'Noch keine Beiträge';

  @override
  String get eduvidualPinned => 'Angeheftet';

  @override
  String get eduvidualGradesEmpty => 'Noch keine Bewertungen';

  @override
  String get eduvidualGradeTotal => 'Kursgesamt';

  @override
  String get eduvidualQuizOpen => 'Test im Browser öffnen';

  @override
  String get eduvidualQuizAttempts => 'Deine Versuche';

  @override
  String get eduvidualQuizNoAttempts => 'Noch kein Versuch';

  @override
  String get eduvidualQuizInProgress => 'Läuft noch';

  @override
  String get eduvidualNotFound =>
      'Nicht gefunden. Offline ist es vielleicht noch nicht geladen.';

  @override
  String eduvidualReplies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Antworten',
      one: '1 Antwort',
    );
    return '$_temp0';
  }

  @override
  String eduvidualQuizAttempt(int number) {
    return 'Versuch $number';
  }

  @override
  String eduvidualQuizTimeLimit(int minutes) {
    return 'Zeitlimit $minutes min';
  }

  @override
  String eduvidualQuizAllowed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Versuche erlaubt',
      one: '1 Versuch erlaubt',
    );
    return '$_temp0';
  }

  @override
  String eduvidualQuizCloses(String date) {
    return 'Schließt $date';
  }

  @override
  String eduvidualQuizPoints(String points) {
    return '$points Punkte';
  }

  @override
  String get eduvidualSubmissionEdit => 'Abgabe bearbeiten';

  @override
  String get eduvidualSubmissionText => 'Online-Text';

  @override
  String get eduvidualSubmissionFiles => 'Dateien';

  @override
  String get eduvidualAddFile => 'Datei hinzufügen';

  @override
  String get eduvidualSaveDraft => 'Als Entwurf speichern';

  @override
  String get eduvidualHandIn => 'Abgeben';

  @override
  String get eduvidualHandInConfirmTitle => 'Wirklich abgeben?';

  @override
  String get eduvidualHandInConfirm =>
      'Deine Abgabe geht an die Lehrkraft. Danach kannst du sie meist nicht mehr ändern.';

  @override
  String get eduvidualStatement =>
      'Ich bestätige, dass diese Abgabe meine eigene Arbeit ist.';

  @override
  String get eduvidualSubmissionLocked =>
      'Diese Abgabe kann gerade nicht geändert werden.';

  @override
  String get eduvidualSaved => 'Gespeichert';

  @override
  String get eduvidualHandedIn => 'Abgegeben';

  @override
  String get eduvidualOfflineDraft =>
      'Zum Speichern in Eduvidual brauchst du Internet. Dein Text bleibt bis dahin auf dem Gerät.';

  @override
  String get eduvidualReply => 'Antworten';

  @override
  String get eduvidualSend => 'Senden';

  @override
  String get eduvidualNewDiscussion => 'Neues Thema';

  @override
  String get eduvidualSubject => 'Betreff';

  @override
  String get eduvidualMessage => 'Nachricht';

  @override
  String eduvidualUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count neue Mitteilungen',
      one: '1 neue Mitteilung',
      zero: 'Keine neuen Mitteilungen',
    );
    return '$_temp0';
  }

  @override
  String get eduvidualOverviewHint => 'Kurse, Foren und Noten';
}
