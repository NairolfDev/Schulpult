import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
  ];

  /// No description provided for @appName.
  ///
  /// In de, this message translates to:
  /// **'Schulpult'**
  String get appName;

  /// No description provided for @appTagline.
  ///
  /// In de, this message translates to:
  /// **'Dein Stundenplan. Klar, schnell, überall.'**
  String get appTagline;

  /// No description provided for @commonCancel.
  ///
  /// In de, this message translates to:
  /// **'Abbrechen'**
  String get commonCancel;

  /// No description provided for @commonSave.
  ///
  /// In de, this message translates to:
  /// **'Speichern'**
  String get commonSave;

  /// No description provided for @commonDelete.
  ///
  /// In de, this message translates to:
  /// **'Löschen'**
  String get commonDelete;

  /// No description provided for @commonClose.
  ///
  /// In de, this message translates to:
  /// **'Schließen'**
  String get commonClose;

  /// No description provided for @commonBack.
  ///
  /// In de, this message translates to:
  /// **'Zurück'**
  String get commonBack;

  /// No description provided for @commonNext.
  ///
  /// In de, this message translates to:
  /// **'Weiter'**
  String get commonNext;

  /// No description provided for @commonDone.
  ///
  /// In de, this message translates to:
  /// **'Fertig'**
  String get commonDone;

  /// No description provided for @commonRetry.
  ///
  /// In de, this message translates to:
  /// **'Erneut versuchen'**
  String get commonRetry;

  /// No description provided for @commonEdit.
  ///
  /// In de, this message translates to:
  /// **'Bearbeiten'**
  String get commonEdit;

  /// No description provided for @commonAdd.
  ///
  /// In de, this message translates to:
  /// **'Hinzufügen'**
  String get commonAdd;

  /// No description provided for @commonReset.
  ///
  /// In de, this message translates to:
  /// **'Zurücksetzen'**
  String get commonReset;

  /// No description provided for @commonSkip.
  ///
  /// In de, this message translates to:
  /// **'Überspringen'**
  String get commonSkip;

  /// No description provided for @commonDetails.
  ///
  /// In de, this message translates to:
  /// **'Details'**
  String get commonDetails;

  /// No description provided for @commonShare.
  ///
  /// In de, this message translates to:
  /// **'Teilen'**
  String get commonShare;

  /// No description provided for @commonToday.
  ///
  /// In de, this message translates to:
  /// **'Heute'**
  String get commonToday;

  /// No description provided for @commonTomorrow.
  ///
  /// In de, this message translates to:
  /// **'Morgen'**
  String get commonTomorrow;

  /// No description provided for @commonYesterday.
  ///
  /// In de, this message translates to:
  /// **'Gestern'**
  String get commonYesterday;

  /// No description provided for @commonNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt'**
  String get commonNow;

  /// No description provided for @commonNone.
  ///
  /// In de, this message translates to:
  /// **'Keine'**
  String get commonNone;

  /// No description provided for @commonUnknown.
  ///
  /// In de, this message translates to:
  /// **'Unbekannt'**
  String get commonUnknown;

  /// No description provided for @commonAutomatic.
  ///
  /// In de, this message translates to:
  /// **'Automatisch'**
  String get commonAutomatic;

  /// No description provided for @commonOn.
  ///
  /// In de, this message translates to:
  /// **'An'**
  String get commonOn;

  /// No description provided for @commonOff.
  ///
  /// In de, this message translates to:
  /// **'Aus'**
  String get commonOff;

  /// No description provided for @commonSearch.
  ///
  /// In de, this message translates to:
  /// **'Suchen'**
  String get commonSearch;

  /// No description provided for @commonLoading.
  ///
  /// In de, this message translates to:
  /// **'Lädt …'**
  String get commonLoading;

  /// No description provided for @commonOffline.
  ///
  /// In de, this message translates to:
  /// **'Offline'**
  String get commonOffline;

  /// No description provided for @commonMore.
  ///
  /// In de, this message translates to:
  /// **'Mehr'**
  String get commonMore;

  /// No description provided for @commonOk.
  ///
  /// In de, this message translates to:
  /// **'OK'**
  String get commonOk;

  /// No description provided for @commonYes.
  ///
  /// In de, this message translates to:
  /// **'Ja'**
  String get commonYes;

  /// No description provided for @commonNo.
  ///
  /// In de, this message translates to:
  /// **'Nein'**
  String get commonNo;

  /// No description provided for @commonMinutes.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Minute} other{{count} Minuten}}'**
  String commonMinutes(int count);

  /// No description provided for @commonMinutesShort.
  ///
  /// In de, this message translates to:
  /// **'{count} min'**
  String commonMinutesShort(int count);

  /// No description provided for @commonHours.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Stunde} other{{count} Stunden}}'**
  String commonHours(int count);

  /// No description provided for @commonDays.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Tag} other{{count} Tage}}'**
  String commonDays(int count);

  /// No description provided for @commonInDays.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{heute} =1{morgen} other{in {count} Tagen}}'**
  String commonInDays(int count);

  /// No description provided for @commonDaysAgo.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{heute} =1{gestern} other{vor {count} Tagen}}'**
  String commonDaysAgo(int count);

  /// No description provided for @commonLastSynced.
  ///
  /// In de, this message translates to:
  /// **'Aktualisiert {time}'**
  String commonLastSynced(String time);

  /// No description provided for @commonNeverSynced.
  ///
  /// In de, this message translates to:
  /// **'Noch nicht synchronisiert'**
  String get commonNeverSynced;

  /// No description provided for @commonPeriodRange.
  ///
  /// In de, this message translates to:
  /// **'{from}.–{to}. Stunde'**
  String commonPeriodRange(int from, int to);

  /// No description provided for @commonPeriodSingle.
  ///
  /// In de, this message translates to:
  /// **'{number}. Stunde'**
  String commonPeriodSingle(int number);

  /// No description provided for @navHome.
  ///
  /// In de, this message translates to:
  /// **'Start'**
  String get navHome;

  /// No description provided for @navTimetable.
  ///
  /// In de, this message translates to:
  /// **'Plan'**
  String get navTimetable;

  /// No description provided for @navGrades.
  ///
  /// In de, this message translates to:
  /// **'Noten'**
  String get navGrades;

  /// No description provided for @navAbsences.
  ///
  /// In de, this message translates to:
  /// **'Fehlzeiten'**
  String get navAbsences;

  /// No description provided for @navMore.
  ///
  /// In de, this message translates to:
  /// **'Mehr'**
  String get navMore;

  /// No description provided for @navFilter.
  ///
  /// In de, this message translates to:
  /// **'Suche & Räume'**
  String get navFilter;

  /// No description provided for @navTasks.
  ///
  /// In de, this message translates to:
  /// **'Aufgaben'**
  String get navTasks;

  /// No description provided for @navMessages.
  ///
  /// In de, this message translates to:
  /// **'Nachrichten'**
  String get navMessages;

  /// No description provided for @navSettings.
  ///
  /// In de, this message translates to:
  /// **'Einstellungen'**
  String get navSettings;

  /// No description provided for @errorAuth.
  ///
  /// In de, this message translates to:
  /// **'Anmeldung fehlgeschlagen. Bitte Benutzername und Passwort prüfen.'**
  String get errorAuth;

  /// No description provided for @errorNetwork.
  ///
  /// In de, this message translates to:
  /// **'Keine Verbindung zu WebUntis. Es werden gespeicherte Daten angezeigt.'**
  String get errorNetwork;

  /// No description provided for @errorNetworkShort.
  ///
  /// In de, this message translates to:
  /// **'Keine Verbindung'**
  String get errorNetworkShort;

  /// No description provided for @errorServer.
  ///
  /// In de, this message translates to:
  /// **'WebUntis hat einen Fehler gemeldet.'**
  String get errorServer;

  /// No description provided for @errorGeneric.
  ///
  /// In de, this message translates to:
  /// **'Etwas ist schiefgelaufen.'**
  String get errorGeneric;

  /// No description provided for @issueForbidden.
  ///
  /// In de, this message translates to:
  /// **'Deine Schule gibt diese Daten für Schüler:innen nicht frei.'**
  String get issueForbidden;

  /// No description provided for @issueUnavailable.
  ///
  /// In de, this message translates to:
  /// **'Dieser Bereich wird von deinem WebUntis-Server nicht angeboten.'**
  String get issueUnavailable;

  /// No description provided for @issueOffline.
  ///
  /// In de, this message translates to:
  /// **'Offline – zuletzt gespeicherte Daten.'**
  String get issueOffline;

  /// No description provided for @issueFailed.
  ///
  /// In de, this message translates to:
  /// **'Konnte nicht geladen werden.'**
  String get issueFailed;

  /// No description provided for @statusCancelled.
  ///
  /// In de, this message translates to:
  /// **'Entfall'**
  String get statusCancelled;

  /// No description provided for @statusSubstitution.
  ///
  /// In de, this message translates to:
  /// **'Vertretung'**
  String get statusSubstitution;

  /// No description provided for @statusRoomChange.
  ///
  /// In de, this message translates to:
  /// **'Raumänderung'**
  String get statusRoomChange;

  /// No description provided for @statusExam.
  ///
  /// In de, this message translates to:
  /// **'Prüfung'**
  String get statusExam;

  /// No description provided for @statusSpecial.
  ///
  /// In de, this message translates to:
  /// **'Sonderstunde'**
  String get statusSpecial;

  /// No description provided for @statusAdditional.
  ///
  /// In de, this message translates to:
  /// **'Zusatzstunde'**
  String get statusAdditional;

  /// No description provided for @statusCurrent.
  ///
  /// In de, this message translates to:
  /// **'Läuft gerade'**
  String get statusCurrent;

  /// No description provided for @statusPast.
  ///
  /// In de, this message translates to:
  /// **'Vorbei'**
  String get statusPast;

  /// No description provided for @statusRegular.
  ///
  /// In de, this message translates to:
  /// **'Regulär'**
  String get statusRegular;

  /// No description provided for @statusHomework.
  ///
  /// In de, this message translates to:
  /// **'Hausübung'**
  String get statusHomework;

  /// No description provided for @statusInfo.
  ///
  /// In de, this message translates to:
  /// **'Info'**
  String get statusInfo;

  /// No description provided for @timeJustNow.
  ///
  /// In de, this message translates to:
  /// **'gerade eben'**
  String get timeJustNow;

  /// No description provided for @timeMinutesAgo.
  ///
  /// In de, this message translates to:
  /// **'vor {count} min'**
  String timeMinutesAgo(int count);

  /// No description provided for @weekLabel.
  ///
  /// In de, this message translates to:
  /// **'KW {week}'**
  String weekLabel(int week);

  /// No description provided for @timetableTitle.
  ///
  /// In de, this message translates to:
  /// **'Stundenplan'**
  String get timetableTitle;

  /// No description provided for @timetableViewWeek.
  ///
  /// In de, this message translates to:
  /// **'Woche'**
  String get timetableViewWeek;

  /// No description provided for @timetableViewDay.
  ///
  /// In de, this message translates to:
  /// **'Tag'**
  String get timetableViewDay;

  /// No description provided for @timetablePrevWeek.
  ///
  /// In de, this message translates to:
  /// **'Vorherige Woche'**
  String get timetablePrevWeek;

  /// No description provided for @timetableNextWeek.
  ///
  /// In de, this message translates to:
  /// **'Nächste Woche'**
  String get timetableNextWeek;

  /// No description provided for @timetablePrevDay.
  ///
  /// In de, this message translates to:
  /// **'Vorheriger Tag'**
  String get timetablePrevDay;

  /// No description provided for @timetableNextDay.
  ///
  /// In de, this message translates to:
  /// **'Nächster Tag'**
  String get timetableNextDay;

  /// No description provided for @timetableToCurrentWeek.
  ///
  /// In de, this message translates to:
  /// **'Zur aktuellen Woche'**
  String get timetableToCurrentWeek;

  /// No description provided for @timetableEmptyWeek.
  ///
  /// In de, this message translates to:
  /// **'Keine Stunden in dieser Woche'**
  String get timetableEmptyWeek;

  /// No description provided for @timetableEmptyWeekHint.
  ///
  /// In de, this message translates to:
  /// **'Vielleicht Ferien? Wische zur nächsten Woche.'**
  String get timetableEmptyWeekHint;

  /// No description provided for @timetableNotStored.
  ///
  /// In de, this message translates to:
  /// **'Offline nicht gespeichert'**
  String get timetableNotStored;

  /// No description provided for @timetableNotStoredHint.
  ///
  /// In de, this message translates to:
  /// **'Diese Woche wurde noch nie geladen. Mit Internet holt Schulpult sie – und die nächsten vier Wochen gleich mit.'**
  String get timetableNotStoredHint;

  /// No description provided for @timetableEmptyDay.
  ///
  /// In de, this message translates to:
  /// **'Keine Stunden an diesem Tag'**
  String get timetableEmptyDay;

  /// No description provided for @timetableFreePeriod.
  ///
  /// In de, this message translates to:
  /// **'Freistunde'**
  String get timetableFreePeriod;

  /// No description provided for @timetableBreak.
  ///
  /// In de, this message translates to:
  /// **'Pause · {minutes} min'**
  String timetableBreak(int minutes);

  /// No description provided for @timetableNextWeekHint.
  ///
  /// In de, this message translates to:
  /// **'Wochenende – du siehst schon die nächste Woche.'**
  String get timetableNextWeekHint;

  /// No description provided for @timetableRefresh.
  ///
  /// In de, this message translates to:
  /// **'Aktualisieren'**
  String get timetableRefresh;

  /// No description provided for @timetableExport.
  ///
  /// In de, this message translates to:
  /// **'Kalender-Export (.ics)'**
  String get timetableExport;

  /// No description provided for @legendTitle.
  ///
  /// In de, this message translates to:
  /// **'Legende'**
  String get legendTitle;

  /// No description provided for @legendShow.
  ///
  /// In de, this message translates to:
  /// **'Legende anzeigen'**
  String get legendShow;

  /// No description provided for @legendStatusSection.
  ///
  /// In de, this message translates to:
  /// **'Status'**
  String get legendStatusSection;

  /// No description provided for @legendSubjectsSection.
  ///
  /// In de, this message translates to:
  /// **'Fächer diese Woche'**
  String get legendSubjectsSection;

  /// No description provided for @legendCurrent.
  ///
  /// In de, this message translates to:
  /// **'Aktuelle Stunde'**
  String get legendCurrent;

  /// No description provided for @legendPast.
  ///
  /// In de, this message translates to:
  /// **'Bereits vorbei'**
  String get legendPast;

  /// No description provided for @legendHomework.
  ///
  /// In de, this message translates to:
  /// **'Hausübung fällig'**
  String get legendHomework;

  /// No description provided for @legendMerged.
  ///
  /// In de, this message translates to:
  /// **'Doppelstunde (verbunden)'**
  String get legendMerged;

  /// No description provided for @legendNowLine.
  ///
  /// In de, this message translates to:
  /// **'Aktuelle Uhrzeit'**
  String get legendNowLine;

  /// No description provided for @detailsTeacher.
  ///
  /// In de, this message translates to:
  /// **'Lehrkraft'**
  String get detailsTeacher;

  /// No description provided for @detailsRoom.
  ///
  /// In de, this message translates to:
  /// **'Raum'**
  String get detailsRoom;

  /// No description provided for @detailsClass.
  ///
  /// In de, this message translates to:
  /// **'Klasse'**
  String get detailsClass;

  /// No description provided for @detailsGroup.
  ///
  /// In de, this message translates to:
  /// **'Gruppe'**
  String get detailsGroup;

  /// No description provided for @detailsInfo.
  ///
  /// In de, this message translates to:
  /// **'Info'**
  String get detailsInfo;

  /// No description provided for @detailsLessonText.
  ///
  /// In de, this message translates to:
  /// **'Lehrstoff'**
  String get detailsLessonText;

  /// No description provided for @detailsSubstText.
  ///
  /// In de, this message translates to:
  /// **'Vertretungstext'**
  String get detailsSubstText;

  /// No description provided for @detailsInsteadOf.
  ///
  /// In de, this message translates to:
  /// **'statt {name}'**
  String detailsInsteadOf(String name);

  /// No description provided for @detailsExams.
  ///
  /// In de, this message translates to:
  /// **'Prüfungen'**
  String get detailsExams;

  /// No description provided for @detailsHomework.
  ///
  /// In de, this message translates to:
  /// **'Hausübungen'**
  String get detailsHomework;

  /// No description provided for @detailsTeacherPlan.
  ///
  /// In de, this message translates to:
  /// **'Plan dieser Lehrkraft'**
  String get detailsTeacherPlan;

  /// No description provided for @detailsRoomPlan.
  ///
  /// In de, this message translates to:
  /// **'Plan dieses Raums'**
  String get detailsRoomPlan;

  /// No description provided for @detailsClassPlan.
  ///
  /// In de, this message translates to:
  /// **'Plan dieser Klasse'**
  String get detailsClassPlan;

  /// No description provided for @detailsFreeRooms.
  ///
  /// In de, this message translates to:
  /// **'Freie Räume jetzt'**
  String get detailsFreeRooms;

  /// No description provided for @detailsDuration.
  ///
  /// In de, this message translates to:
  /// **'{minutes} min'**
  String detailsDuration(int minutes);

  /// No description provided for @detailsRemaining.
  ///
  /// In de, this message translates to:
  /// **'noch {minutes} min'**
  String detailsRemaining(int minutes);

  /// No description provided for @detailsStartsIn.
  ///
  /// In de, this message translates to:
  /// **'beginnt in {minutes} min'**
  String detailsStartsIn(int minutes);

  /// No description provided for @shortcutsTitle.
  ///
  /// In de, this message translates to:
  /// **'Tastenkürzel'**
  String get shortcutsTitle;

  /// No description provided for @shortcutPrevNext.
  ///
  /// In de, this message translates to:
  /// **'Woche/Tag zurück/vor'**
  String get shortcutPrevNext;

  /// No description provided for @shortcutToday.
  ///
  /// In de, this message translates to:
  /// **'Zu heute springen'**
  String get shortcutToday;

  /// No description provided for @shortcutRefresh.
  ///
  /// In de, this message translates to:
  /// **'Aktualisieren'**
  String get shortcutRefresh;

  /// No description provided for @shortcutTabs.
  ///
  /// In de, this message translates to:
  /// **'Bereiche wechseln'**
  String get shortcutTabs;

  /// No description provided for @shortcutHelp.
  ///
  /// In de, this message translates to:
  /// **'Diese Übersicht'**
  String get shortcutHelp;

  /// No description provided for @shortcutViewToggle.
  ///
  /// In de, this message translates to:
  /// **'Woche/Tag umschalten'**
  String get shortcutViewToggle;

  /// No description provided for @shortcutPrint.
  ///
  /// In de, this message translates to:
  /// **'Entschuldigung drucken'**
  String get shortcutPrint;

  /// No description provided for @exportTitle.
  ///
  /// In de, this message translates to:
  /// **'Kalender exportieren'**
  String get exportTitle;

  /// No description provided for @exportHint.
  ///
  /// In de, this message translates to:
  /// **'Erstellt eine .ics-Datei für Google Kalender, Outlook & Co.'**
  String get exportHint;

  /// No description provided for @exportThisWeek.
  ///
  /// In de, this message translates to:
  /// **'Angezeigte Woche'**
  String get exportThisWeek;

  /// No description provided for @exportFourWeeks.
  ///
  /// In de, this message translates to:
  /// **'Nächste 4 Wochen'**
  String get exportFourWeeks;

  /// No description provided for @exportExamsOnly.
  ///
  /// In de, this message translates to:
  /// **'Nur Prüfungen'**
  String get exportExamsOnly;

  /// No description provided for @exportIncludeExams.
  ///
  /// In de, this message translates to:
  /// **'Prüfungen einschließen'**
  String get exportIncludeExams;

  /// No description provided for @exportSkipCancelled.
  ///
  /// In de, this message translates to:
  /// **'Entfallene Stunden weglassen'**
  String get exportSkipCancelled;

  /// No description provided for @exportButton.
  ///
  /// In de, this message translates to:
  /// **'Exportieren & teilen'**
  String get exportButton;

  /// No description provided for @exportFailed.
  ///
  /// In de, this message translates to:
  /// **'Export fehlgeschlagen.'**
  String get exportFailed;

  /// No description provided for @welcomeTitle.
  ///
  /// In de, this message translates to:
  /// **'Willkommen bei Schulpult'**
  String get welcomeTitle;

  /// No description provided for @welcomeSubtitle.
  ///
  /// In de, this message translates to:
  /// **'Der schnelle, schöne Stundenplan für WebUntis.'**
  String get welcomeSubtitle;

  /// No description provided for @welcomeFeature1.
  ///
  /// In de, this message translates to:
  /// **'Stundenplan mit Änderungen auf einen Blick'**
  String get welcomeFeature1;

  /// No description provided for @welcomeFeature2.
  ///
  /// In de, this message translates to:
  /// **'Fehlstunden, Entschuldigungen & Noten im Griff'**
  String get welcomeFeature2;

  /// No description provided for @welcomeFeature3.
  ///
  /// In de, this message translates to:
  /// **'Mehrere Schulen & Profile'**
  String get welcomeFeature3;

  /// No description provided for @welcomeLanguage.
  ///
  /// In de, this message translates to:
  /// **'Sprache'**
  String get welcomeLanguage;

  /// No description provided for @welcomeChooseSchool.
  ///
  /// In de, this message translates to:
  /// **'Schule auswählen'**
  String get welcomeChooseSchool;

  /// No description provided for @welcomePrivacy.
  ///
  /// In de, this message translates to:
  /// **'Deine Zugangsdaten bleiben verschlüsselt auf diesem Gerät.'**
  String get welcomePrivacy;

  /// No description provided for @languageSystem.
  ///
  /// In de, this message translates to:
  /// **'Systemsprache'**
  String get languageSystem;

  /// Short label for the system language option in narrow toggles
  ///
  /// In de, this message translates to:
  /// **'System'**
  String get languageSystemShort;

  /// No description provided for @languageGerman.
  ///
  /// In de, this message translates to:
  /// **'Deutsch'**
  String get languageGerman;

  /// No description provided for @languageEnglish.
  ///
  /// In de, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @schoolSearchTitle.
  ///
  /// In de, this message translates to:
  /// **'Schule suchen'**
  String get schoolSearchTitle;

  /// No description provided for @schoolSearchHint.
  ///
  /// In de, this message translates to:
  /// **'Name, Ort oder Kürzel der Schule'**
  String get schoolSearchHint;

  /// No description provided for @schoolSearchMinChars.
  ///
  /// In de, this message translates to:
  /// **'Mindestens 3 Zeichen eingeben'**
  String get schoolSearchMinChars;

  /// No description provided for @schoolSearchTooMany.
  ///
  /// In de, this message translates to:
  /// **'Zu viele Treffer – bitte genauer suchen.'**
  String get schoolSearchTooMany;

  /// No description provided for @schoolSearchNoResults.
  ///
  /// In de, this message translates to:
  /// **'Keine Schule gefunden'**
  String get schoolSearchNoResults;

  /// No description provided for @schoolSearchUnavailable.
  ///
  /// In de, this message translates to:
  /// **'Die Schulsuche ist gerade nicht erreichbar.'**
  String get schoolSearchUnavailable;

  /// No description provided for @schoolSearchManual.
  ///
  /// In de, this message translates to:
  /// **'Schule nicht gefunden? Manuell eingeben'**
  String get schoolSearchManual;

  /// No description provided for @schoolSearchManualTitle.
  ///
  /// In de, this message translates to:
  /// **'Manuelle Eingabe'**
  String get schoolSearchManualTitle;

  /// No description provided for @loginTitle.
  ///
  /// In de, this message translates to:
  /// **'Anmelden'**
  String get loginTitle;

  /// No description provided for @loginReauthTitle.
  ///
  /// In de, this message translates to:
  /// **'Bitte erneut anmelden'**
  String get loginReauthTitle;

  /// No description provided for @loginReauthHint.
  ///
  /// In de, this message translates to:
  /// **'Dein Passwort ist auf diesem Gerät nicht (mehr) gespeichert.'**
  String get loginReauthHint;

  /// No description provided for @loginSchool.
  ///
  /// In de, this message translates to:
  /// **'Schule'**
  String get loginSchool;

  /// No description provided for @loginChangeSchool.
  ///
  /// In de, this message translates to:
  /// **'Ändern'**
  String get loginChangeSchool;

  /// No description provided for @loginUsername.
  ///
  /// In de, this message translates to:
  /// **'Benutzername'**
  String get loginUsername;

  /// No description provided for @loginPassword.
  ///
  /// In de, this message translates to:
  /// **'Passwort'**
  String get loginPassword;

  /// No description provided for @loginShowPassword.
  ///
  /// In de, this message translates to:
  /// **'Passwort anzeigen'**
  String get loginShowPassword;

  /// No description provided for @loginHidePassword.
  ///
  /// In de, this message translates to:
  /// **'Passwort verbergen'**
  String get loginHidePassword;

  /// No description provided for @loginSubmit.
  ///
  /// In de, this message translates to:
  /// **'Anmelden'**
  String get loginSubmit;

  /// No description provided for @loginAdvanced.
  ///
  /// In de, this message translates to:
  /// **'Erweitert'**
  String get loginAdvanced;

  /// No description provided for @loginServer.
  ///
  /// In de, this message translates to:
  /// **'Server'**
  String get loginServer;

  /// No description provided for @loginServerHint.
  ///
  /// In de, this message translates to:
  /// **'z. B. schule.webuntis.com'**
  String get loginServerHint;

  /// No description provided for @loginSchoolName.
  ///
  /// In de, this message translates to:
  /// **'Schul-Kürzel (Login-Name)'**
  String get loginSchoolName;

  /// No description provided for @loginProxy.
  ///
  /// In de, this message translates to:
  /// **'CORS-Proxy (nur Web)'**
  String get loginProxy;

  /// No description provided for @loginProxyHint.
  ///
  /// In de, this message translates to:
  /// **'Wird später über Firebase bereitgestellt'**
  String get loginProxyHint;

  /// No description provided for @loginRequired.
  ///
  /// In de, this message translates to:
  /// **'Pflichtfeld'**
  String get loginRequired;

  /// No description provided for @loginOtherProfile.
  ///
  /// In de, this message translates to:
  /// **'Anderes Profil wählen'**
  String get loginOtherProfile;

  /// No description provided for @loginRemoveProfile.
  ///
  /// In de, this message translates to:
  /// **'Profil entfernen'**
  String get loginRemoveProfile;

  /// No description provided for @loginWebHint.
  ///
  /// In de, this message translates to:
  /// **'Im Browser blockiert WebUntis direkte Anfragen (CORS). Nutze die Android-App oder einen Proxy.'**
  String get loginWebHint;

  /// No description provided for @profilesTitle.
  ///
  /// In de, this message translates to:
  /// **'Welche Schule?'**
  String get profilesTitle;

  /// No description provided for @profilesSubtitle.
  ///
  /// In de, this message translates to:
  /// **'Wähle dein Profil für diese Sitzung.'**
  String get profilesSubtitle;

  /// No description provided for @profilesAdd.
  ///
  /// In de, this message translates to:
  /// **'Schule hinzufügen'**
  String get profilesAdd;

  /// No description provided for @profilesManage.
  ///
  /// In de, this message translates to:
  /// **'Profile verwalten'**
  String get profilesManage;

  /// No description provided for @profilesSwitch.
  ///
  /// In de, this message translates to:
  /// **'Profil wechseln'**
  String get profilesSwitch;

  /// No description provided for @profilesLastUsed.
  ///
  /// In de, this message translates to:
  /// **'Zuletzt: {date}'**
  String profilesLastUsed(String date);

  /// No description provided for @profilesRemoveConfirm.
  ///
  /// In de, this message translates to:
  /// **'Profil „{name}“ mit allen gespeicherten Daten und Noten entfernen?'**
  String profilesRemoveConfirm(String name);

  /// No description provided for @profilesActive.
  ///
  /// In de, this message translates to:
  /// **'Aktiv'**
  String get profilesActive;

  /// No description provided for @profilesSignOut.
  ///
  /// In de, this message translates to:
  /// **'Abmelden'**
  String get profilesSignOut;

  /// No description provided for @splashLoading.
  ///
  /// In de, this message translates to:
  /// **'Schulpult startet …'**
  String get splashLoading;

  /// No description provided for @homeGreetingMorning.
  ///
  /// In de, this message translates to:
  /// **'Guten Morgen, {name}'**
  String homeGreetingMorning(String name);

  /// No description provided for @homeGreetingDay.
  ///
  /// In de, this message translates to:
  /// **'Hallo, {name}'**
  String homeGreetingDay(String name);

  /// No description provided for @homeGreetingEvening.
  ///
  /// In de, this message translates to:
  /// **'Guten Abend, {name}'**
  String homeGreetingEvening(String name);

  /// No description provided for @homeNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt'**
  String get homeNow;

  /// No description provided for @homeNext.
  ///
  /// In de, this message translates to:
  /// **'Danach'**
  String get homeNext;

  /// No description provided for @homeUpNext.
  ///
  /// In de, this message translates to:
  /// **'Als Nächstes'**
  String get homeUpNext;

  /// No description provided for @homeRemaining.
  ///
  /// In de, this message translates to:
  /// **'noch {minutes} min'**
  String homeRemaining(int minutes);

  /// No description provided for @homeStartsIn.
  ///
  /// In de, this message translates to:
  /// **'in {minutes} min'**
  String homeStartsIn(int minutes);

  /// No description provided for @homeBreak.
  ///
  /// In de, this message translates to:
  /// **'Pause'**
  String get homeBreak;

  /// No description provided for @homeBreakUntil.
  ///
  /// In de, this message translates to:
  /// **'Pause bis {time}'**
  String homeBreakUntil(String time);

  /// No description provided for @homeBeforeSchool.
  ///
  /// In de, this message translates to:
  /// **'Gleich geht\'s los'**
  String get homeBeforeSchool;

  /// No description provided for @homeSchoolOver.
  ///
  /// In de, this message translates to:
  /// **'Schulschluss'**
  String get homeSchoolOver;

  /// No description provided for @homeSchoolOverHint.
  ///
  /// In de, this message translates to:
  /// **'Für heute hast du es geschafft.'**
  String get homeSchoolOverHint;

  /// No description provided for @homeNoSchoolToday.
  ///
  /// In de, this message translates to:
  /// **'Heute kein Unterricht'**
  String get homeNoSchoolToday;

  /// No description provided for @homeNextSchoolDay.
  ///
  /// In de, this message translates to:
  /// **'Nächster Schultag: {day}'**
  String homeNextSchoolDay(String day);

  /// No description provided for @homeToday.
  ///
  /// In de, this message translates to:
  /// **'Heute'**
  String get homeToday;

  /// No description provided for @homeTodayCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{Keine Stunden} =1{1 Stunde} other{{count} Stunden}}'**
  String homeTodayCount(int count);

  /// No description provided for @homeChanges.
  ///
  /// In de, this message translates to:
  /// **'Änderungen'**
  String get homeChanges;

  /// No description provided for @homeChangesEmpty.
  ///
  /// In de, this message translates to:
  /// **'Keine Änderungen in den nächsten Tagen'**
  String get homeChangesEmpty;

  /// No description provided for @homeChangesCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Änderung} other{{count} Änderungen}}'**
  String homeChangesCount(int count);

  /// No description provided for @homeNextExam.
  ///
  /// In de, this message translates to:
  /// **'Nächste Prüfung'**
  String get homeNextExam;

  /// No description provided for @homeNoExams.
  ///
  /// In de, this message translates to:
  /// **'Keine Prüfungen eingetragen'**
  String get homeNoExams;

  /// No description provided for @homeExamIn.
  ///
  /// In de, this message translates to:
  /// **'{days, plural, =0{Heute!} =1{Morgen} other{in {days} Tagen}}'**
  String homeExamIn(int days);

  /// No description provided for @homeMoreExams.
  ///
  /// In de, this message translates to:
  /// **'+{count} weitere'**
  String homeMoreExams(int count);

  /// No description provided for @homeHomework.
  ///
  /// In de, this message translates to:
  /// **'Hausübungen'**
  String get homeHomework;

  /// No description provided for @homeHomeworkEmpty.
  ///
  /// In de, this message translates to:
  /// **'Nichts fällig'**
  String get homeHomeworkEmpty;

  /// No description provided for @homeMessages.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 ungelesene Nachricht} other{{count} ungelesene Nachrichten}}'**
  String homeMessages(int count);

  /// No description provided for @homeGradePrompts.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Frage zu deinen Prüfungen} other{{count} Fragen zu deinen Prüfungen}}'**
  String homeGradePrompts(int count);

  /// No description provided for @homeGradePromptsAction.
  ///
  /// In de, this message translates to:
  /// **'Jetzt beantworten'**
  String get homeGradePromptsAction;

  /// No description provided for @homeWatchTitle.
  ///
  /// In de, this message translates to:
  /// **'Schulpult gibt es auch für deine Uhr'**
  String get homeWatchTitle;

  /// No description provided for @homeWatchText.
  ///
  /// In de, this message translates to:
  /// **'Stundenplan, nächste Stunde und Raum direkt am Handgelenk.'**
  String get homeWatchText;

  /// No description provided for @homeWatchInstall.
  ///
  /// In de, this message translates to:
  /// **'Auf der Uhr installieren'**
  String get homeWatchInstall;

  /// No description provided for @homeWatchOpened.
  ///
  /// In de, this message translates to:
  /// **'Schau auf deine Uhr: dort ist der Play Store offen.'**
  String get homeWatchOpened;

  /// No description provided for @homeOpenTimetable.
  ///
  /// In de, this message translates to:
  /// **'Zum Stundenplan'**
  String get homeOpenTimetable;

  /// No description provided for @homeSynced.
  ///
  /// In de, this message translates to:
  /// **'Stand {time}'**
  String homeSynced(String time);

  /// No description provided for @absencesUnexcusedTitle.
  ///
  /// In de, this message translates to:
  /// **'Unentschuldigt'**
  String get absencesUnexcusedTitle;

  /// No description provided for @absencesHoursOf.
  ///
  /// In de, this message translates to:
  /// **'{hours} / {limit} Std.'**
  String absencesHoursOf(int hours, int limit);

  /// No description provided for @absencesLevelNone.
  ///
  /// In de, this message translates to:
  /// **'Alles entschuldigt – super!'**
  String get absencesLevelNone;

  /// No description provided for @absencesLevelLow.
  ///
  /// In de, this message translates to:
  /// **'Noch im grünen Bereich.'**
  String get absencesLevelLow;

  /// No description provided for @absencesLevelElevated.
  ///
  /// In de, this message translates to:
  /// **'Behalte das im Auge und entschuldige bald.'**
  String get absencesLevelElevated;

  /// No description provided for @absencesLevelHigh.
  ///
  /// In de, this message translates to:
  /// **'Achtung: nur noch {left} Stunden bis zur Grenze! Bitte jetzt entschuldigen.'**
  String absencesLevelHigh(int left);

  /// No description provided for @absencesLevelCritical.
  ///
  /// In de, this message translates to:
  /// **'{limit} unentschuldigte Stunden erreicht! Entschuldige SOFORT – sonst droht die Abmeldung vom Schulbesuch.'**
  String absencesLevelCritical(int limit);

  /// No description provided for @absencesExcuseNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt entschuldigen'**
  String get absencesExcuseNow;

  /// No description provided for @absencesOpenEntries.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{keine offenen Einträge} =1{1 offener Eintrag} other{{count} offene Einträge}}'**
  String absencesOpenEntries(int count);

  /// No description provided for @gradesTitle.
  ///
  /// In de, this message translates to:
  /// **'Noten'**
  String get gradesTitle;

  /// No description provided for @gradesTabOverview.
  ///
  /// In de, this message translates to:
  /// **'Übersicht'**
  String get gradesTabOverview;

  /// No description provided for @gradesTabEntries.
  ///
  /// In de, this message translates to:
  /// **'Einträge'**
  String get gradesTabEntries;

  /// No description provided for @gradesTabStats.
  ///
  /// In de, this message translates to:
  /// **'Statistik'**
  String get gradesTabStats;

  /// No description provided for @gradesOverall.
  ///
  /// In de, this message translates to:
  /// **'Gesamtschnitt'**
  String get gradesOverall;

  /// No description provided for @gradesNoGrades.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Noten'**
  String get gradesNoGrades;

  /// No description provided for @gradesNoGradesHint.
  ///
  /// In de, this message translates to:
  /// **'Nach jeder Prüfung fragt Schulpult, wie es gelaufen ist. Du kannst auch selbst Noten eintragen.'**
  String get gradesNoGradesHint;

  /// No description provided for @gradesAdd.
  ///
  /// In de, this message translates to:
  /// **'Note eintragen'**
  String get gradesAdd;

  /// No description provided for @gradesEdit.
  ///
  /// In de, this message translates to:
  /// **'Eintrag bearbeiten'**
  String get gradesEdit;

  /// No description provided for @gradesSubject.
  ///
  /// In de, this message translates to:
  /// **'Fach'**
  String get gradesSubject;

  /// No description provided for @gradesCategory.
  ///
  /// In de, this message translates to:
  /// **'Kategorie'**
  String get gradesCategory;

  /// No description provided for @gradesTitleField.
  ///
  /// In de, this message translates to:
  /// **'Bezeichnung'**
  String get gradesTitleField;

  /// No description provided for @gradesDate.
  ///
  /// In de, this message translates to:
  /// **'Datum'**
  String get gradesDate;

  /// No description provided for @gradesGrade.
  ///
  /// In de, this message translates to:
  /// **'Note'**
  String get gradesGrade;

  /// No description provided for @gradesPercent.
  ///
  /// In de, this message translates to:
  /// **'Prozent'**
  String get gradesPercent;

  /// No description provided for @gradesEstimate.
  ///
  /// In de, this message translates to:
  /// **'Deine Einschätzung'**
  String get gradesEstimate;

  /// No description provided for @gradesResult.
  ///
  /// In de, this message translates to:
  /// **'Ergebnis'**
  String get gradesResult;

  /// No description provided for @gradesGradeOrPercent.
  ///
  /// In de, this message translates to:
  /// **'Note und/oder Prozent'**
  String get gradesGradeOrPercent;

  /// No description provided for @gradesPercentMeans.
  ///
  /// In de, this message translates to:
  /// **'entspricht Note {grade}'**
  String gradesPercentMeans(String grade);

  /// No description provided for @gradesNeedValue.
  ///
  /// In de, this message translates to:
  /// **'Gib eine Note oder Prozent an.'**
  String get gradesNeedValue;

  /// No description provided for @gradesCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{keine Noten} =1{1 Note} other{{count} Noten}}'**
  String gradesCount(int count);

  /// No description provided for @gradesPendingCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 offen} other{{count} offen}}'**
  String gradesPendingCount(int count);

  /// No description provided for @gradesSourceWebUntis.
  ///
  /// In de, this message translates to:
  /// **'aus WebUntis'**
  String get gradesSourceWebUntis;

  /// No description provided for @gradesSourceExam.
  ///
  /// In de, this message translates to:
  /// **'Prüfung'**
  String get gradesSourceExam;

  /// No description provided for @gradesSourceManual.
  ///
  /// In de, this message translates to:
  /// **'manuell'**
  String get gradesSourceManual;

  /// No description provided for @gradesStatusAwaitingEstimate.
  ///
  /// In de, this message translates to:
  /// **'Einschätzung offen'**
  String get gradesStatusAwaitingEstimate;

  /// No description provided for @gradesStatusAwaitingResult.
  ///
  /// In de, this message translates to:
  /// **'Ergebnis offen'**
  String get gradesStatusAwaitingResult;

  /// No description provided for @gradesStatusDone.
  ///
  /// In de, this message translates to:
  /// **'Fertig'**
  String get gradesStatusDone;

  /// No description provided for @gradesStatusSkipped.
  ///
  /// In de, this message translates to:
  /// **'Nicht bewertet'**
  String get gradesStatusSkipped;

  /// No description provided for @gradesCategorySchoolwork.
  ///
  /// In de, this message translates to:
  /// **'Schularbeit'**
  String get gradesCategorySchoolwork;

  /// No description provided for @gradesCategoryTest.
  ///
  /// In de, this message translates to:
  /// **'Test'**
  String get gradesCategoryTest;

  /// No description provided for @gradesCategoryOral.
  ///
  /// In de, this message translates to:
  /// **'Mündlich'**
  String get gradesCategoryOral;

  /// No description provided for @gradesCategoryParticipation.
  ///
  /// In de, this message translates to:
  /// **'Mitarbeit'**
  String get gradesCategoryParticipation;

  /// No description provided for @gradesCategoryHomework.
  ///
  /// In de, this message translates to:
  /// **'Hausübung'**
  String get gradesCategoryHomework;

  /// No description provided for @gradesCategoryProject.
  ///
  /// In de, this message translates to:
  /// **'Projekt'**
  String get gradesCategoryProject;

  /// No description provided for @gradesCategoryOther.
  ///
  /// In de, this message translates to:
  /// **'Sonstiges'**
  String get gradesCategoryOther;

  /// No description provided for @gradesWeights.
  ///
  /// In de, this message translates to:
  /// **'Gewichtung'**
  String get gradesWeights;

  /// No description provided for @gradesWeightsHint.
  ///
  /// In de, this message translates to:
  /// **'Wie stark zählt jede Kategorie in diesem Fach?'**
  String get gradesWeightsHint;

  /// No description provided for @gradesWeightsDefault.
  ///
  /// In de, this message translates to:
  /// **'Standard-Gewichtung'**
  String get gradesWeightsDefault;

  /// No description provided for @gradesWeightsReset.
  ///
  /// In de, this message translates to:
  /// **'Auf Standard zurücksetzen'**
  String get gradesWeightsReset;

  /// No description provided for @gradesWhatDoINeed.
  ///
  /// In de, this message translates to:
  /// **'Was brauche ich?'**
  String get gradesWhatDoINeed;

  /// No description provided for @gradesTarget.
  ///
  /// In de, this message translates to:
  /// **'Zielnote'**
  String get gradesTarget;

  /// No description provided for @gradesNextIn.
  ///
  /// In de, this message translates to:
  /// **'Nächste Leistung'**
  String get gradesNextIn;

  /// No description provided for @gradesNeedResult.
  ///
  /// In de, this message translates to:
  /// **'Du brauchst mindestens eine {grade} (≈ {percent} %).'**
  String gradesNeedResult(String grade, String percent);

  /// No description provided for @gradesNeedSafe.
  ///
  /// In de, this message translates to:
  /// **'Das Ziel ist sicher – selbst mit einer 5.'**
  String get gradesNeedSafe;

  /// No description provided for @gradesNeedUnreachable.
  ///
  /// In de, this message translates to:
  /// **'Mit einer Leistung nicht mehr erreichbar – selbst eine 1 reicht nicht.'**
  String get gradesNeedUnreachable;

  /// No description provided for @gradesNeedNoData.
  ///
  /// In de, this message translates to:
  /// **'Trage zuerst Noten in diesem Fach ein.'**
  String get gradesNeedNoData;

  /// No description provided for @gradesByCategory.
  ///
  /// In de, this message translates to:
  /// **'Nach Kategorie'**
  String get gradesByCategory;

  /// No description provided for @gradesEntriesIn.
  ///
  /// In de, this message translates to:
  /// **'Einträge in {subject}'**
  String gradesEntriesIn(String subject);

  /// No description provided for @gradesDeleteConfirm.
  ///
  /// In de, this message translates to:
  /// **'Diesen Eintrag löschen?'**
  String get gradesDeleteConfirm;

  /// No description provided for @gradesUntisImported.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Note aus WebUntis übernommen} other{{count} Noten aus WebUntis übernommen}}'**
  String gradesUntisImported(int count);

  /// No description provided for @gradesKey.
  ///
  /// In de, this message translates to:
  /// **'Notenschlüssel'**
  String get gradesKey;

  /// No description provided for @gradesKeyHint.
  ///
  /// In de, this message translates to:
  /// **'Mindestprozent für jede Note'**
  String get gradesKeyHint;

  /// No description provided for @gradesKeyFrom.
  ///
  /// In de, this message translates to:
  /// **'Note {grade} ab'**
  String gradesKeyFrom(int grade);

  /// No description provided for @gradesStatsAccuracy.
  ///
  /// In de, this message translates to:
  /// **'Treffsicherheit'**
  String get gradesStatsAccuracy;

  /// No description provided for @gradesStatsAccuracyHint.
  ///
  /// In de, this message translates to:
  /// **'Wie nah deine Einschätzung am echten Ergebnis liegt'**
  String get gradesStatsAccuracyHint;

  /// No description provided for @gradesStatsHitRate.
  ///
  /// In de, this message translates to:
  /// **'Treffer (± 0,5)'**
  String get gradesStatsHitRate;

  /// No description provided for @gradesStatsMeanError.
  ///
  /// In de, this message translates to:
  /// **'Ø Abweichung'**
  String get gradesStatsMeanError;

  /// No description provided for @gradesStatsPessimistic.
  ///
  /// In de, this message translates to:
  /// **'Du schätzt dich im Schnitt um {value} Noten zu schlecht ein.'**
  String gradesStatsPessimistic(String value);

  /// No description provided for @gradesStatsOptimistic.
  ///
  /// In de, this message translates to:
  /// **'Du schätzt dich im Schnitt um {value} Noten zu gut ein.'**
  String gradesStatsOptimistic(String value);

  /// No description provided for @gradesStatsSpotOn.
  ///
  /// In de, this message translates to:
  /// **'Deine Einschätzungen sind im Schnitt genau richtig.'**
  String get gradesStatsSpotOn;

  /// No description provided for @gradesStatsEmpty.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Statistik'**
  String get gradesStatsEmpty;

  /// No description provided for @gradesStatsEmptyHint.
  ///
  /// In de, this message translates to:
  /// **'Sobald du Prüfungen eingeschätzt und das Ergebnis erhalten hast, siehst du hier, wie gut du dich einschätzt.'**
  String get gradesStatsEmptyHint;

  /// No description provided for @gradesStatsScatter.
  ///
  /// In de, this message translates to:
  /// **'Einschätzung vs. Ergebnis'**
  String get gradesStatsScatter;

  /// No description provided for @gradesStatsScatterHint.
  ///
  /// In de, this message translates to:
  /// **'Punkte auf der Linie = perfekt eingeschätzt'**
  String get gradesStatsScatterHint;

  /// No description provided for @gradesStatsTrend.
  ///
  /// In de, this message translates to:
  /// **'Notenverlauf'**
  String get gradesStatsTrend;

  /// No description provided for @gradesStatsPerSubject.
  ///
  /// In de, this message translates to:
  /// **'Genauigkeit pro Fach'**
  String get gradesStatsPerSubject;

  /// No description provided for @gradesStatsPairs.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{aus 1 Prüfung} other{aus {count} Prüfungen}}'**
  String gradesStatsPairs(int count);

  /// No description provided for @gradesAxisEstimate.
  ///
  /// In de, this message translates to:
  /// **'Einschätzung'**
  String get gradesAxisEstimate;

  /// No description provided for @gradesAxisResult.
  ///
  /// In de, this message translates to:
  /// **'Ergebnis'**
  String get gradesAxisResult;

  /// No description provided for @promptEstimateTitle.
  ///
  /// In de, this message translates to:
  /// **'Wie ist es gelaufen?'**
  String get promptEstimateTitle;

  /// No description provided for @promptEstimateQuestion.
  ///
  /// In de, this message translates to:
  /// **'Wie schätzt du „{title}“ ein?'**
  String promptEstimateQuestion(String title);

  /// No description provided for @promptResultTitle.
  ///
  /// In de, this message translates to:
  /// **'Schon zurück?'**
  String get promptResultTitle;

  /// No description provided for @promptResultQuestion.
  ///
  /// In de, this message translates to:
  /// **'Hast du „{title}“ schon zurückbekommen? Wie war es wirklich?'**
  String promptResultQuestion(String title);

  /// No description provided for @promptYourEstimate.
  ///
  /// In de, this message translates to:
  /// **'Deine Einschätzung: {value}'**
  String promptYourEstimate(String value);

  /// No description provided for @promptNotYet.
  ///
  /// In de, this message translates to:
  /// **'Noch nicht'**
  String get promptNotYet;

  /// No description provided for @promptDontTrack.
  ///
  /// In de, this message translates to:
  /// **'Nicht bewerten'**
  String get promptDontTrack;

  /// No description provided for @promptLater.
  ///
  /// In de, this message translates to:
  /// **'Später'**
  String get promptLater;

  /// No description provided for @promptProgress.
  ///
  /// In de, this message translates to:
  /// **'{current} von {total}'**
  String promptProgress(int current, int total);

  /// No description provided for @promptAllDone.
  ///
  /// In de, this message translates to:
  /// **'Danke! Alles eingetragen.'**
  String get promptAllDone;

  /// No description provided for @promptCompare.
  ///
  /// In de, this message translates to:
  /// **'Geschätzt {estimate} · Echt {actual}'**
  String promptCompare(String estimate, String actual);

  /// No description provided for @gradesStatsDeviation.
  ///
  /// In de, this message translates to:
  /// **'Wie weit lagst du daneben?'**
  String get gradesStatsDeviation;

  /// No description provided for @gradesStatsDeviationHint.
  ///
  /// In de, this message translates to:
  /// **'Einschätzung minus Ergebnis, in Noten'**
  String get gradesStatsDeviationHint;

  /// No description provided for @gradesStatsTooOptimistic.
  ///
  /// In de, this message translates to:
  /// **'← zu optimistisch'**
  String get gradesStatsTooOptimistic;

  /// No description provided for @gradesStatsTooPessimistic.
  ///
  /// In de, this message translates to:
  /// **'zu pessimistisch →'**
  String get gradesStatsTooPessimistic;

  /// No description provided for @gradesStatsExams.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Prüfung} other{{count} Prüfungen}}'**
  String gradesStatsExams(int count);

  /// No description provided for @gradesStatsRecent.
  ///
  /// In de, this message translates to:
  /// **'Letzte Vergleiche'**
  String get gradesStatsRecent;

  /// No description provided for @gradesStatsAvgOff.
  ///
  /// In de, this message translates to:
  /// **'Ø {value} daneben'**
  String gradesStatsAvgOff(String value);

  /// No description provided for @gradesSubjectAverage.
  ///
  /// In de, this message translates to:
  /// **'Schnitt'**
  String get gradesSubjectAverage;

  /// No description provided for @gradesWeightPercent.
  ///
  /// In de, this message translates to:
  /// **'{value} %'**
  String gradesWeightPercent(int value);

  /// No description provided for @gradesEstimateOptional.
  ///
  /// In de, this message translates to:
  /// **'Einschätzung (optional)'**
  String get gradesEstimateOptional;

  /// No description provided for @gradesInvalidKey.
  ///
  /// In de, this message translates to:
  /// **'Die Grenzen müssen absteigend sein (Note 1 am höchsten).'**
  String get gradesInvalidKey;

  /// No description provided for @widgetNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt: {subject} · noch {minutes} min'**
  String widgetNow(String subject, int minutes);

  /// No description provided for @widgetNext.
  ///
  /// In de, this message translates to:
  /// **'Als Nächstes: {subject} in {minutes} min'**
  String widgetNext(String subject, int minutes);

  /// No description provided for @widgetSchoolOver.
  ///
  /// In de, this message translates to:
  /// **'Unterricht für heute vorbei'**
  String get widgetSchoolOver;

  /// No description provided for @widgetNoLessons.
  ///
  /// In de, this message translates to:
  /// **'Heute kein Unterricht'**
  String get widgetNoLessons;

  /// No description provided for @widgetNextDay.
  ///
  /// In de, this message translates to:
  /// **'Nächster Schultag: {day}'**
  String widgetNextDay(String day);

  /// No description provided for @widgetCancelled.
  ///
  /// In de, this message translates to:
  /// **'entfällt'**
  String get widgetCancelled;

  /// No description provided for @widgetSubstitution.
  ///
  /// In de, this message translates to:
  /// **'Vertretung'**
  String get widgetSubstitution;

  /// No description provided for @widgetExam.
  ///
  /// In de, this message translates to:
  /// **'Prüfung'**
  String get widgetExam;

  /// No description provided for @widgetWeekTitle.
  ///
  /// In de, this message translates to:
  /// **'Wochenplan'**
  String get widgetWeekTitle;

  /// No description provided for @widgetAbsencesTitle.
  ///
  /// In de, this message translates to:
  /// **'Fehlstunden'**
  String get widgetAbsencesTitle;

  /// No description provided for @widgetAbsenceUnit.
  ///
  /// In de, this message translates to:
  /// **'unentschuldigt · Grenze {limit}'**
  String widgetAbsenceUnit(int limit);

  /// No description provided for @widgetQuickPrint.
  ///
  /// In de, this message translates to:
  /// **'Entschuldigung drucken'**
  String get widgetQuickPrint;

  /// No description provided for @notifyChannelName.
  ///
  /// In de, this message translates to:
  /// **'Stundenplan-Änderungen'**
  String get notifyChannelName;

  /// No description provided for @notifyChannelDescription.
  ///
  /// In de, this message translates to:
  /// **'Entfall, Vertretung, Raumänderung und neue Prüfungen'**
  String get notifyChannelDescription;

  /// No description provided for @notifyTitle.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{Stundenplan-Änderung} other{{count} Stundenplan-Änderungen}}'**
  String notifyTitle(int count);

  /// No description provided for @notifyCancelled.
  ///
  /// In de, this message translates to:
  /// **'{subject} entfällt ({day}, {time})'**
  String notifyCancelled(String subject, String day, String time);

  /// No description provided for @notifySubstitution.
  ///
  /// In de, this message translates to:
  /// **'Vertretung in {subject} ({day}, {time})'**
  String notifySubstitution(String subject, String day, String time);

  /// No description provided for @notifyRoomChange.
  ///
  /// In de, this message translates to:
  /// **'{subject}: Raum {room} ({day}, {time})'**
  String notifyRoomChange(String subject, String room, String day, String time);

  /// No description provided for @notifyNewExam.
  ///
  /// In de, this message translates to:
  /// **'Neue Prüfung: {subject} am {day}'**
  String notifyNewExam(String subject, String day);

  /// No description provided for @notifyMore.
  ///
  /// In de, this message translates to:
  /// **'+{count} weitere'**
  String notifyMore(int count);

  /// No description provided for @absencesTitle.
  ///
  /// In de, this message translates to:
  /// **'Fehlzeiten'**
  String get absencesTitle;

  /// No description provided for @absencesExcused.
  ///
  /// In de, this message translates to:
  /// **'Entschuldigt'**
  String get absencesExcused;

  /// No description provided for @absencesHoursUnit.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Std.} other{{count} Std.}}'**
  String absencesHoursUnit(int count);

  /// No description provided for @absencesSchoolYear.
  ///
  /// In de, this message translates to:
  /// **'Schuljahr {year}'**
  String absencesSchoolYear(String year);

  /// No description provided for @absencesFilterOpen.
  ///
  /// In de, this message translates to:
  /// **'Offen'**
  String get absencesFilterOpen;

  /// No description provided for @absencesFilterExcused.
  ///
  /// In de, this message translates to:
  /// **'Entschuldigt'**
  String get absencesFilterExcused;

  /// No description provided for @absencesFilterAll.
  ///
  /// In de, this message translates to:
  /// **'Alle'**
  String get absencesFilterAll;

  /// No description provided for @absencesEmpty.
  ///
  /// In de, this message translates to:
  /// **'Keine Fehlzeiten'**
  String get absencesEmpty;

  /// No description provided for @absencesEmptyHint.
  ///
  /// In de, this message translates to:
  /// **'Hier erscheinen deine Fehlzeiten aus WebUntis.'**
  String get absencesEmptyHint;

  /// No description provided for @absencesEmptyOpen.
  ///
  /// In de, this message translates to:
  /// **'Nichts offen – alles entschuldigt.'**
  String get absencesEmptyOpen;

  /// No description provided for @absencesStatusOpen.
  ///
  /// In de, this message translates to:
  /// **'offen'**
  String get absencesStatusOpen;

  /// No description provided for @absencesStatusExcused.
  ///
  /// In de, this message translates to:
  /// **'entschuldigt'**
  String get absencesStatusExcused;

  /// No description provided for @absencesOverdue.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Eintrag ist älter als die Frist} other{{count} Einträge sind älter als die Frist}}'**
  String absencesOverdue(int count);

  /// No description provided for @absencesDeadlineIn.
  ///
  /// In de, this message translates to:
  /// **'{days, plural, =0{Frist läuft heute ab} =1{noch 1 Tag Frist} other{noch {days} Tage Frist}}'**
  String absencesDeadlineIn(int days);

  /// No description provided for @absencesReport.
  ///
  /// In de, this message translates to:
  /// **'Abwesenheit melden'**
  String get absencesReport;

  /// No description provided for @absencesReportFrom.
  ///
  /// In de, this message translates to:
  /// **'Von'**
  String get absencesReportFrom;

  /// No description provided for @absencesReportTo.
  ///
  /// In de, this message translates to:
  /// **'Bis'**
  String get absencesReportTo;

  /// No description provided for @absencesReportReason.
  ///
  /// In de, this message translates to:
  /// **'Grund'**
  String get absencesReportReason;

  /// No description provided for @absencesReportNote.
  ///
  /// In de, this message translates to:
  /// **'Notiz (optional)'**
  String get absencesReportNote;

  /// No description provided for @absencesReportSubmit.
  ///
  /// In de, this message translates to:
  /// **'An WebUntis senden'**
  String get absencesReportSubmit;

  /// No description provided for @absencesReportSent.
  ///
  /// In de, this message translates to:
  /// **'Abwesenheit gemeldet'**
  String get absencesReportSent;

  /// No description provided for @absencesReportForbidden.
  ///
  /// In de, this message translates to:
  /// **'Deine Schule erlaubt keine Meldung über die App. Du kannst aber eine Entschuldigung drucken.'**
  String get absencesReportForbidden;

  /// No description provided for @absencesReportPrintInstead.
  ///
  /// In de, this message translates to:
  /// **'Stattdessen als Entschuldigung drucken'**
  String get absencesReportPrintInstead;

  /// No description provided for @absencesPrint.
  ///
  /// In de, this message translates to:
  /// **'Entschuldigung drucken'**
  String get absencesPrint;

  /// No description provided for @absencesPrintDay.
  ///
  /// In de, this message translates to:
  /// **'Für diesen Tag drucken'**
  String get absencesPrintDay;

  /// No description provided for @absencesPrintSummary.
  ///
  /// In de, this message translates to:
  /// **'{days, plural, =1{1 Tag} other{{days} Tage}} · {hours} Schulstunden'**
  String absencesPrintSummary(int days, int hours);

  /// No description provided for @absencesPrintEmptyForm.
  ///
  /// In de, this message translates to:
  /// **'Leeres Formular'**
  String get absencesPrintEmptyForm;

  /// No description provided for @absencesPrintAll.
  ///
  /// In de, this message translates to:
  /// **'Alle Abwesenheiten drucken'**
  String get absencesPrintAll;

  /// No description provided for @absencesPrintReasonTitle.
  ///
  /// In de, this message translates to:
  /// **'Abwesenheitsgrund'**
  String get absencesPrintReasonTitle;

  /// No description provided for @absencesReasonIllness.
  ///
  /// In de, this message translates to:
  /// **'Krankheit'**
  String get absencesReasonIllness;

  /// No description provided for @absencesReasonDoctor.
  ///
  /// In de, this message translates to:
  /// **'Arzttermin'**
  String get absencesReasonDoctor;

  /// No description provided for @absencesReasonPrivate.
  ///
  /// In de, this message translates to:
  /// **'Privater Grund'**
  String get absencesReasonPrivate;

  /// No description provided for @absencesReasonBlank.
  ///
  /// In de, this message translates to:
  /// **'Leer lassen'**
  String get absencesReasonBlank;

  /// No description provided for @absencesReasonCustom.
  ///
  /// In de, this message translates to:
  /// **'Eigener Grund (optional)'**
  String get absencesReasonCustom;

  /// No description provided for @absencesReasonCustomHint.
  ///
  /// In de, this message translates to:
  /// **'z. B. Facharzttermin'**
  String get absencesReasonCustomHint;

  /// No description provided for @absencesPrintFailed.
  ///
  /// In de, this message translates to:
  /// **'PDF konnte nicht erstellt werden: {error}'**
  String absencesPrintFailed(String error);

  /// No description provided for @absencesPrintPdfNote.
  ///
  /// In de, this message translates to:
  /// **'Das Formular ist auf Deutsch, weil es in der Schule abgegeben wird.'**
  String get absencesPrintPdfNote;

  /// No description provided for @absencesMissingTeacher.
  ///
  /// In de, this message translates to:
  /// **'Klassenlehrkraft fehlt auf der Entschuldigung.'**
  String get absencesMissingTeacher;

  /// No description provided for @absencesMissingTeacherAction.
  ///
  /// In de, this message translates to:
  /// **'Eintragen'**
  String get absencesMissingTeacherAction;

  /// No description provided for @absencesSettingsHint.
  ///
  /// In de, this message translates to:
  /// **'Grenze und Frist änderst du in den Einstellungen.'**
  String get absencesSettingsHint;

  /// No description provided for @absencesMinutes.
  ///
  /// In de, this message translates to:
  /// **'{time} h'**
  String absencesMinutes(String time);

  /// No description provided for @filterTitle.
  ///
  /// In de, this message translates to:
  /// **'Suche & Räume'**
  String get filterTitle;

  /// No description provided for @filterModePlans.
  ///
  /// In de, this message translates to:
  /// **'Pläne'**
  String get filterModePlans;

  /// No description provided for @filterModeFreeRooms.
  ///
  /// In de, this message translates to:
  /// **'Freie Räume'**
  String get filterModeFreeRooms;

  /// No description provided for @filterModeTeachers.
  ///
  /// In de, this message translates to:
  /// **'Lehrkräfte finden'**
  String get filterModeTeachers;

  /// No description provided for @filterCategoryTeacher.
  ///
  /// In de, this message translates to:
  /// **'Lehrkraft'**
  String get filterCategoryTeacher;

  /// No description provided for @filterCategoryClass.
  ///
  /// In de, this message translates to:
  /// **'Klasse'**
  String get filterCategoryClass;

  /// No description provided for @filterCategoryRoom.
  ///
  /// In de, this message translates to:
  /// **'Raum'**
  String get filterCategoryRoom;

  /// No description provided for @filterCategorySubject.
  ///
  /// In de, this message translates to:
  /// **'Fach'**
  String get filterCategorySubject;

  /// No description provided for @filterSearchHint.
  ///
  /// In de, this message translates to:
  /// **'Suchen nach Kürzel oder Name…'**
  String get filterSearchHint;

  /// No description provided for @filterNoMasterData.
  ///
  /// In de, this message translates to:
  /// **'Keine Stammdaten'**
  String get filterNoMasterData;

  /// No description provided for @filterNoMasterDataHint.
  ///
  /// In de, this message translates to:
  /// **'Deine Schule gibt diese Liste nicht frei oder sie wurde noch nicht geladen.'**
  String get filterNoMasterDataHint;

  /// No description provided for @filterNoResults.
  ///
  /// In de, this message translates to:
  /// **'Keine Treffer'**
  String get filterNoResults;

  /// No description provided for @filterNoResultsHint.
  ///
  /// In de, this message translates to:
  /// **'Versuch es mit einem anderen Suchbegriff.'**
  String get filterNoResultsHint;

  /// No description provided for @filterBackToSearch.
  ///
  /// In de, this message translates to:
  /// **'Zurück zur Suche'**
  String get filterBackToSearch;

  /// No description provided for @filterPlanEmpty.
  ///
  /// In de, this message translates to:
  /// **'In dieser Woche keine Stunden'**
  String get filterPlanEmpty;

  /// No description provided for @filterAt.
  ///
  /// In de, this message translates to:
  /// **'Stand {time}'**
  String filterAt(String time);

  /// No description provided for @filterFreeCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{kein Raum frei} =1{1 Raum frei} other{{count} Räume frei}}'**
  String filterFreeCount(int count);

  /// No description provided for @filterFreeUntil.
  ///
  /// In de, this message translates to:
  /// **'frei bis {time}'**
  String filterFreeUntil(String time);

  /// No description provided for @filterFreeRestOfDay.
  ///
  /// In de, this message translates to:
  /// **'den restlichen Tag frei'**
  String get filterFreeRestOfDay;

  /// No description provided for @filterLoadDay.
  ///
  /// In de, this message translates to:
  /// **'Tagesplan laden'**
  String get filterLoadDay;

  /// No description provided for @filterRefresh.
  ///
  /// In de, this message translates to:
  /// **'Aktualisieren'**
  String get filterRefresh;

  /// No description provided for @filterDayNotLoaded.
  ///
  /// In de, this message translates to:
  /// **'Für freie Räume und Lehrkräfte wird der Tagesplan der Schule benötigt.'**
  String get filterDayNotLoaded;

  /// No description provided for @filterTeacherNow.
  ///
  /// In de, this message translates to:
  /// **'jetzt in {room} · {subject}'**
  String filterTeacherNow(String room, String subject);

  /// No description provided for @filterTeacherNext.
  ///
  /// In de, this message translates to:
  /// **'ab {time} in {room}'**
  String filterTeacherNext(String time, String room);

  /// No description provided for @filterTeacherFree.
  ///
  /// In de, this message translates to:
  /// **'gerade keine Stunde'**
  String get filterTeacherFree;

  /// No description provided for @filterTeacherDone.
  ///
  /// In de, this message translates to:
  /// **'heute keine Stunden mehr'**
  String get filterTeacherDone;

  /// No description provided for @filterTeachersCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Lehrkraft} other{{count} Lehrkräfte}}'**
  String filterTeachersCount(int count);

  /// No description provided for @filterOpenPlan.
  ///
  /// In de, this message translates to:
  /// **'Plan öffnen'**
  String get filterOpenPlan;

  /// No description provided for @tasksTitle.
  ///
  /// In de, this message translates to:
  /// **'Planer'**
  String get tasksTitle;

  /// No description provided for @tasksTabExams.
  ///
  /// In de, this message translates to:
  /// **'Prüfungen'**
  String get tasksTabExams;

  /// No description provided for @tasksTabHomework.
  ///
  /// In de, this message translates to:
  /// **'Hausübungen'**
  String get tasksTabHomework;

  /// No description provided for @tasksTabDocs.
  ///
  /// In de, this message translates to:
  /// **'Unterlagen'**
  String get tasksTabDocs;

  /// No description provided for @tasksTabClassReg.
  ///
  /// In de, this message translates to:
  /// **'Klassenbuch'**
  String get tasksTabClassReg;

  /// No description provided for @tasksExamsEmpty.
  ///
  /// In de, this message translates to:
  /// **'Keine Prüfungen eingetragen'**
  String get tasksExamsEmpty;

  /// No description provided for @tasksExamsEmptyHint.
  ///
  /// In de, this message translates to:
  /// **'Sobald in WebUntis Prüfungen stehen, siehst du sie hier – mit Countdown.'**
  String get tasksExamsEmptyHint;

  /// No description provided for @tasksHomeworkEmpty.
  ///
  /// In de, this message translates to:
  /// **'Keine Hausübungen'**
  String get tasksHomeworkEmpty;

  /// No description provided for @tasksHomeworkEmptyHint.
  ///
  /// In de, this message translates to:
  /// **'Aktuell ist nichts eingetragen.'**
  String get tasksHomeworkEmptyHint;

  /// No description provided for @tasksClassRegEmpty.
  ///
  /// In de, this message translates to:
  /// **'Keine Einträge'**
  String get tasksClassRegEmpty;

  /// No description provided for @tasksClassRegEmptyHint.
  ///
  /// In de, this message translates to:
  /// **'Im Klassenbuch gibt es für dich gerade keine Einträge.'**
  String get tasksClassRegEmptyHint;

  /// No description provided for @tasksUpcoming.
  ///
  /// In de, this message translates to:
  /// **'Bevorstehend'**
  String get tasksUpcoming;

  /// No description provided for @tasksPast.
  ///
  /// In de, this message translates to:
  /// **'Vergangen'**
  String get tasksPast;

  /// No description provided for @tasksDue.
  ///
  /// In de, this message translates to:
  /// **'fällig {day}'**
  String tasksDue(String day);

  /// No description provided for @tasksDone.
  ///
  /// In de, this message translates to:
  /// **'erledigt'**
  String get tasksDone;

  /// No description provided for @tasksOverdue.
  ///
  /// In de, this message translates to:
  /// **'überfällig'**
  String get tasksOverdue;

  /// No description provided for @tasksExamCountdownToday.
  ///
  /// In de, this message translates to:
  /// **'Heute!'**
  String get tasksExamCountdownToday;

  /// No description provided for @tasksExamCountdownTomorrow.
  ///
  /// In de, this message translates to:
  /// **'Morgen'**
  String get tasksExamCountdownTomorrow;

  /// No description provided for @tasksExamCountdownDays.
  ///
  /// In de, this message translates to:
  /// **'in {days} Tagen'**
  String tasksExamCountdownDays(int days);

  /// No description provided for @tasksExamRate.
  ///
  /// In de, this message translates to:
  /// **'Einschätzen'**
  String get tasksExamRate;

  /// No description provided for @tasksExamTime.
  ///
  /// In de, this message translates to:
  /// **'{start}–{end}'**
  String tasksExamTime(String start, String end);

  /// No description provided for @messagesTitle.
  ///
  /// In de, this message translates to:
  /// **'Nachrichten'**
  String get messagesTitle;

  /// No description provided for @messagesEmpty.
  ///
  /// In de, this message translates to:
  /// **'Keine Nachrichten'**
  String get messagesEmpty;

  /// No description provided for @messagesEmptyHint.
  ///
  /// In de, this message translates to:
  /// **'Mitteilungen aus WebUntis erscheinen hier.'**
  String get messagesEmptyHint;

  /// No description provided for @messagesUnread.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{alles gelesen} =1{1 ungelesen} other{{count} ungelesen}}'**
  String messagesUnread(int count);

  /// No description provided for @messagesFrom.
  ///
  /// In de, this message translates to:
  /// **'von {sender}'**
  String messagesFrom(String sender);

  /// No description provided for @messagesNoBody.
  ///
  /// In de, this message translates to:
  /// **'Diese Nachricht hat keinen Text.'**
  String get messagesNoBody;

  /// No description provided for @messagesSelect.
  ///
  /// In de, this message translates to:
  /// **'Wähle eine Nachricht aus.'**
  String get messagesSelect;

  /// No description provided for @settingsTitle.
  ///
  /// In de, this message translates to:
  /// **'Einstellungen'**
  String get settingsTitle;

  /// No description provided for @settingsSectionProfile.
  ///
  /// In de, this message translates to:
  /// **'Profil'**
  String get settingsSectionProfile;

  /// No description provided for @settingsSectionAppearance.
  ///
  /// In de, this message translates to:
  /// **'Darstellung'**
  String get settingsSectionAppearance;

  /// No description provided for @settingsSectionTimetable.
  ///
  /// In de, this message translates to:
  /// **'Stundenplan'**
  String get settingsSectionTimetable;

  /// No description provided for @settingsSectionAbsences.
  ///
  /// In de, this message translates to:
  /// **'Fehlzeiten & Entschuldigung'**
  String get settingsSectionAbsences;

  /// No description provided for @settingsSectionGrades.
  ///
  /// In de, this message translates to:
  /// **'Noten'**
  String get settingsSectionGrades;

  /// No description provided for @settingsSectionNotifications.
  ///
  /// In de, this message translates to:
  /// **'Benachrichtigungen & Sync'**
  String get settingsSectionNotifications;

  /// No description provided for @settingsSectionData.
  ///
  /// In de, this message translates to:
  /// **'Daten & Diagnose'**
  String get settingsSectionData;

  /// No description provided for @settingsSectionAbout.
  ///
  /// In de, this message translates to:
  /// **'Über Schulpult'**
  String get settingsSectionAbout;

  /// No description provided for @settingsSectionDisplay.
  ///
  /// In de, this message translates to:
  /// **'Anzeige und Bedienung'**
  String get settingsSectionDisplay;

  /// No description provided for @settingsAdvanced.
  ///
  /// In de, this message translates to:
  /// **'Erweiterte Einstellungen'**
  String get settingsAdvanced;

  /// No description provided for @settingsAdvancedHide.
  ///
  /// In de, this message translates to:
  /// **'Erweiterte Einstellungen ausblenden'**
  String get settingsAdvancedHide;

  /// No description provided for @settingsOtherProfiles.
  ///
  /// In de, this message translates to:
  /// **'Weitere Profile'**
  String get settingsOtherProfiles;

  /// No description provided for @settingsStudentName.
  ///
  /// In de, this message translates to:
  /// **'Name auf der Entschuldigung'**
  String get settingsStudentName;

  /// No description provided for @settingsClassTeacher.
  ///
  /// In de, this message translates to:
  /// **'Klassenlehrkraft'**
  String get settingsClassTeacher;

  /// No description provided for @settingsAutoDetected.
  ///
  /// In de, this message translates to:
  /// **'Automatisch erkannt: {value}'**
  String settingsAutoDetected(String value);

  /// No description provided for @settingsNotDetected.
  ///
  /// In de, this message translates to:
  /// **'Nicht automatisch erkannt – bitte eintragen.'**
  String get settingsNotDetected;

  /// No description provided for @settingsOverrideHint.
  ///
  /// In de, this message translates to:
  /// **'Leer lassen für den erkannten Wert'**
  String get settingsOverrideHint;

  /// No description provided for @settingsSelfAuthorized.
  ///
  /// In de, this message translates to:
  /// **'Ich bin eigenberechtigt (18+)'**
  String get settingsSelfAuthorized;

  /// No description provided for @settingsSelfAuthorizedHint.
  ///
  /// In de, this message translates to:
  /// **'Ändert das Unterschriftsfeld auf der Entschuldigung.'**
  String get settingsSelfAuthorizedHint;

  /// No description provided for @settingsSchoolName.
  ///
  /// In de, this message translates to:
  /// **'Schulname'**
  String get settingsSchoolName;

  /// No description provided for @settingsSchoolAddress.
  ///
  /// In de, this message translates to:
  /// **'Schuladresse'**
  String get settingsSchoolAddress;

  /// No description provided for @settingsSchoolHint.
  ///
  /// In de, this message translates to:
  /// **'Erscheint im Kopf der Entschuldigung.'**
  String get settingsSchoolHint;

  /// No description provided for @settingsSignOut.
  ///
  /// In de, this message translates to:
  /// **'Abmelden'**
  String get settingsSignOut;

  /// No description provided for @settingsSignOutHint.
  ///
  /// In de, this message translates to:
  /// **'Passwort vergessen, Profil bleibt erhalten'**
  String get settingsSignOutHint;

  /// No description provided for @settingsLanguage.
  ///
  /// In de, this message translates to:
  /// **'Sprache'**
  String get settingsLanguage;

  /// No description provided for @settingsTheme.
  ///
  /// In de, this message translates to:
  /// **'Design'**
  String get settingsTheme;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In de, this message translates to:
  /// **'System'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In de, this message translates to:
  /// **'Hell'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In de, this message translates to:
  /// **'Dunkel'**
  String get settingsThemeDark;

  /// No description provided for @settingsAccent.
  ///
  /// In de, this message translates to:
  /// **'Akzentfarbe'**
  String get settingsAccent;

  /// No description provided for @settingsSubjectColors.
  ///
  /// In de, this message translates to:
  /// **'Fachfarben'**
  String get settingsSubjectColors;

  /// No description provided for @settingsSubjectColorsUnits.
  ///
  /// In de, this message translates to:
  /// **'Schulpult'**
  String get settingsSubjectColorsUnits;

  /// No description provided for @settingsSubjectColorsWebUntis.
  ///
  /// In de, this message translates to:
  /// **'WebUntis'**
  String get settingsSubjectColorsWebUntis;

  /// No description provided for @settingsSubjectColorsHint.
  ///
  /// In de, this message translates to:
  /// **'Schulpult nutzt ruhige Farben, die sich nicht mit den Statusfarben beißen.'**
  String get settingsSubjectColorsHint;

  /// No description provided for @settingsCompact.
  ///
  /// In de, this message translates to:
  /// **'Kompakte Darstellung'**
  String get settingsCompact;

  /// No description provided for @settingsDefaultView.
  ///
  /// In de, this message translates to:
  /// **'Standardansicht'**
  String get settingsDefaultView;

  /// No description provided for @settingsMerge.
  ///
  /// In de, this message translates to:
  /// **'Doppelstunden verbinden'**
  String get settingsMerge;

  /// No description provided for @settingsMergeHint.
  ///
  /// In de, this message translates to:
  /// **'Gleiche Stunden direkt hintereinander werden ein Block.'**
  String get settingsMergeHint;

  /// No description provided for @settingsDimPast.
  ///
  /// In de, this message translates to:
  /// **'Vergangenes abdunkeln'**
  String get settingsDimPast;

  /// No description provided for @settingsDimPastHint.
  ///
  /// In de, this message translates to:
  /// **'Im Stundenplan, auf der Startseite und in den Widgets'**
  String get settingsDimPastHint;

  /// No description provided for @settingsTimeAxis.
  ///
  /// In de, this message translates to:
  /// **'Zeitachse'**
  String get settingsTimeAxis;

  /// No description provided for @settingsTimeAxisTime.
  ///
  /// In de, this message translates to:
  /// **'Uhrzeit'**
  String get settingsTimeAxisTime;

  /// No description provided for @settingsTimeAxisPeriods.
  ///
  /// In de, this message translates to:
  /// **'Stundennummer'**
  String get settingsTimeAxisPeriods;

  /// No description provided for @settingsLongTeacherNames.
  ///
  /// In de, this message translates to:
  /// **'Lange Lehrernamen'**
  String get settingsLongTeacherNames;

  /// No description provided for @settingsShowLegend.
  ///
  /// In de, this message translates to:
  /// **'Legende anzeigen'**
  String get settingsShowLegend;

  /// No description provided for @settingsStartTab.
  ///
  /// In de, this message translates to:
  /// **'Start-Tab'**
  String get settingsStartTab;

  /// No description provided for @settingsThreshold.
  ///
  /// In de, this message translates to:
  /// **'Grenze unentschuldigter Stunden'**
  String get settingsThreshold;

  /// No description provided for @settingsThresholdHint.
  ///
  /// In de, this message translates to:
  /// **'Ab {hours} Stunden wird alles knallrot.'**
  String settingsThresholdHint(int hours);

  /// No description provided for @settingsDeadline.
  ///
  /// In de, this message translates to:
  /// **'Frist zum Entschuldigen'**
  String get settingsDeadline;

  /// No description provided for @settingsDeadlineValue.
  ///
  /// In de, this message translates to:
  /// **'{days, plural, =1{1 Tag} other{{days} Tage}}'**
  String settingsDeadlineValue(int days);

  /// No description provided for @settingsGradePrompts.
  ///
  /// In de, this message translates to:
  /// **'Nach Prüfungen fragen'**
  String get settingsGradePrompts;

  /// No description provided for @settingsGradePromptsHint.
  ///
  /// In de, this message translates to:
  /// **'„Wie ist es gelaufen?“ beim nächsten Öffnen der App'**
  String get settingsGradePromptsHint;

  /// No description provided for @settingsGradeKey.
  ///
  /// In de, this message translates to:
  /// **'Notenschlüssel'**
  String get settingsGradeKey;

  /// No description provided for @settingsExportGrades.
  ///
  /// In de, this message translates to:
  /// **'Sicherung exportieren'**
  String get settingsExportGrades;

  /// No description provided for @settingsImportGrades.
  ///
  /// In de, this message translates to:
  /// **'Sicherung importieren'**
  String get settingsImportGrades;

  /// No description provided for @settingsImportGradesHint.
  ///
  /// In de, this message translates to:
  /// **'Füge hier den Inhalt der Sicherungsdatei (JSON) ein.'**
  String get settingsImportGradesHint;

  /// No description provided for @settingsImportFailed.
  ///
  /// In de, this message translates to:
  /// **'Das sieht nicht nach einer Schulpult-Sicherung aus.'**
  String get settingsImportFailed;

  /// No description provided for @settingsImported.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Eintrag importiert} other{{count} Einträge importiert}}'**
  String settingsImported(int count);

  /// No description provided for @settingsBackgroundSync.
  ///
  /// In de, this message translates to:
  /// **'Im Hintergrund aktualisieren'**
  String get settingsBackgroundSync;

  /// No description provided for @settingsBackgroundSyncHint.
  ///
  /// In de, this message translates to:
  /// **'Für Widgets und Benachrichtigungen (Android)'**
  String get settingsBackgroundSyncHint;

  /// No description provided for @settingsInterval.
  ///
  /// In de, this message translates to:
  /// **'Intervall'**
  String get settingsInterval;

  /// No description provided for @settingsIntervalValue.
  ///
  /// In de, this message translates to:
  /// **'alle {minutes} min'**
  String settingsIntervalValue(int minutes);

  /// No description provided for @settingsNotifyCancellations.
  ///
  /// In de, this message translates to:
  /// **'Entfall'**
  String get settingsNotifyCancellations;

  /// No description provided for @settingsNotifySubstitutions.
  ///
  /// In de, this message translates to:
  /// **'Vertretungen'**
  String get settingsNotifySubstitutions;

  /// No description provided for @settingsNotifyRooms.
  ///
  /// In de, this message translates to:
  /// **'Raumänderungen'**
  String get settingsNotifyRooms;

  /// No description provided for @settingsNotifyExams.
  ///
  /// In de, this message translates to:
  /// **'Neue Prüfungen'**
  String get settingsNotifyExams;

  /// No description provided for @settingsNotifyAndroidOnly.
  ///
  /// In de, this message translates to:
  /// **'Benachrichtigungen gibt es derzeit nur in der Android-App.'**
  String get settingsNotifyAndroidOnly;

  /// No description provided for @settingsClearCache.
  ///
  /// In de, this message translates to:
  /// **'Zwischenspeicher leeren'**
  String get settingsClearCache;

  /// No description provided for @settingsClearCacheHint.
  ///
  /// In de, this message translates to:
  /// **'Gespeicherte Stundenpläne, Unterlagen und Daten dieses Profils'**
  String get settingsClearCacheHint;

  /// No description provided for @settingsCacheCleared.
  ///
  /// In de, this message translates to:
  /// **'Zwischenspeicher geleert'**
  String get settingsCacheCleared;

  /// No description provided for @settingsDiagnostics.
  ///
  /// In de, this message translates to:
  /// **'Verbindungsdiagnose'**
  String get settingsDiagnostics;

  /// No description provided for @settingsDiagnosticsHint.
  ///
  /// In de, this message translates to:
  /// **'Zeigt, welche WebUntis-Bereiche deine Schule freigibt'**
  String get settingsDiagnosticsHint;

  /// No description provided for @settingsDiagnosticsOk.
  ///
  /// In de, this message translates to:
  /// **'OK'**
  String get settingsDiagnosticsOk;

  /// No description provided for @settingsShortcuts.
  ///
  /// In de, this message translates to:
  /// **'Tastenkürzel'**
  String get settingsShortcuts;

  /// No description provided for @settingsVersion.
  ///
  /// In de, this message translates to:
  /// **'Version {version}'**
  String settingsVersion(String version);

  /// No description provided for @settingsAboutText.
  ///
  /// In de, this message translates to:
  /// **'Ein schneller, schöner WebUntis-Client. Nicht offiziell mit Untis verbunden.'**
  String get settingsAboutText;

  /// No description provided for @settingsProxy.
  ///
  /// In de, this message translates to:
  /// **'CORS-Proxy (Web)'**
  String get settingsProxy;

  /// No description provided for @updateTitle.
  ///
  /// In de, this message translates to:
  /// **'Update verfügbar'**
  String get updateTitle;

  /// No description provided for @updateBody.
  ///
  /// In de, this message translates to:
  /// **'Schulpult {version} ist da – du nutzt {current}.'**
  String updateBody(String version, String current);

  /// No description provided for @updateWhatsNew.
  ///
  /// In de, this message translates to:
  /// **'Neu in dieser Version'**
  String get updateWhatsNew;

  /// No description provided for @updateNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt aktualisieren'**
  String get updateNow;

  /// No description provided for @updateLater.
  ///
  /// In de, this message translates to:
  /// **'Später'**
  String get updateLater;

  /// No description provided for @updateSkip.
  ///
  /// In de, this message translates to:
  /// **'Diese Version überspringen'**
  String get updateSkip;

  /// No description provided for @updateHintAndroid.
  ///
  /// In de, this message translates to:
  /// **'Die APK wird im Browser heruntergeladen. Tippe sie danach an und bestätige „Installieren“ – deine Daten bleiben erhalten.'**
  String get updateHintAndroid;

  /// No description provided for @updateHintWindows.
  ///
  /// In de, this message translates to:
  /// **'Lade das Setup herunter und starte es – es ersetzt die alte Version.'**
  String get updateHintWindows;

  /// No description provided for @updateHintMacos.
  ///
  /// In de, this message translates to:
  /// **'Lade die DMG herunter und ziehe Schulpult in den Ordner „Programme“, um die alte Version zu ersetzen.'**
  String get updateHintMacos;

  /// No description provided for @updateHintLinux.
  ///
  /// In de, this message translates to:
  /// **'Lade das Archiv herunter und entpacke es über die alte Version.'**
  String get updateHintLinux;

  /// No description provided for @updateHintIos.
  ///
  /// In de, this message translates to:
  /// **'Installiere die neue Version wie beim ersten Mal (AltStore, Sideloadly oder Xcode) – die Anleitung steht auf der Release-Seite.'**
  String get updateHintIos;

  /// No description provided for @updateUpToDate.
  ///
  /// In de, this message translates to:
  /// **'Du hast die neueste Version ({version}).'**
  String updateUpToDate(String version);

  /// No description provided for @updateCheckFailed.
  ///
  /// In de, this message translates to:
  /// **'Update-Prüfung fehlgeschlagen. Bist du online?'**
  String get updateCheckFailed;

  /// No description provided for @settingsCheckUpdates.
  ///
  /// In de, this message translates to:
  /// **'Automatisch nach Updates suchen'**
  String get settingsCheckUpdates;

  /// No description provided for @settingsCheckUpdatesHint.
  ///
  /// In de, this message translates to:
  /// **'Beim Start, höchstens zweimal am Tag – über GitHub bzw. Google Play.'**
  String get settingsCheckUpdatesHint;

  /// No description provided for @settingsCheckNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt nach Updates suchen'**
  String get settingsCheckNow;

  /// No description provided for @settingsSyncWatch.
  ///
  /// In de, this message translates to:
  /// **'An Smartwatch senden'**
  String get settingsSyncWatch;

  /// No description provided for @settingsSyncWatchHint.
  ///
  /// In de, this message translates to:
  /// **'Stundenplan der nächsten Tage für die Schulpult-App auf Wear OS und Apple Watch.'**
  String get settingsSyncWatchHint;

  /// No description provided for @settingsCalendarSync.
  ///
  /// In de, this message translates to:
  /// **'In den Kalender eintragen'**
  String get settingsCalendarSync;

  /// No description provided for @settingsCalendarSyncHint.
  ///
  /// In de, this message translates to:
  /// **'Prüfungen, Entfälle, Supplierungen, späterer Schulbeginn und Abgabefristen landen im eigenen Kalender „Schulpult“ auf dem Gerät. Ausschalten entfernt den Kalender wieder.'**
  String get settingsCalendarSyncHint;

  /// No description provided for @settingsCalendarDenied.
  ///
  /// In de, this message translates to:
  /// **'Ohne Zugriff auf den Kalender geht das nicht. Du kannst ihn in den Systemeinstellungen erlauben.'**
  String get settingsCalendarDenied;

  /// No description provided for @filterNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt'**
  String get filterNow;

  /// No description provided for @filterSlot.
  ///
  /// In de, this message translates to:
  /// **'{name}. · {time}'**
  String filterSlot(String name, String time);

  /// No description provided for @absencesPrintFailedShort.
  ///
  /// In de, this message translates to:
  /// **'PDF konnte nicht erstellt werden.'**
  String get absencesPrintFailedShort;

  /// No description provided for @diagStatusForbidden.
  ///
  /// In de, this message translates to:
  /// **'nicht freigegeben'**
  String get diagStatusForbidden;

  /// No description provided for @diagStatusMissing.
  ///
  /// In de, this message translates to:
  /// **'nicht vorhanden'**
  String get diagStatusMissing;

  /// No description provided for @diagStatusOffline.
  ///
  /// In de, this message translates to:
  /// **'keine Verbindung'**
  String get diagStatusOffline;

  /// No description provided for @diagStatusError.
  ///
  /// In de, this message translates to:
  /// **'Fehler'**
  String get diagStatusError;

  /// No description provided for @messagesAttachments.
  ///
  /// In de, this message translates to:
  /// **'Anhänge'**
  String get messagesAttachments;

  /// No description provided for @messagesAttachment.
  ///
  /// In de, this message translates to:
  /// **'Anhang'**
  String get messagesAttachment;

  /// No description provided for @messagesPreviewOnly.
  ///
  /// In de, this message translates to:
  /// **'Nur Vorschau – der volle Text lädt, sobald eine Verbindung besteht.'**
  String get messagesPreviewOnly;

  /// No description provided for @messagesOpenInWebUntis.
  ///
  /// In de, this message translates to:
  /// **'In WebUntis öffnen'**
  String get messagesOpenInWebUntis;

  /// No description provided for @absencesDeadlinePassed.
  ///
  /// In de, this message translates to:
  /// **'Frist abgelaufen am {date}'**
  String absencesDeadlinePassed(String date);

  /// No description provided for @absencesReportWholeDay.
  ///
  /// In de, this message translates to:
  /// **'Ganzer Tag'**
  String get absencesReportWholeDay;

  /// No description provided for @absencesReportFromTime.
  ///
  /// In de, this message translates to:
  /// **'ab'**
  String get absencesReportFromTime;

  /// No description provided for @absencesReportToTime.
  ///
  /// In de, this message translates to:
  /// **'bis'**
  String get absencesReportToTime;

  /// No description provided for @tasksTabMine.
  ///
  /// In de, this message translates to:
  /// **'Meine'**
  String get tasksTabMine;

  /// No description provided for @todoAdd.
  ///
  /// In de, this message translates to:
  /// **'Neue Aufgabe'**
  String get todoAdd;

  /// No description provided for @todoEmpty.
  ///
  /// In de, this message translates to:
  /// **'Noch keine eigenen Aufgaben'**
  String get todoEmpty;

  /// No description provided for @todoEmptyHint.
  ///
  /// In de, this message translates to:
  /// **'Plane Referate, Lernen oder Erledigungen. Deine Aufgaben bleiben nur auf diesem Gerät.'**
  String get todoEmptyHint;

  /// No description provided for @todoEdit.
  ///
  /// In de, this message translates to:
  /// **'Aufgabe bearbeiten'**
  String get todoEdit;

  /// No description provided for @todoTitle.
  ///
  /// In de, this message translates to:
  /// **'Titel'**
  String get todoTitle;

  /// No description provided for @todoTitleHint.
  ///
  /// In de, this message translates to:
  /// **'Was ist zu tun?'**
  String get todoTitleHint;

  /// No description provided for @todoSubject.
  ///
  /// In de, this message translates to:
  /// **'Fach'**
  String get todoSubject;

  /// No description provided for @todoNoSubject.
  ///
  /// In de, this message translates to:
  /// **'Kein Fach'**
  String get todoNoSubject;

  /// No description provided for @todoDue.
  ///
  /// In de, this message translates to:
  /// **'Fällig'**
  String get todoDue;

  /// No description provided for @todoNoDue.
  ///
  /// In de, this message translates to:
  /// **'Kein Datum'**
  String get todoNoDue;

  /// No description provided for @todoRemind.
  ///
  /// In de, this message translates to:
  /// **'Erinnerung'**
  String get todoRemind;

  /// No description provided for @todoNoRemind.
  ///
  /// In de, this message translates to:
  /// **'Keine Erinnerung'**
  String get todoNoRemind;

  /// No description provided for @todoNote.
  ///
  /// In de, this message translates to:
  /// **'Notiz'**
  String get todoNote;

  /// No description provided for @todoChecklist.
  ///
  /// In de, this message translates to:
  /// **'Checkliste'**
  String get todoChecklist;

  /// No description provided for @todoChecklistAdd.
  ///
  /// In de, this message translates to:
  /// **'Schritt hinzufügen'**
  String get todoChecklistAdd;

  /// No description provided for @todoDeleted.
  ///
  /// In de, this message translates to:
  /// **'Aufgabe gelöscht'**
  String get todoDeleted;

  /// No description provided for @todoUndo.
  ///
  /// In de, this message translates to:
  /// **'Rückgängig'**
  String get todoUndo;

  /// No description provided for @todoClearDone.
  ///
  /// In de, this message translates to:
  /// **'Erledigte entfernen'**
  String get todoClearDone;

  /// No description provided for @todoSectionOpen.
  ///
  /// In de, this message translates to:
  /// **'Offen'**
  String get todoSectionOpen;

  /// No description provided for @todoSectionDone.
  ///
  /// In de, this message translates to:
  /// **'Erledigt'**
  String get todoSectionDone;

  /// No description provided for @todoToggleDone.
  ///
  /// In de, this message translates to:
  /// **'Erledigt umschalten'**
  String get todoToggleDone;

  /// No description provided for @studyPlanCreate.
  ///
  /// In de, this message translates to:
  /// **'Lernplan erstellen'**
  String get studyPlanCreate;

  /// No description provided for @studyPlanRemove.
  ///
  /// In de, this message translates to:
  /// **'Lernplan entfernen'**
  String get studyPlanRemove;

  /// No description provided for @studyPlanActive.
  ///
  /// In de, this message translates to:
  /// **'Lernplan aktiv'**
  String get studyPlanActive;

  /// No description provided for @studyPlanSessions.
  ///
  /// In de, this message translates to:
  /// **'Lerneinheiten: {count}'**
  String studyPlanSessions(int count);

  /// No description provided for @studyPlanHint.
  ///
  /// In de, this message translates to:
  /// **'Schulpult verteilt die Einheiten bis zum Vortag der Prüfung und legt sie unter „Meine“ an.'**
  String get studyPlanHint;

  /// No description provided for @studyPlanStep.
  ///
  /// In de, this message translates to:
  /// **'{subject}: lernen ({step}/{total})'**
  String studyPlanStep(String subject, int step, int total);

  /// No description provided for @studyPlanFinal.
  ///
  /// In de, this message translates to:
  /// **'{subject}: wiederholen'**
  String studyPlanFinal(String subject);

  /// No description provided for @studyPlanCreated.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Lerneinheit angelegt} other{{count} Lerneinheiten angelegt}}'**
  String studyPlanCreated(int count);

  /// No description provided for @studyPlanTooLate.
  ///
  /// In de, this message translates to:
  /// **'Für einen Lernplan ist die Zeit zu knapp.'**
  String get studyPlanTooLate;

  /// No description provided for @homeworkMarkDone.
  ///
  /// In de, this message translates to:
  /// **'Als erledigt markieren'**
  String get homeworkMarkDone;

  /// No description provided for @homeworkMarkOpen.
  ///
  /// In de, this message translates to:
  /// **'Als offen markieren'**
  String get homeworkMarkOpen;

  /// No description provided for @homeworkFilterOpen.
  ///
  /// In de, this message translates to:
  /// **'Offen'**
  String get homeworkFilterOpen;

  /// No description provided for @homeworkFilterAll.
  ///
  /// In de, this message translates to:
  /// **'Alle'**
  String get homeworkFilterAll;

  /// No description provided for @homeworkTeacher.
  ///
  /// In de, this message translates to:
  /// **'von {teacher}'**
  String homeworkTeacher(String teacher);

  /// No description provided for @homeworkAllDone.
  ///
  /// In de, this message translates to:
  /// **'Alles erledigt'**
  String get homeworkAllDone;

  /// No description provided for @homeworkAllDoneHint.
  ///
  /// In de, this message translates to:
  /// **'Keine offenen Hausübungen. Erledigte findest du unter „Alle“.'**
  String get homeworkAllDoneHint;

  /// No description provided for @notesLesson.
  ///
  /// In de, this message translates to:
  /// **'Notiz zu dieser Stunde'**
  String get notesLesson;

  /// No description provided for @notesSubject.
  ///
  /// In de, this message translates to:
  /// **'Notiz zum Fach'**
  String get notesSubject;

  /// No description provided for @notesHint.
  ///
  /// In de, this message translates to:
  /// **'Nur auf diesem Gerät gespeichert'**
  String get notesHint;

  /// No description provided for @notesHasNote.
  ///
  /// In de, this message translates to:
  /// **'Notiz vorhanden'**
  String get notesHasNote;

  /// No description provided for @detailsTopic.
  ///
  /// In de, this message translates to:
  /// **'Lehrstoff'**
  String get detailsTopic;

  /// No description provided for @detailsLessonNotes.
  ///
  /// In de, this message translates to:
  /// **'Stundeninfo'**
  String get detailsLessonNotes;

  /// No description provided for @detailsLoadingTopic.
  ///
  /// In de, this message translates to:
  /// **'Lehrstoff wird geladen…'**
  String get detailsLoadingTopic;

  /// No description provided for @holidayCountdown.
  ///
  /// In de, this message translates to:
  /// **'{days, plural, =0{Ab morgen frei} =1{Noch 1 Schultag} other{Noch {days} Schultage}}'**
  String holidayCountdown(int days);

  /// No description provided for @holidayNow.
  ///
  /// In de, this message translates to:
  /// **'Bis {date}'**
  String holidayNow(String date);

  /// No description provided for @holidayFrom.
  ///
  /// In de, this message translates to:
  /// **'{start} – {end}'**
  String holidayFrom(String start, String end);

  /// No description provided for @holidayNoSchool.
  ///
  /// In de, this message translates to:
  /// **'{name}: keine Schule'**
  String holidayNoSchool(String name);

  /// No description provided for @homeNewsTitle.
  ///
  /// In de, this message translates to:
  /// **'Heute an der Schule'**
  String get homeNewsTitle;

  /// No description provided for @homeDueTitle.
  ///
  /// In de, this message translates to:
  /// **'Heute fällig'**
  String get homeDueTitle;

  /// No description provided for @homeDueTomorrow.
  ///
  /// In de, this message translates to:
  /// **'Morgen fällig'**
  String get homeDueTomorrow;

  /// No description provided for @homeDueOverdue.
  ///
  /// In de, this message translates to:
  /// **'{count} überfällig'**
  String homeDueOverdue(int count);

  /// No description provided for @homeHolidayTitle.
  ///
  /// In de, this message translates to:
  /// **'Ferien'**
  String get homeHolidayTitle;

  /// No description provided for @searchTitle.
  ///
  /// In de, this message translates to:
  /// **'Suche'**
  String get searchTitle;

  /// No description provided for @searchHint.
  ///
  /// In de, this message translates to:
  /// **'Fächer, Lehrkräfte, Räume, Aufgaben …'**
  String get searchHint;

  /// No description provided for @searchNoResults.
  ///
  /// In de, this message translates to:
  /// **'Keine Treffer für „{query}“'**
  String searchNoResults(String query);

  /// No description provided for @searchQuick.
  ///
  /// In de, this message translates to:
  /// **'Schnellzugriff'**
  String get searchQuick;

  /// No description provided for @searchGroupAction.
  ///
  /// In de, this message translates to:
  /// **'Aktionen'**
  String get searchGroupAction;

  /// No description provided for @searchGroupTodo.
  ///
  /// In de, this message translates to:
  /// **'Meine Aufgaben'**
  String get searchGroupTodo;

  /// No description provided for @searchGroupExam.
  ///
  /// In de, this message translates to:
  /// **'Prüfungen'**
  String get searchGroupExam;

  /// No description provided for @searchGroupHomework.
  ///
  /// In de, this message translates to:
  /// **'Hausübungen'**
  String get searchGroupHomework;

  /// No description provided for @searchGroupMaterial.
  ///
  /// In de, this message translates to:
  /// **'Unterlagen'**
  String get searchGroupMaterial;

  /// No description provided for @searchGroupSubject.
  ///
  /// In de, this message translates to:
  /// **'Fächer'**
  String get searchGroupSubject;

  /// No description provided for @searchGroupTeacher.
  ///
  /// In de, this message translates to:
  /// **'Lehrkräfte'**
  String get searchGroupTeacher;

  /// No description provided for @searchGroupRoom.
  ///
  /// In de, this message translates to:
  /// **'Räume'**
  String get searchGroupRoom;

  /// No description provided for @searchGroupClass.
  ///
  /// In de, this message translates to:
  /// **'Klassen'**
  String get searchGroupClass;

  /// No description provided for @searchGroupMessage.
  ///
  /// In de, this message translates to:
  /// **'Nachrichten'**
  String get searchGroupMessage;

  /// No description provided for @searchGroupNote.
  ///
  /// In de, this message translates to:
  /// **'Notizen'**
  String get searchGroupNote;

  /// No description provided for @searchGroupGrade.
  ///
  /// In de, this message translates to:
  /// **'Noten'**
  String get searchGroupGrade;

  /// No description provided for @searchGroupSetting.
  ///
  /// In de, this message translates to:
  /// **'Seiten & Einstellungen'**
  String get searchGroupSetting;

  /// No description provided for @searchActionPrint.
  ///
  /// In de, this message translates to:
  /// **'Entschuldigung drucken'**
  String get searchActionPrint;

  /// No description provided for @searchActionReport.
  ///
  /// In de, this message translates to:
  /// **'Abwesenheit melden'**
  String get searchActionReport;

  /// No description provided for @searchKeywordsAppearance.
  ///
  /// In de, this message translates to:
  /// **'design theme dunkel hell farbe akzent schrift dark mode'**
  String get searchKeywordsAppearance;

  /// No description provided for @searchKeywordsTimetable.
  ///
  /// In de, this message translates to:
  /// **'stundenplan raster anzeige doppelstunden legende'**
  String get searchKeywordsTimetable;

  /// No description provided for @searchKeywordsNotifications.
  ///
  /// In de, this message translates to:
  /// **'benachrichtigung erinnerung push ton'**
  String get searchKeywordsNotifications;

  /// No description provided for @searchKeywordsData.
  ///
  /// In de, this message translates to:
  /// **'cache export import backup löschen speicher'**
  String get searchKeywordsData;

  /// No description provided for @searchKeywordsGrades.
  ///
  /// In de, this message translates to:
  /// **'noten schnitt rechner gewichtung'**
  String get searchKeywordsGrades;

  /// No description provided for @searchKeywordsAbsences.
  ///
  /// In de, this message translates to:
  /// **'fehlstunden grenze frist entschuldigung'**
  String get searchKeywordsAbsences;

  /// No description provided for @shortcutSearch.
  ///
  /// In de, this message translates to:
  /// **'Suchen'**
  String get shortcutSearch;

  /// No description provided for @homeCustomize.
  ///
  /// In de, this message translates to:
  /// **'Startseite anpassen'**
  String get homeCustomize;

  /// No description provided for @homeCustomizeHint.
  ///
  /// In de, this message translates to:
  /// **'Ziehe die Karten in deine Reihenfolge und blende aus, was du nicht brauchst.'**
  String get homeCustomizeHint;

  /// No description provided for @homeCardNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt & Nächste'**
  String get homeCardNow;

  /// No description provided for @homeCardDay.
  ///
  /// In de, this message translates to:
  /// **'Heute'**
  String get homeCardDay;

  /// No description provided for @homeCardAbsences.
  ///
  /// In de, this message translates to:
  /// **'Fehlstunden'**
  String get homeCardAbsences;

  /// No description provided for @homeCardDue.
  ///
  /// In de, this message translates to:
  /// **'Heute fällig'**
  String get homeCardDue;

  /// No description provided for @homeCardNews.
  ///
  /// In de, this message translates to:
  /// **'Heute an der Schule'**
  String get homeCardNews;

  /// No description provided for @homeCardExams.
  ///
  /// In de, this message translates to:
  /// **'Nächste Prüfung'**
  String get homeCardExams;

  /// No description provided for @homeCardChanges.
  ///
  /// In de, this message translates to:
  /// **'Änderungen'**
  String get homeCardChanges;

  /// No description provided for @homeCardHomework.
  ///
  /// In de, this message translates to:
  /// **'Hausübungen'**
  String get homeCardHomework;

  /// No description provided for @homeCardHolidays.
  ///
  /// In de, this message translates to:
  /// **'Ferien-Countdown'**
  String get homeCardHolidays;

  /// No description provided for @homeCardMessages.
  ///
  /// In de, this message translates to:
  /// **'Ungelesene Nachrichten'**
  String get homeCardMessages;

  /// No description provided for @timetableJumpToDate.
  ///
  /// In de, this message translates to:
  /// **'Datum wählen'**
  String get timetableJumpToDate;

  /// No description provided for @timetableShareImage.
  ///
  /// In de, this message translates to:
  /// **'Woche als Bild teilen'**
  String get timetableShareImage;

  /// No description provided for @timetableShareImageFailed.
  ///
  /// In de, this message translates to:
  /// **'Das Bild konnte nicht erstellt werden.'**
  String get timetableShareImageFailed;

  /// No description provided for @shareLesson.
  ///
  /// In de, this message translates to:
  /// **'Stunde teilen'**
  String get shareLesson;

  /// No description provided for @shareExam.
  ///
  /// In de, this message translates to:
  /// **'Prüfung teilen'**
  String get shareExam;

  /// No description provided for @shareRoom.
  ///
  /// In de, this message translates to:
  /// **'Raum {room}'**
  String shareRoom(String room);

  /// No description provided for @gradesCategoryAverages.
  ///
  /// In de, this message translates to:
  /// **'Schnitt nach Kategorie'**
  String get gradesCategoryAverages;

  /// No description provided for @gradesExportCsv.
  ///
  /// In de, this message translates to:
  /// **'Noten als CSV exportieren'**
  String get gradesExportCsv;

  /// No description provided for @absencesExportCsv.
  ///
  /// In de, this message translates to:
  /// **'Fehlzeiten als CSV exportieren'**
  String get absencesExportCsv;

  /// No description provided for @settingsImportFromFile.
  ///
  /// In de, this message translates to:
  /// **'Aus Datei importieren'**
  String get settingsImportFromFile;

  /// No description provided for @settingsBackup.
  ///
  /// In de, this message translates to:
  /// **'Sicherung (Noten, Planer, Notizen)'**
  String get settingsBackup;

  /// No description provided for @settingsBackupHint.
  ///
  /// In de, this message translates to:
  /// **'Exportiert alles, was nur auf diesem Gerät liegt, als Datei.'**
  String get settingsBackupHint;

  /// No description provided for @settingsBackupExport.
  ///
  /// In de, this message translates to:
  /// **'Sicherung exportieren'**
  String get settingsBackupExport;

  /// No description provided for @settingsBackupImport.
  ///
  /// In de, this message translates to:
  /// **'Sicherung importieren'**
  String get settingsBackupImport;

  /// No description provided for @deviceSyncTitle.
  ///
  /// In de, this message translates to:
  /// **'Geräte synchronisieren'**
  String get deviceSyncTitle;

  /// No description provided for @deviceSyncHint.
  ///
  /// In de, this message translates to:
  /// **'Gleicht Einstellungen, Startseite, Noten, Planer, Notizen und abgehakte Hausübungen zwischen deinen Geräten ab (über Firebase). Zugangsdaten zu WebUntis und Eduvidual bleiben auf dem Gerät.'**
  String get deviceSyncHint;

  /// No description provided for @deviceSyncSignIn.
  ///
  /// In de, this message translates to:
  /// **'Anmelden'**
  String get deviceSyncSignIn;

  /// No description provided for @deviceSyncSignOut.
  ///
  /// In de, this message translates to:
  /// **'Abmelden (Daten bleiben)'**
  String get deviceSyncSignOut;

  /// No description provided for @deviceSyncCreate.
  ///
  /// In de, this message translates to:
  /// **'Konto erstellen'**
  String get deviceSyncCreate;

  /// No description provided for @deviceSyncForgot.
  ///
  /// In de, this message translates to:
  /// **'Passwort vergessen?'**
  String get deviceSyncForgot;

  /// No description provided for @deviceSyncLoginHint.
  ///
  /// In de, this message translates to:
  /// **'Auf allen Geräten mit derselben E-Mail anmelden. Neu hier? Passwort wählen (mind. 6 Zeichen) und „Konto erstellen“.'**
  String get deviceSyncLoginHint;

  /// No description provided for @deviceSyncEmail.
  ///
  /// In de, this message translates to:
  /// **'E-Mail'**
  String get deviceSyncEmail;

  /// No description provided for @deviceSyncPassword.
  ///
  /// In de, this message translates to:
  /// **'Passwort'**
  String get deviceSyncPassword;

  /// No description provided for @deviceSyncRunning.
  ///
  /// In de, this message translates to:
  /// **'Wird abgeglichen …'**
  String get deviceSyncRunning;

  /// No description provided for @deviceSyncNever.
  ///
  /// In de, this message translates to:
  /// **'Noch nicht abgeglichen'**
  String get deviceSyncNever;

  /// No description provided for @deviceSyncLast.
  ///
  /// In de, this message translates to:
  /// **'Abgeglichen um {time}'**
  String deviceSyncLast(String time);

  /// No description provided for @deviceSyncResetSent.
  ///
  /// In de, this message translates to:
  /// **'E-Mail zum Zurücksetzen verschickt.'**
  String get deviceSyncResetSent;

  /// No description provided for @deviceSyncErrorNetwork.
  ///
  /// In de, this message translates to:
  /// **'Keine Verbindung, wird später abgeglichen.'**
  String get deviceSyncErrorNetwork;

  /// No description provided for @deviceSyncErrorCredentials.
  ///
  /// In de, this message translates to:
  /// **'E-Mail oder Passwort stimmt nicht.'**
  String get deviceSyncErrorCredentials;

  /// No description provided for @deviceSyncErrorExists.
  ///
  /// In de, this message translates to:
  /// **'Für diese E-Mail gibt es schon ein Konto: Anmelden.'**
  String get deviceSyncErrorExists;

  /// No description provided for @deviceSyncErrorWeak.
  ///
  /// In de, this message translates to:
  /// **'Das Passwort braucht mindestens 6 Zeichen.'**
  String get deviceSyncErrorWeak;

  /// No description provided for @deviceSyncErrorEmail.
  ///
  /// In de, this message translates to:
  /// **'Ungültige E-Mail-Adresse.'**
  String get deviceSyncErrorEmail;

  /// No description provided for @deviceSyncErrorSignedOut.
  ///
  /// In de, this message translates to:
  /// **'Abgemeldet, bitte neu anmelden.'**
  String get deviceSyncErrorSignedOut;

  /// No description provided for @deviceSyncErrorKeyring.
  ///
  /// In de, this message translates to:
  /// **'Kein Schlüsselbund verfügbar, die Anmeldung kann nicht gespeichert werden.'**
  String get deviceSyncErrorKeyring;

  /// No description provided for @deviceSyncErrorOther.
  ///
  /// In de, this message translates to:
  /// **'Abgleich fehlgeschlagen ({code}).'**
  String deviceSyncErrorOther(String code);

  /// No description provided for @settingsStartTabTasks.
  ///
  /// In de, this message translates to:
  /// **'Planer'**
  String get settingsStartTabTasks;

  /// No description provided for @settingsStartTabMessages.
  ///
  /// In de, this message translates to:
  /// **'Nachrichten'**
  String get settingsStartTabMessages;

  /// No description provided for @settingsStartTabFilter.
  ///
  /// In de, this message translates to:
  /// **'Suche & Filter'**
  String get settingsStartTabFilter;

  /// No description provided for @csvGradesHeader.
  ///
  /// In de, this message translates to:
  /// **'Datum;Fach;Kategorie;Titel;Einschätzung;Ergebnis;Status'**
  String get csvGradesHeader;

  /// No description provided for @csvAbsencesHeader.
  ///
  /// In de, this message translates to:
  /// **'Datum;Von;Bis;Bis Datum;Stunden;Grund;Notiz;Entschuldigt'**
  String get csvAbsencesHeader;

  /// No description provided for @settingsPasteInstead.
  ///
  /// In de, this message translates to:
  /// **'Text einfügen'**
  String get settingsPasteInstead;

  /// No description provided for @settingsImportChoose.
  ///
  /// In de, this message translates to:
  /// **'Datei wählen'**
  String get settingsImportChoose;

  /// No description provided for @reminderBriefingTitle.
  ///
  /// In de, this message translates to:
  /// **'{weekday}: {count, plural, =1{1 Stunde} other{{count} Stunden}}'**
  String reminderBriefingTitle(String weekday, int count);

  /// No description provided for @reminderBriefingAllCancelled.
  ///
  /// In de, this message translates to:
  /// **'{weekday}: Alle Stunden entfallen'**
  String reminderBriefingAllCancelled(String weekday);

  /// No description provided for @reminderBriefingStart.
  ///
  /// In de, this message translates to:
  /// **'Beginn {details}'**
  String reminderBriefingStart(String details);

  /// No description provided for @reminderBriefingCancelled.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Entfall} other{{count} Entfälle}}'**
  String reminderBriefingCancelled(int count);

  /// No description provided for @reminderBriefingChanges.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Änderung} other{{count} Änderungen}}'**
  String reminderBriefingChanges(int count);

  /// No description provided for @reminderBriefingHomework.
  ///
  /// In de, this message translates to:
  /// **'HÜ fällig: {subjects}'**
  String reminderBriefingHomework(String subjects);

  /// No description provided for @reminderBriefingExam.
  ///
  /// In de, this message translates to:
  /// **'Prüfung: {subjects}'**
  String reminderBriefingExam(String subjects);

  /// No description provided for @reminderBriefingTodos.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Aufgabe fällig} other{{count} Aufgaben fällig}}'**
  String reminderBriefingTodos(int count);

  /// No description provided for @reminderNextTitle.
  ///
  /// In de, this message translates to:
  /// **'{subject} in {minutes} min'**
  String reminderNextTitle(String subject, int minutes);

  /// No description provided for @reminderLiveUntil.
  ///
  /// In de, this message translates to:
  /// **'bis {time}'**
  String reminderLiveUntil(String time);

  /// No description provided for @reminderLiveNext.
  ///
  /// In de, this message translates to:
  /// **'danach {lesson}'**
  String reminderLiveNext(String lesson);

  /// No description provided for @reminderExamTomorrow.
  ///
  /// In de, this message translates to:
  /// **'Morgen Prüfung: {subject}'**
  String reminderExamTomorrow(String subject);

  /// No description provided for @reminderExamInDays.
  ///
  /// In de, this message translates to:
  /// **'In {days} Tagen Prüfung: {subject}'**
  String reminderExamInDays(String subject, int days);

  /// No description provided for @reminderHomeworkTitle.
  ///
  /// In de, this message translates to:
  /// **'Morgen fällig: {subjects}'**
  String reminderHomeworkTitle(String subjects);

  /// No description provided for @reminderExcuseTitle.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{Entschuldigung bis morgen abgeben} other{{count} Entschuldigungen bis morgen abgeben}}'**
  String reminderExcuseTitle(int count);

  /// No description provided for @reminderChannelBriefing.
  ///
  /// In de, this message translates to:
  /// **'Morgen-Übersicht'**
  String get reminderChannelBriefing;

  /// No description provided for @reminderChannelLessons.
  ///
  /// In de, this message translates to:
  /// **'Nächste Stunde'**
  String get reminderChannelLessons;

  /// No description provided for @reminderChannelPlanner.
  ///
  /// In de, this message translates to:
  /// **'Prüfungen, HÜ und Aufgaben'**
  String get reminderChannelPlanner;

  /// No description provided for @reminderChannelLive.
  ///
  /// In de, this message translates to:
  /// **'Laufende Stunde'**
  String get reminderChannelLive;

  /// No description provided for @reminderChannelExcuse.
  ///
  /// In de, this message translates to:
  /// **'Entschuldigungsfristen'**
  String get reminderChannelExcuse;

  /// No description provided for @settingsSectionReminders.
  ///
  /// In de, this message translates to:
  /// **'Erinnerungen'**
  String get settingsSectionReminders;

  /// No description provided for @settingsRemindersHint.
  ///
  /// In de, this message translates to:
  /// **'Werden lokal auf diesem Gerät geplant und nach jedem Abgleich aktualisiert.'**
  String get settingsRemindersHint;

  /// No description provided for @settingsRemindersLinuxHint.
  ///
  /// In de, this message translates to:
  /// **'Unter Linux erscheinen Erinnerungen nur, solange Schulpult läuft.'**
  String get settingsRemindersLinuxHint;

  /// No description provided for @settingsRemindBriefing.
  ///
  /// In de, this message translates to:
  /// **'Morgen-Übersicht'**
  String get settingsRemindBriefing;

  /// No description provided for @settingsRemindBriefingHint.
  ///
  /// In de, this message translates to:
  /// **'Stunden, erster Raum, Entfälle, HÜ und Prüfungen des Tages'**
  String get settingsRemindBriefingHint;

  /// No description provided for @settingsRemindAt.
  ///
  /// In de, this message translates to:
  /// **'Um {time}'**
  String settingsRemindAt(String time);

  /// No description provided for @settingsRemindNextLesson.
  ///
  /// In de, this message translates to:
  /// **'Vor jeder Stunde'**
  String get settingsRemindNextLesson;

  /// No description provided for @settingsRemindNextLessonHint.
  ///
  /// In de, this message translates to:
  /// **'{minutes} Minuten vorher, mit Raum'**
  String settingsRemindNextLessonHint(int minutes);

  /// No description provided for @settingsRemindExams.
  ///
  /// In de, this message translates to:
  /// **'Vor Prüfungen'**
  String get settingsRemindExams;

  /// No description provided for @settingsRemindExamDays.
  ///
  /// In de, this message translates to:
  /// **'{days, plural, =1{Am Abend davor} other{{days} Tage vorher}}'**
  String settingsRemindExamDays(int days);

  /// No description provided for @settingsRemindHomework.
  ///
  /// In de, this message translates to:
  /// **'HÜ am Vorabend'**
  String get settingsRemindHomework;

  /// No description provided for @settingsRemindTodos.
  ///
  /// In de, this message translates to:
  /// **'Eigene Aufgaben'**
  String get settingsRemindTodos;

  /// No description provided for @settingsRemindTodosHint.
  ///
  /// In de, this message translates to:
  /// **'Zur Erinnerungszeit der Aufgabe'**
  String get settingsRemindTodosHint;

  /// No description provided for @settingsRemindExcuse.
  ///
  /// In de, this message translates to:
  /// **'Entschuldigungsfrist'**
  String get settingsRemindExcuse;

  /// No description provided for @settingsRemindExcuseHint.
  ///
  /// In de, this message translates to:
  /// **'Am Abend vor Fristende'**
  String get settingsRemindExcuseHint;

  /// No description provided for @settingsRemindEvening.
  ///
  /// In de, this message translates to:
  /// **'Uhrzeit für Abend-Erinnerungen'**
  String get settingsRemindEvening;

  /// No description provided for @settingsLiveLesson.
  ///
  /// In de, this message translates to:
  /// **'Live-Stunde'**
  String get settingsLiveLesson;

  /// No description provided for @settingsLiveLessonHint.
  ///
  /// In de, this message translates to:
  /// **'Laufende Benachrichtigung mit Restzeit und nächster Stunde'**
  String get settingsLiveLessonHint;

  /// No description provided for @settingsRemindTest.
  ///
  /// In de, this message translates to:
  /// **'Test-Erinnerung senden'**
  String get settingsRemindTest;

  /// No description provided for @settingsRemindTestBody.
  ///
  /// In de, this message translates to:
  /// **'So sehen Erinnerungen von Schulpult aus.'**
  String get settingsRemindTestBody;

  /// No description provided for @settingsRemindPlanned.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{Keine Erinnerung geplant} =1{1 Erinnerung geplant} other{{count} Erinnerungen geplant}}'**
  String settingsRemindPlanned(int count);

  /// No description provided for @settingsRemindDaysShort.
  ///
  /// In de, this message translates to:
  /// **'{days, plural, =1{1 Tag} other{{days} Tage}}'**
  String settingsRemindDaysShort(int days);

  /// No description provided for @qrLoginButton.
  ///
  /// In de, this message translates to:
  /// **'Mit QR-Code anmelden'**
  String get qrLoginButton;

  /// No description provided for @qrLoginTitle.
  ///
  /// In de, this message translates to:
  /// **'Anmelden mit QR-Code'**
  String get qrLoginTitle;

  /// No description provided for @qrLoginHint.
  ///
  /// In de, this message translates to:
  /// **'Funktioniert auch bei Schulen mit Microsoft- oder Schul-Login. Öffne WebUntis im Browser: Profil → Freigaben → Datenzugang → „Anzeigen“.'**
  String get qrLoginHint;

  /// No description provided for @qrLoginScan.
  ///
  /// In de, this message translates to:
  /// **'Halte die Kamera auf den QR-Code'**
  String get qrLoginScan;

  /// No description provided for @qrLoginNoCamera.
  ///
  /// In de, this message translates to:
  /// **'Kamera nicht verfügbar – füge stattdessen den Link ein.'**
  String get qrLoginNoCamera;

  /// No description provided for @qrLoginPaste.
  ///
  /// In de, this message translates to:
  /// **'Link einfügen (untis://setschool…)'**
  String get qrLoginPaste;

  /// No description provided for @qrLoginPasteButton.
  ///
  /// In de, this message translates to:
  /// **'Aus Zwischenablage'**
  String get qrLoginPasteButton;

  /// No description provided for @qrLoginInvalid.
  ///
  /// In de, this message translates to:
  /// **'Das ist kein gültiger WebUntis-Zugangscode.'**
  String get qrLoginInvalid;

  /// No description provided for @qrLoginFound.
  ///
  /// In de, this message translates to:
  /// **'{user} bei {school}'**
  String qrLoginFound(String user, String school);

  /// No description provided for @qrLoginSubmit.
  ///
  /// In de, this message translates to:
  /// **'Anmelden'**
  String get qrLoginSubmit;

  /// No description provided for @qrLoginSecretBadge.
  ///
  /// In de, this message translates to:
  /// **'Angemeldet per QR-Code'**
  String get qrLoginSecretBadge;

  /// No description provided for @lockReason.
  ///
  /// In de, this message translates to:
  /// **'Entsperre Schulpult, um deinen Stundenplan zu sehen'**
  String get lockReason;

  /// No description provided for @lockTitle.
  ///
  /// In de, this message translates to:
  /// **'Schulpult ist gesperrt'**
  String get lockTitle;

  /// No description provided for @lockHint.
  ///
  /// In de, this message translates to:
  /// **'Mit Fingerabdruck, Gesicht oder Geräte-PIN entsperren.'**
  String get lockHint;

  /// No description provided for @lockFailed.
  ///
  /// In de, this message translates to:
  /// **'Nicht entsperrt. Versuch es noch einmal.'**
  String get lockFailed;

  /// No description provided for @lockUnlock.
  ///
  /// In de, this message translates to:
  /// **'Entsperren'**
  String get lockUnlock;

  /// No description provided for @accentIndigo.
  ///
  /// In de, this message translates to:
  /// **'Indigo'**
  String get accentIndigo;

  /// No description provided for @accentBlue.
  ///
  /// In de, this message translates to:
  /// **'Blau'**
  String get accentBlue;

  /// No description provided for @accentTeal.
  ///
  /// In de, this message translates to:
  /// **'Türkis'**
  String get accentTeal;

  /// No description provided for @accentGreen.
  ///
  /// In de, this message translates to:
  /// **'Grün'**
  String get accentGreen;

  /// No description provided for @accentOrange.
  ///
  /// In de, this message translates to:
  /// **'Orange'**
  String get accentOrange;

  /// No description provided for @accentPink.
  ///
  /// In de, this message translates to:
  /// **'Pink'**
  String get accentPink;

  /// No description provided for @accentSystem.
  ///
  /// In de, this message translates to:
  /// **'Systemfarbe'**
  String get accentSystem;

  /// No description provided for @accentSystemHint.
  ///
  /// In de, this message translates to:
  /// **'Passt sich deinem Hintergrundbild bzw. der Systemakzentfarbe an.'**
  String get accentSystemHint;

  /// No description provided for @accentCustom.
  ///
  /// In de, this message translates to:
  /// **'Eigene Farbe'**
  String get accentCustom;

  /// No description provided for @accentHue.
  ///
  /// In de, this message translates to:
  /// **'Farbton'**
  String get accentHue;

  /// No description provided for @settingsAmoled.
  ///
  /// In de, this message translates to:
  /// **'Reines Schwarz'**
  String get settingsAmoled;

  /// No description provided for @settingsAmoledHint.
  ///
  /// In de, this message translates to:
  /// **'Dunkles Design mit schwarzem Hintergrund, spart Akku bei OLED-Displays.'**
  String get settingsAmoledHint;

  /// No description provided for @settingsReduceMotion.
  ///
  /// In de, this message translates to:
  /// **'Bewegung reduzieren'**
  String get settingsReduceMotion;

  /// No description provided for @settingsReduceMotionHint.
  ///
  /// In de, this message translates to:
  /// **'Schaltet Animationen und Seitenübergänge ab.'**
  String get settingsReduceMotionHint;

  /// No description provided for @settingsHaptics.
  ///
  /// In de, this message translates to:
  /// **'Haptisches Feedback'**
  String get settingsHaptics;

  /// No description provided for @settingsHapticsHint.
  ///
  /// In de, this message translates to:
  /// **'Kurze Vibration beim Abhaken und Umschalten.'**
  String get settingsHapticsHint;

  /// No description provided for @settingsSectionSecurity.
  ///
  /// In de, this message translates to:
  /// **'Sicherheit'**
  String get settingsSectionSecurity;

  /// No description provided for @settingsAppLock.
  ///
  /// In de, this message translates to:
  /// **'App-Sperre'**
  String get settingsAppLock;

  /// No description provided for @settingsAppLockHint.
  ///
  /// In de, this message translates to:
  /// **'Beim Öffnen Fingerabdruck, Gesicht oder Geräte-PIN abfragen.'**
  String get settingsAppLockHint;

  /// No description provided for @settingsAppLockUnavailable.
  ///
  /// In de, this message translates to:
  /// **'Richte zuerst eine Bildschirmsperre auf diesem Gerät ein.'**
  String get settingsAppLockUnavailable;

  /// No description provided for @settingsAppLockAfter.
  ///
  /// In de, this message translates to:
  /// **'Sperren nach'**
  String get settingsAppLockAfter;

  /// No description provided for @settingsAppLockImmediately.
  ///
  /// In de, this message translates to:
  /// **'Sofort'**
  String get settingsAppLockImmediately;

  /// No description provided for @settingsAppLockMinutes.
  ///
  /// In de, this message translates to:
  /// **'{minutes} min'**
  String settingsAppLockMinutes(int minutes);

  /// No description provided for @settingsAppLockConfirm.
  ///
  /// In de, this message translates to:
  /// **'Bestätige, um die App-Sperre einzuschalten'**
  String get settingsAppLockConfirm;

  /// No description provided for @commonOfflineRetry.
  ///
  /// In de, this message translates to:
  /// **'Offline. Tippen, um es erneut zu versuchen.'**
  String get commonOfflineRetry;

  /// No description provided for @offlineStaleHint.
  ///
  /// In de, this message translates to:
  /// **'Du warst länger offline – Daten könnten veraltet sein.'**
  String get offlineStaleHint;

  /// No description provided for @offlineSyncNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt synchronisieren'**
  String get offlineSyncNow;

  /// No description provided for @widgetMinutesLeft.
  ///
  /// In de, this message translates to:
  /// **'noch {minutes} min'**
  String widgetMinutesLeft(int minutes);

  /// No description provided for @widgetNowLabel.
  ///
  /// In de, this message translates to:
  /// **'Jetzt'**
  String get widgetNowLabel;

  /// No description provided for @widgetThenLabel.
  ///
  /// In de, this message translates to:
  /// **'Danach'**
  String get widgetThenLabel;

  /// No description provided for @widgetFreeNow.
  ///
  /// In de, this message translates to:
  /// **'Gerade frei'**
  String get widgetFreeNow;

  /// No description provided for @widgetAgendaTitle.
  ///
  /// In de, this message translates to:
  /// **'Prüfungen & HÜ'**
  String get widgetAgendaTitle;

  /// No description provided for @widgetAgendaExams.
  ///
  /// In de, this message translates to:
  /// **'Prüfungen'**
  String get widgetAgendaExams;

  /// No description provided for @widgetAgendaHomework.
  ///
  /// In de, this message translates to:
  /// **'Hausübungen'**
  String get widgetAgendaHomework;

  /// No description provided for @widgetAgendaNoExams.
  ///
  /// In de, this message translates to:
  /// **'Keine Prüfungen in Sicht'**
  String get widgetAgendaNoExams;

  /// No description provided for @widgetAgendaNoHomework.
  ///
  /// In de, this message translates to:
  /// **'Alles erledigt'**
  String get widgetAgendaNoHomework;

  /// No description provided for @shortcutTimetable.
  ///
  /// In de, this message translates to:
  /// **'Stundenplan'**
  String get shortcutTimetable;

  /// No description provided for @shortcutNewTask.
  ///
  /// In de, this message translates to:
  /// **'Neue Aufgabe'**
  String get shortcutNewTask;

  /// No description provided for @shortcutPrintExcuse.
  ///
  /// In de, this message translates to:
  /// **'Entschuldigung drucken'**
  String get shortcutPrintExcuse;

  /// No description provided for @menuGo.
  ///
  /// In de, this message translates to:
  /// **'Gehe zu'**
  String get menuGo;

  /// No description provided for @menuWindow.
  ///
  /// In de, this message translates to:
  /// **'Fenster'**
  String get menuWindow;

  /// No description provided for @menuSearch.
  ///
  /// In de, this message translates to:
  /// **'Suchen …'**
  String get menuSearch;

  /// No description provided for @menuSettings.
  ///
  /// In de, this message translates to:
  /// **'Einstellungen …'**
  String get menuSettings;

  /// No description provided for @menuRefresh.
  ///
  /// In de, this message translates to:
  /// **'Aktualisieren'**
  String get menuRefresh;

  /// No description provided for @errorKeychain.
  ///
  /// In de, this message translates to:
  /// **'Kein Schlüsselbund gefunden. Installiere z. B. gnome-keyring oder KWallet und starte Schulpult neu, damit deine Anmeldung sicher gespeichert werden kann.'**
  String get errorKeychain;

  /// No description provided for @reminderBriefingEduvidual.
  ///
  /// In de, this message translates to:
  /// **'Eduvidual: {names}'**
  String reminderBriefingEduvidual(String names);

  /// No description provided for @reminderEduvidualTitle.
  ///
  /// In de, this message translates to:
  /// **'Morgen fällig: {name}'**
  String reminderEduvidualTitle(String name);

  /// No description provided for @reminderEduvidualSoonTitle.
  ///
  /// In de, this message translates to:
  /// **'In 2 Stunden fällig: {name}'**
  String reminderEduvidualSoonTitle(String name);

  /// No description provided for @eduvidualDueAt.
  ///
  /// In de, this message translates to:
  /// **'fällig {date}'**
  String eduvidualDueAt(String date);

  /// No description provided for @eduvidualTitle.
  ///
  /// In de, this message translates to:
  /// **'Eduvidual'**
  String get eduvidualTitle;

  /// No description provided for @eduvidualConnect.
  ///
  /// In de, this message translates to:
  /// **'Mit Eduvidual verbinden'**
  String get eduvidualConnect;

  /// No description provided for @eduvidualConnectHint.
  ///
  /// In de, this message translates to:
  /// **'Abgaben, Fristen, Kurse und Bewertungen aus Eduvidual direkt in Schulpult, mit Erinnerungen und offline verfügbar. Dein Passwort bleibt verschlüsselt im Schlüsselbund des Geräts, damit du dich nie erneut anmelden musst.'**
  String get eduvidualConnectHint;

  /// No description provided for @eduvidualUsername.
  ///
  /// In de, this message translates to:
  /// **'Benutzername oder E-Mail'**
  String get eduvidualUsername;

  /// No description provided for @eduvidualPassword.
  ///
  /// In de, this message translates to:
  /// **'Eduvidual-Passwort'**
  String get eduvidualPassword;

  /// No description provided for @eduvidualSsoHint.
  ///
  /// In de, this message translates to:
  /// **'Das klappt nur mit einem eigenen Eduvidual-Passwort. Meldest du dich ausschließlich über das Bildungsportal an, folgt die Anmeldung im Browser in einem späteren Update.'**
  String get eduvidualSsoHint;

  /// No description provided for @eduvidualConnected.
  ///
  /// In de, this message translates to:
  /// **'Verbunden als {name}'**
  String eduvidualConnected(String name);

  /// No description provided for @eduvidualNotConnected.
  ///
  /// In de, this message translates to:
  /// **'Nicht verbunden'**
  String get eduvidualNotConnected;

  /// No description provided for @eduvidualDisconnect.
  ///
  /// In de, this message translates to:
  /// **'Trennen'**
  String get eduvidualDisconnect;

  /// No description provided for @eduvidualDisconnectConfirm.
  ///
  /// In de, this message translates to:
  /// **'Eduvidual trennen? Die gespeicherten Eduvidual-Daten werden gelöscht, deine Häkchen bleiben.'**
  String get eduvidualDisconnectConfirm;

  /// No description provided for @eduvidualReconnect.
  ///
  /// In de, this message translates to:
  /// **'Neu verbinden'**
  String get eduvidualReconnect;

  /// No description provided for @eduvidualSyncNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt abgleichen'**
  String get eduvidualSyncNow;

  /// No description provided for @eduvidualLastSync.
  ///
  /// In de, this message translates to:
  /// **'Zuletzt abgeglichen {time}'**
  String eduvidualLastSync(String time);

  /// No description provided for @eduvidualNeverSynced.
  ///
  /// In de, this message translates to:
  /// **'Noch nicht abgeglichen'**
  String get eduvidualNeverSynced;

  /// No description provided for @eduvidualErrorAuth.
  ///
  /// In de, this message translates to:
  /// **'Eduvidual hat die Anmeldung abgelehnt. Bitte neu verbinden.'**
  String get eduvidualErrorAuth;

  /// No description provided for @eduvidualErrorUnavailable.
  ///
  /// In de, this message translates to:
  /// **'Eduvidual erlaubt für dieses Konto keinen App-Zugriff.'**
  String get eduvidualErrorUnavailable;

  /// No description provided for @eduvidualErrorMaintenance.
  ///
  /// In de, this message translates to:
  /// **'Eduvidual wird gerade gewartet. Versuch es später noch einmal.'**
  String get eduvidualErrorMaintenance;

  /// No description provided for @eduvidualErrorNetwork.
  ///
  /// In de, this message translates to:
  /// **'Keine Verbindung zu Eduvidual. Es werden gespeicherte Daten angezeigt.'**
  String get eduvidualErrorNetwork;

  /// No description provided for @eduvidualStateOpen.
  ///
  /// In de, this message translates to:
  /// **'Offen'**
  String get eduvidualStateOpen;

  /// No description provided for @eduvidualStateDraft.
  ///
  /// In de, this message translates to:
  /// **'Entwurf'**
  String get eduvidualStateDraft;

  /// No description provided for @eduvidualStateSubmitted.
  ///
  /// In de, this message translates to:
  /// **'Abgegeben'**
  String get eduvidualStateSubmitted;

  /// No description provided for @eduvidualStateReopened.
  ///
  /// In de, this message translates to:
  /// **'Überarbeiten'**
  String get eduvidualStateReopened;

  /// No description provided for @eduvidualGrade.
  ///
  /// In de, this message translates to:
  /// **'Bewertung: {grade}'**
  String eduvidualGrade(String grade);

  /// No description provided for @eduvidualFeedback.
  ///
  /// In de, this message translates to:
  /// **'Feedback'**
  String get eduvidualFeedback;

  /// No description provided for @eduvidualNoDeadline.
  ///
  /// In de, this message translates to:
  /// **'Ohne Frist'**
  String get eduvidualNoDeadline;

  /// No description provided for @eduvidualCutoff.
  ///
  /// In de, this message translates to:
  /// **'Letzte Abgabe {date}'**
  String eduvidualCutoff(String date);

  /// No description provided for @eduvidualOpen.
  ///
  /// In de, this message translates to:
  /// **'In Eduvidual öffnen'**
  String get eduvidualOpen;

  /// No description provided for @eduvidualOtherDeadlines.
  ///
  /// In de, this message translates to:
  /// **'Weitere Fristen'**
  String get eduvidualOtherDeadlines;

  /// No description provided for @examsEduvidualQuizzes.
  ///
  /// In de, this message translates to:
  /// **'Tests auf Eduvidual'**
  String get examsEduvidualQuizzes;

  /// No description provided for @homeworkConnectEduvidual.
  ///
  /// In de, this message translates to:
  /// **'Eduvidual-Abgaben auch hier zeigen'**
  String get homeworkConnectEduvidual;

  /// No description provided for @eduvidualCourses.
  ///
  /// In de, this message translates to:
  /// **'Kurse'**
  String get eduvidualCourses;

  /// No description provided for @eduvidualCoursesEmpty.
  ///
  /// In de, this message translates to:
  /// **'Keine laufenden Kurse'**
  String get eduvidualCoursesEmpty;

  /// No description provided for @eduvidualCourseProgress.
  ///
  /// In de, this message translates to:
  /// **'{percent} % erledigt'**
  String eduvidualCourseProgress(int percent);

  /// No description provided for @eduvidualCourseEmpty.
  ///
  /// In de, this message translates to:
  /// **'Dieser Kurs hat keine sichtbaren Inhalte.'**
  String get eduvidualCourseEmpty;

  /// No description provided for @eduvidualDoneHint.
  ///
  /// In de, this message translates to:
  /// **'Erledigt ist die Aufgabe erst, wenn deine Abgabe auf Eduvidual eingereicht ist.'**
  String get eduvidualDoneHint;

  /// No description provided for @homeCardEduvidual.
  ///
  /// In de, this message translates to:
  /// **'Eduvidual-Abgaben'**
  String get homeCardEduvidual;

  /// No description provided for @eduvidualDocsTitle.
  ///
  /// In de, this message translates to:
  /// **'Unterlagen-Ordner'**
  String get eduvidualDocsTitle;

  /// No description provided for @eduvidualDocsHint.
  ///
  /// In de, this message translates to:
  /// **'Lädt die Dateien aller Kurse in einen Ordner, sortiert nach Schuljahr, Kurs und Abschnitt (etwa 2026-27 › DBI › 01 Woche 1). Seiten, Texte und Links werden als .md gespeichert. Läuft bei offener App höchstens alle 3 Stunden nach einem Abgleich, löscht nie etwas.'**
  String get eduvidualDocsHint;

  /// No description provided for @eduvidualDocsChoose.
  ///
  /// In de, this message translates to:
  /// **'Ordner wählen'**
  String get eduvidualDocsChoose;

  /// No description provided for @eduvidualDocsNone.
  ///
  /// In de, this message translates to:
  /// **'Kein Ordner gewählt'**
  String get eduvidualDocsNone;

  /// No description provided for @eduvidualDocsSyncNow.
  ///
  /// In de, this message translates to:
  /// **'Unterlagen jetzt laden'**
  String get eduvidualDocsSyncNow;

  /// No description provided for @eduvidualDocsRemove.
  ///
  /// In de, this message translates to:
  /// **'Nicht mehr synchronisieren'**
  String get eduvidualDocsRemove;

  /// No description provided for @eduvidualDocsOpen.
  ///
  /// In de, this message translates to:
  /// **'Ordner öffnen'**
  String get eduvidualDocsOpen;

  /// No description provided for @filesNoApp.
  ///
  /// In de, this message translates to:
  /// **'Keine App auf diesem Gerät kann diese Datei öffnen.'**
  String get filesNoApp;

  /// No description provided for @materialsConnectTitle.
  ///
  /// In de, this message translates to:
  /// **'Unterlagen aus Eduvidual'**
  String get materialsConnectTitle;

  /// No description provided for @materialsConnectHint.
  ///
  /// In de, this message translates to:
  /// **'Verbinde Eduvidual, dann findest du hier die Dateien und Links deiner Kurse – nach Fach sortiert.'**
  String get materialsConnectHint;

  /// No description provided for @materialsEmpty.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Unterlagen'**
  String get materialsEmpty;

  /// No description provided for @materialsEmptyHint.
  ///
  /// In de, this message translates to:
  /// **'Schulpult holt die Kursinhalte beim nächsten Abgleich.'**
  String get materialsEmptyHint;

  /// No description provided for @materialsCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{Keine Unterlagen} =1{1 Unterlage} other{{count} Unterlagen}}'**
  String materialsCount(int count);

  /// No description provided for @materialsNewCount.
  ///
  /// In de, this message translates to:
  /// **'{count} neu'**
  String materialsNewCount(int count);

  /// No description provided for @materialsNew.
  ///
  /// In de, this message translates to:
  /// **'neu'**
  String get materialsNew;

  /// No description provided for @materialsOtherCourses.
  ///
  /// In de, this message translates to:
  /// **'Weitere Kurse'**
  String get materialsOtherCourses;

  /// No description provided for @materialsAllSubjects.
  ///
  /// In de, this message translates to:
  /// **'Alle Fächer'**
  String get materialsAllSubjects;

  /// No description provided for @materialsNone.
  ///
  /// In de, this message translates to:
  /// **'In diesem Kurs liegen keine Dateien oder Links.'**
  String get materialsNone;

  /// No description provided for @materialsOffline.
  ///
  /// In de, this message translates to:
  /// **'Offline nicht verfügbar'**
  String get materialsOffline;

  /// No description provided for @materialsSaved.
  ///
  /// In de, this message translates to:
  /// **'Auf dem Gerät gespeichert'**
  String get materialsSaved;

  /// No description provided for @materialsLargeTitle.
  ///
  /// In de, this message translates to:
  /// **'Große Datei'**
  String get materialsLargeTitle;

  /// No description provided for @materialsLargeBody.
  ///
  /// In de, this message translates to:
  /// **'Diese Datei ist {size} groß. Trotzdem laden?'**
  String materialsLargeBody(String size);

  /// No description provided for @materialsDownload.
  ///
  /// In de, this message translates to:
  /// **'Laden'**
  String get materialsDownload;

  /// No description provided for @materialsAll.
  ///
  /// In de, this message translates to:
  /// **'Alle Unterlagen ({count})'**
  String materialsAll(int count);

  /// No description provided for @materialsStorage.
  ///
  /// In de, this message translates to:
  /// **'Geladene Unterlagen'**
  String get materialsStorage;

  /// No description provided for @materialsStorageEmpty.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Dateien auf diesem Gerät'**
  String get materialsStorageEmpty;

  /// No description provided for @materialsStorageClear.
  ///
  /// In de, this message translates to:
  /// **'Leeren'**
  String get materialsStorageClear;

  /// No description provided for @eduvidualDocsResult.
  ///
  /// In de, this message translates to:
  /// **'{files} Dateien und {notes} Notizen neu, {unchanged} aktuell'**
  String eduvidualDocsResult(int files, int notes, int unchanged);

  /// No description provided for @eduvidualDocsFailed.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Datei konnte nicht geladen werden} other{{count} Dateien konnten nicht geladen werden}}'**
  String eduvidualDocsFailed(int count);

  /// No description provided for @eduvidualDocsSkipped.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Datei übersprungen (zu groß)} other{{count} Dateien übersprungen (zu groß)}}'**
  String eduvidualDocsSkipped(int count);

  /// No description provided for @eduvidualDocsLimit.
  ///
  /// In de, this message translates to:
  /// **'Größenlimit pro Datei'**
  String get eduvidualDocsLimit;

  /// No description provided for @eduvidualDocsLimitNone.
  ///
  /// In de, this message translates to:
  /// **'Ohne'**
  String get eduvidualDocsLimitNone;

  /// No description provided for @eduvidualDocsChooseAgain.
  ///
  /// In de, this message translates to:
  /// **'Ordner neu wählen'**
  String get eduvidualDocsChooseAgain;

  /// No description provided for @eduvidualDocsNoAccess.
  ///
  /// In de, this message translates to:
  /// **'Schulpult darf diesen Ordner nicht mehr verwenden.'**
  String get eduvidualDocsNoAccess;

  /// No description provided for @eduvidualDocsNotWritable.
  ///
  /// In de, this message translates to:
  /// **'In diesen Ordner kann Schulpult nicht schreiben. Cloud-Ordner wie Drive gehen oft nicht, ein Ordner im internen Speicher schon.'**
  String get eduvidualDocsNotWritable;

  /// No description provided for @eduvidualDocsNeedsDesktop.
  ///
  /// In de, this message translates to:
  /// **'Abgleich nur am Monitor oder auf dem Chromebook bzw. Googlebook.'**
  String get eduvidualDocsNeedsDesktop;

  /// No description provided for @eduvidualDocsInternal.
  ///
  /// In de, this message translates to:
  /// **'Interner Speicher'**
  String get eduvidualDocsInternal;

  /// No description provided for @eduvidualDocsPicked.
  ///
  /// In de, this message translates to:
  /// **'Über Android gewählter Ordner'**
  String get eduvidualDocsPicked;

  /// No description provided for @eduvidualDocsOfferTitle.
  ///
  /// In de, this message translates to:
  /// **'Unterlagen als Ordner synchronisieren?'**
  String get eduvidualDocsOfferTitle;

  /// No description provided for @eduvidualDocsOfferDefault.
  ///
  /// In de, this message translates to:
  /// **'Schulpult legt die Dateien deiner Kurse unter Dokumente › Schulpult ab, sortiert nach Schuljahr, Kurs und Abschnitt, und hält den Ordner aktuell.'**
  String get eduvidualDocsOfferDefault;

  /// No description provided for @eduvidualDocsOfferPick.
  ///
  /// In de, this message translates to:
  /// **'Schulpult legt die Dateien deiner Kurse in einen Ordner deiner Wahl, sortiert nach Schuljahr, Kurs und Abschnitt, und hält ihn aktuell.'**
  String get eduvidualDocsOfferPick;

  /// No description provided for @eduvidualDocsOfferSetUp.
  ///
  /// In de, this message translates to:
  /// **'Einrichten'**
  String get eduvidualDocsOfferSetUp;

  /// No description provided for @eduvidualDocsOfferOther.
  ///
  /// In de, this message translates to:
  /// **'Anderen Ordner wählen'**
  String get eduvidualDocsOfferOther;

  /// No description provided for @eduvidualDocsOfferLater.
  ///
  /// In de, this message translates to:
  /// **'Nicht jetzt'**
  String get eduvidualDocsOfferLater;

  /// No description provided for @trayOpen.
  ///
  /// In de, this message translates to:
  /// **'Öffnen'**
  String get trayOpen;

  /// No description provided for @trayQuit.
  ///
  /// In de, this message translates to:
  /// **'Beenden'**
  String get trayQuit;

  /// No description provided for @trayHint.
  ///
  /// In de, this message translates to:
  /// **'Schulpult läuft im Infobereich weiter. Beenden kannst du es über das Symbol dort.'**
  String get trayHint;

  /// No description provided for @trayAutostart.
  ///
  /// In de, this message translates to:
  /// **'Mit Windows starten'**
  String get trayAutostart;

  /// No description provided for @settingsAutostartHint.
  ///
  /// In de, this message translates to:
  /// **'Startet nach der Anmeldung unsichtbar im Infobereich, damit Erinnerungen und Abgleich laufen.'**
  String get settingsAutostartHint;

  /// No description provided for @updateHintWindowsAuto.
  ///
  /// In de, this message translates to:
  /// **'Schulpult lädt das Update, installiert es und startet neu.'**
  String get updateHintWindowsAuto;

  /// No description provided for @updateDownloading.
  ///
  /// In de, this message translates to:
  /// **'Update wird geladen'**
  String get updateDownloading;

  /// No description provided for @updateRestarting.
  ///
  /// In de, this message translates to:
  /// **'Schulpult wird aktualisiert und startet gleich neu.'**
  String get updateRestarting;

  /// No description provided for @absencesColDate.
  ///
  /// In de, this message translates to:
  /// **'Datum'**
  String get absencesColDate;

  /// No description provided for @absencesColLessons.
  ///
  /// In de, this message translates to:
  /// **'Stunden'**
  String get absencesColLessons;

  /// No description provided for @absencesColTime.
  ///
  /// In de, this message translates to:
  /// **'Zeit'**
  String get absencesColTime;

  /// No description provided for @absencesColReason.
  ///
  /// In de, this message translates to:
  /// **'Grund'**
  String get absencesColReason;

  /// No description provided for @absencesColStatus.
  ///
  /// In de, this message translates to:
  /// **'Status'**
  String get absencesColStatus;

  /// No description provided for @eduvidualNotifications.
  ///
  /// In de, this message translates to:
  /// **'Mitteilungen'**
  String get eduvidualNotifications;

  /// No description provided for @eduvidualNotificationsEmpty.
  ///
  /// In de, this message translates to:
  /// **'Keine Mitteilungen'**
  String get eduvidualNotificationsEmpty;

  /// No description provided for @eduvidualUpcoming.
  ///
  /// In de, this message translates to:
  /// **'Termine'**
  String get eduvidualUpcoming;

  /// No description provided for @eduvidualUpcomingEmpty.
  ///
  /// In de, this message translates to:
  /// **'Keine anstehenden Termine'**
  String get eduvidualUpcomingEmpty;

  /// No description provided for @eduvidualShowAll.
  ///
  /// In de, this message translates to:
  /// **'Alle'**
  String get eduvidualShowAll;

  /// No description provided for @eduvidualTabContent.
  ///
  /// In de, this message translates to:
  /// **'Inhalt'**
  String get eduvidualTabContent;

  /// No description provided for @eduvidualTabForums.
  ///
  /// In de, this message translates to:
  /// **'Foren'**
  String get eduvidualTabForums;

  /// No description provided for @eduvidualTabGrades.
  ///
  /// In de, this message translates to:
  /// **'Noten'**
  String get eduvidualTabGrades;

  /// No description provided for @eduvidualForumsEmpty.
  ///
  /// In de, this message translates to:
  /// **'Dieser Kurs hat keine Foren.'**
  String get eduvidualForumsEmpty;

  /// No description provided for @eduvidualDiscussionsEmpty.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Beiträge'**
  String get eduvidualDiscussionsEmpty;

  /// No description provided for @eduvidualPinned.
  ///
  /// In de, this message translates to:
  /// **'Angeheftet'**
  String get eduvidualPinned;

  /// No description provided for @eduvidualGradesEmpty.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Bewertungen'**
  String get eduvidualGradesEmpty;

  /// No description provided for @eduvidualGradeTotal.
  ///
  /// In de, this message translates to:
  /// **'Kursgesamt'**
  String get eduvidualGradeTotal;

  /// No description provided for @eduvidualQuizOpen.
  ///
  /// In de, this message translates to:
  /// **'Test im Browser öffnen'**
  String get eduvidualQuizOpen;

  /// No description provided for @eduvidualQuizAttempts.
  ///
  /// In de, this message translates to:
  /// **'Deine Versuche'**
  String get eduvidualQuizAttempts;

  /// No description provided for @eduvidualQuizNoAttempts.
  ///
  /// In de, this message translates to:
  /// **'Noch kein Versuch'**
  String get eduvidualQuizNoAttempts;

  /// No description provided for @eduvidualQuizInProgress.
  ///
  /// In de, this message translates to:
  /// **'Läuft noch'**
  String get eduvidualQuizInProgress;

  /// No description provided for @eduvidualNotFound.
  ///
  /// In de, this message translates to:
  /// **'Nicht gefunden. Offline ist es vielleicht noch nicht geladen.'**
  String get eduvidualNotFound;

  /// No description provided for @eduvidualReplies.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Antwort} other{{count} Antworten}}'**
  String eduvidualReplies(int count);

  /// No description provided for @eduvidualQuizAttempt.
  ///
  /// In de, this message translates to:
  /// **'Versuch {number}'**
  String eduvidualQuizAttempt(int number);

  /// No description provided for @eduvidualQuizTimeLimit.
  ///
  /// In de, this message translates to:
  /// **'Zeitlimit {minutes} min'**
  String eduvidualQuizTimeLimit(int minutes);

  /// No description provided for @eduvidualQuizAllowed.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Versuch erlaubt} other{{count} Versuche erlaubt}}'**
  String eduvidualQuizAllowed(int count);

  /// No description provided for @eduvidualQuizCloses.
  ///
  /// In de, this message translates to:
  /// **'Schließt {date}'**
  String eduvidualQuizCloses(String date);

  /// No description provided for @eduvidualQuizPoints.
  ///
  /// In de, this message translates to:
  /// **'{points} Punkte'**
  String eduvidualQuizPoints(String points);

  /// No description provided for @eduvidualSubmissionEdit.
  ///
  /// In de, this message translates to:
  /// **'Abgabe bearbeiten'**
  String get eduvidualSubmissionEdit;

  /// No description provided for @eduvidualSubmissionText.
  ///
  /// In de, this message translates to:
  /// **'Online-Text'**
  String get eduvidualSubmissionText;

  /// No description provided for @eduvidualSubmissionFiles.
  ///
  /// In de, this message translates to:
  /// **'Dateien'**
  String get eduvidualSubmissionFiles;

  /// No description provided for @eduvidualAddFile.
  ///
  /// In de, this message translates to:
  /// **'Datei hinzufügen'**
  String get eduvidualAddFile;

  /// No description provided for @eduvidualSaveDraft.
  ///
  /// In de, this message translates to:
  /// **'Als Entwurf speichern'**
  String get eduvidualSaveDraft;

  /// No description provided for @eduvidualHandIn.
  ///
  /// In de, this message translates to:
  /// **'Abgeben'**
  String get eduvidualHandIn;

  /// No description provided for @eduvidualHandInConfirmTitle.
  ///
  /// In de, this message translates to:
  /// **'Wirklich abgeben?'**
  String get eduvidualHandInConfirmTitle;

  /// No description provided for @eduvidualHandInConfirm.
  ///
  /// In de, this message translates to:
  /// **'Deine Abgabe geht an die Lehrkraft. Danach kannst du sie meist nicht mehr ändern.'**
  String get eduvidualHandInConfirm;

  /// No description provided for @eduvidualStatement.
  ///
  /// In de, this message translates to:
  /// **'Ich bestätige, dass diese Abgabe meine eigene Arbeit ist.'**
  String get eduvidualStatement;

  /// No description provided for @eduvidualSubmissionLocked.
  ///
  /// In de, this message translates to:
  /// **'Diese Abgabe kann gerade nicht geändert werden.'**
  String get eduvidualSubmissionLocked;

  /// No description provided for @eduvidualSaved.
  ///
  /// In de, this message translates to:
  /// **'Gespeichert'**
  String get eduvidualSaved;

  /// No description provided for @eduvidualHandedIn.
  ///
  /// In de, this message translates to:
  /// **'Abgegeben'**
  String get eduvidualHandedIn;

  /// No description provided for @eduvidualOfflineDraft.
  ///
  /// In de, this message translates to:
  /// **'Zum Speichern in Eduvidual brauchst du Internet. Dein Text bleibt bis dahin auf dem Gerät.'**
  String get eduvidualOfflineDraft;

  /// No description provided for @eduvidualReply.
  ///
  /// In de, this message translates to:
  /// **'Antworten'**
  String get eduvidualReply;

  /// No description provided for @eduvidualSend.
  ///
  /// In de, this message translates to:
  /// **'Senden'**
  String get eduvidualSend;

  /// No description provided for @eduvidualNewDiscussion.
  ///
  /// In de, this message translates to:
  /// **'Neues Thema'**
  String get eduvidualNewDiscussion;

  /// No description provided for @eduvidualSubject.
  ///
  /// In de, this message translates to:
  /// **'Betreff'**
  String get eduvidualSubject;

  /// No description provided for @eduvidualMessage.
  ///
  /// In de, this message translates to:
  /// **'Nachricht'**
  String get eduvidualMessage;

  /// No description provided for @eduvidualUnread.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{Keine neuen Mitteilungen} =1{1 neue Mitteilung} other{{count} neue Mitteilungen}}'**
  String eduvidualUnread(int count);

  /// No description provided for @eduvidualOverviewHint.
  ///
  /// In de, this message translates to:
  /// **'Kurse, Foren und Noten'**
  String get eduvidualOverviewHint;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
