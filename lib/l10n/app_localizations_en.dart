// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Schulpult';

  @override
  String get appTagline => 'Your timetable. Clear, fast, everywhere.';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonClose => 'Close';

  @override
  String get commonBack => 'Back';

  @override
  String get commonNext => 'Next';

  @override
  String get commonDone => 'Done';

  @override
  String get commonRetry => 'Try again';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonAdd => 'Add';

  @override
  String get commonReset => 'Reset';

  @override
  String get commonSkip => 'Skip';

  @override
  String get commonDetails => 'Details';

  @override
  String get commonShare => 'Share';

  @override
  String get commonToday => 'Today';

  @override
  String get commonTomorrow => 'Tomorrow';

  @override
  String get commonYesterday => 'Yesterday';

  @override
  String get commonNow => 'Now';

  @override
  String get commonNone => 'None';

  @override
  String get commonUnknown => 'Unknown';

  @override
  String get commonAutomatic => 'Automatic';

  @override
  String get commonOn => 'On';

  @override
  String get commonOff => 'Off';

  @override
  String get commonSearch => 'Search';

  @override
  String get commonLoading => 'Loading …';

  @override
  String get commonOffline => 'Offline';

  @override
  String get commonMore => 'More';

  @override
  String get commonOk => 'OK';

  @override
  String get commonYes => 'Yes';

  @override
  String get commonNo => 'No';

  @override
  String commonMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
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
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String commonDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String commonInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count days',
      one: 'tomorrow',
      zero: 'today',
    );
    return '$_temp0';
  }

  @override
  String commonDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: 'yesterday',
      zero: 'today',
    );
    return '$_temp0';
  }

  @override
  String commonLastSynced(String time) {
    return 'Updated $time';
  }

  @override
  String get commonNeverSynced => 'Not synced yet';

  @override
  String commonPeriodRange(int from, int to) {
    return 'Periods $from–$to';
  }

  @override
  String commonPeriodSingle(int number) {
    return 'Period $number';
  }

  @override
  String get navHome => 'Home';

  @override
  String get navTimetable => 'Timetable';

  @override
  String get navGrades => 'Grades';

  @override
  String get navAbsences => 'Absences';

  @override
  String get navMore => 'More';

  @override
  String get navFilter => 'Search & rooms';

  @override
  String get navTasks => 'Homework';

  @override
  String get navMessages => 'Messages';

  @override
  String get navSettings => 'Settings';

  @override
  String get errorAuth =>
      'Login failed. Please check your username and password.';

  @override
  String get errorNetwork => 'Can\'t reach WebUntis. Showing saved data.';

  @override
  String get errorNetworkShort => 'No connection';

  @override
  String get errorServer => 'WebUntis reported an error.';

  @override
  String get errorGeneric => 'Something went wrong.';

  @override
  String get issueForbidden =>
      'Your school doesn\'t share this data with students.';

  @override
  String get issueUnavailable =>
      'Your WebUntis server doesn\'t offer this section.';

  @override
  String get issueOffline => 'Offline – showing saved data.';

  @override
  String get issueFailed => 'Couldn\'t be loaded.';

  @override
  String get statusCancelled => 'Cancelled';

  @override
  String get statusSubstitution => 'Substitution';

  @override
  String get statusRoomChange => 'Room change';

  @override
  String get statusExam => 'Exam';

  @override
  String get statusSpecial => 'Special lesson';

  @override
  String get statusAdditional => 'Extra lesson';

  @override
  String get statusCurrent => 'Ongoing';

  @override
  String get statusPast => 'Past';

  @override
  String get statusRegular => 'Regular';

  @override
  String get statusHomework => 'Homework';

  @override
  String get statusInfo => 'Info';

  @override
  String get timeJustNow => 'just now';

  @override
  String timeMinutesAgo(int count) {
    return '$count min ago';
  }

  @override
  String weekLabel(int week) {
    return 'Week $week';
  }

  @override
  String get timetableTitle => 'Timetable';

  @override
  String get timetableViewWeek => 'Week';

  @override
  String get timetableViewDay => 'Day';

  @override
  String get timetablePrevWeek => 'Previous week';

  @override
  String get timetableNextWeek => 'Next week';

  @override
  String get timetablePrevDay => 'Previous day';

  @override
  String get timetableNextDay => 'Next day';

  @override
  String get timetableToCurrentWeek => 'Go to current week';

  @override
  String get timetableEmptyWeek => 'No lessons this week';

  @override
  String get timetableEmptyWeekHint =>
      'Holidays maybe? Swipe to the next week.';

  @override
  String get timetableNotStored => 'Not saved offline';

  @override
  String get timetableNotStoredHint =>
      'This week was never loaded. Once online, Schulpult fetches it – and the next four weeks too.';

  @override
  String get timetableEmptyDay => 'No lessons on this day';

  @override
  String get timetableFreePeriod => 'Free period';

  @override
  String timetableBreak(int minutes) {
    return 'Break · $minutes min';
  }

  @override
  String get timetableNextWeekHint => 'It\'s the weekend – showing next week.';

  @override
  String get timetableRefresh => 'Refresh';

  @override
  String get timetableExport => 'Calendar export (.ics)';

  @override
  String get legendTitle => 'Legend';

  @override
  String get legendShow => 'Show legend';

  @override
  String get legendStatusSection => 'Status';

  @override
  String get legendSubjectsSection => 'Subjects this week';

  @override
  String get legendCurrent => 'Current lesson';

  @override
  String get legendPast => 'Already over';

  @override
  String get legendHomework => 'Homework due';

  @override
  String get legendMerged => 'Double lesson (merged)';

  @override
  String get legendNowLine => 'Current time';

  @override
  String get detailsTeacher => 'Teacher';

  @override
  String get detailsRoom => 'Room';

  @override
  String get detailsClass => 'Class';

  @override
  String get detailsGroup => 'Group';

  @override
  String get detailsInfo => 'Info';

  @override
  String get detailsLessonText => 'Lesson topic';

  @override
  String get detailsSubstText => 'Substitution note';

  @override
  String detailsInsteadOf(String name) {
    return 'instead of $name';
  }

  @override
  String get detailsExams => 'Exams';

  @override
  String get detailsHomework => 'Homework';

  @override
  String get detailsTeacherPlan => 'This teacher\'s timetable';

  @override
  String get detailsRoomPlan => 'This room\'s timetable';

  @override
  String get detailsClassPlan => 'This class\'s timetable';

  @override
  String get detailsFreeRooms => 'Free rooms now';

  @override
  String detailsDuration(int minutes) {
    return '$minutes min';
  }

  @override
  String detailsRemaining(int minutes) {
    return '$minutes min left';
  }

  @override
  String detailsStartsIn(int minutes) {
    return 'starts in $minutes min';
  }

  @override
  String get shortcutsTitle => 'Keyboard shortcuts';

  @override
  String get shortcutPrevNext => 'Previous/next week or day';

  @override
  String get shortcutToday => 'Jump to today';

  @override
  String get shortcutRefresh => 'Refresh';

  @override
  String get shortcutTabs => 'Switch sections';

  @override
  String get shortcutHelp => 'This overview';

  @override
  String get shortcutViewToggle => 'Toggle week/day';

  @override
  String get shortcutPrint => 'Print excuse note';

  @override
  String get exportTitle => 'Export calendar';

  @override
  String get exportHint =>
      'Creates an .ics file for Google Calendar, Outlook and others.';

  @override
  String get exportThisWeek => 'Displayed week';

  @override
  String get exportFourWeeks => 'Next 4 weeks';

  @override
  String get exportExamsOnly => 'Exams only';

  @override
  String get exportIncludeExams => 'Include exams';

  @override
  String get exportSkipCancelled => 'Leave out cancelled lessons';

  @override
  String get exportButton => 'Export & share';

  @override
  String get exportFailed => 'Export failed.';

  @override
  String get welcomeTitle => 'Welcome to Schulpult';

  @override
  String get welcomeSubtitle => 'The fast, beautiful timetable for WebUntis.';

  @override
  String get welcomeFeature1 => 'Timetable with changes at a glance';

  @override
  String get welcomeFeature2 => 'Absences, excuse notes & grades under control';

  @override
  String get welcomeFeature3 => 'Multiple schools & profiles';

  @override
  String get welcomeLanguage => 'Language';

  @override
  String get welcomeChooseSchool => 'Choose your school';

  @override
  String get welcomePrivacy =>
      'Your credentials stay encrypted on this device.';

  @override
  String get languageSystem => 'System language';

  @override
  String get languageSystemShort => 'System';

  @override
  String get languageGerman => 'Deutsch';

  @override
  String get languageEnglish => 'English';

  @override
  String get schoolSearchTitle => 'Find your school';

  @override
  String get schoolSearchHint => 'School name, city or short name';

  @override
  String get schoolSearchMinChars => 'Enter at least 3 characters';

  @override
  String get schoolSearchTooMany =>
      'Too many results – please be more specific.';

  @override
  String get schoolSearchNoResults => 'No school found';

  @override
  String get schoolSearchUnavailable =>
      'School search is not reachable right now.';

  @override
  String get schoolSearchManual => 'Can\'t find it? Enter manually';

  @override
  String get schoolSearchManualTitle => 'Manual entry';

  @override
  String get loginTitle => 'Sign in';

  @override
  String get loginReauthTitle => 'Please sign in again';

  @override
  String get loginReauthHint =>
      'Your password isn\'t stored on this device (anymore).';

  @override
  String get loginSchool => 'School';

  @override
  String get loginChangeSchool => 'Change';

  @override
  String get loginUsername => 'Username';

  @override
  String get loginPassword => 'Password';

  @override
  String get loginShowPassword => 'Show password';

  @override
  String get loginHidePassword => 'Hide password';

  @override
  String get loginSubmit => 'Sign in';

  @override
  String get loginAdvanced => 'Advanced';

  @override
  String get loginServer => 'Server';

  @override
  String get loginServerHint => 'e.g. school.webuntis.com';

  @override
  String get loginSchoolName => 'School login name';

  @override
  String get loginProxy => 'CORS proxy (web only)';

  @override
  String get loginProxyHint => 'Will be provided via Firebase later';

  @override
  String get loginRequired => 'Required';

  @override
  String get loginOtherProfile => 'Choose another profile';

  @override
  String get loginRemoveProfile => 'Remove profile';

  @override
  String get loginWebHint =>
      'In the browser WebUntis blocks direct requests (CORS). Use the Android app or a proxy.';

  @override
  String get profilesTitle => 'Which school?';

  @override
  String get profilesSubtitle => 'Pick your profile for this session.';

  @override
  String get profilesAdd => 'Add school';

  @override
  String get profilesManage => 'Manage profiles';

  @override
  String get profilesSwitch => 'Switch profile';

  @override
  String profilesLastUsed(String date) {
    return 'Last used: $date';
  }

  @override
  String profilesRemoveConfirm(String name) {
    return 'Remove profile “$name” with all saved data and grades?';
  }

  @override
  String get profilesActive => 'Active';

  @override
  String get profilesSignOut => 'Sign out';

  @override
  String get splashLoading => 'Starting Schulpult …';

  @override
  String homeGreetingMorning(String name) {
    return 'Good morning, $name';
  }

  @override
  String homeGreetingDay(String name) {
    return 'Hi, $name';
  }

  @override
  String homeGreetingEvening(String name) {
    return 'Good evening, $name';
  }

  @override
  String get homeNow => 'Now';

  @override
  String get homeNext => 'Next';

  @override
  String get homeUpNext => 'Up next';

  @override
  String homeRemaining(int minutes) {
    return '$minutes min left';
  }

  @override
  String homeStartsIn(int minutes) {
    return 'in $minutes min';
  }

  @override
  String get homeBreak => 'Break';

  @override
  String homeBreakUntil(String time) {
    return 'Break until $time';
  }

  @override
  String get homeBeforeSchool => 'Starting soon';

  @override
  String get homeSchoolOver => 'School\'s out';

  @override
  String get homeSchoolOverHint => 'You\'re done for today.';

  @override
  String get homeNoSchoolToday => 'No school today';

  @override
  String homeNextSchoolDay(String day) {
    return 'Next school day: $day';
  }

  @override
  String get homeToday => 'Today';

  @override
  String homeTodayCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lessons',
      one: '1 lesson',
      zero: 'No lessons',
    );
    return '$_temp0';
  }

  @override
  String get homeChanges => 'Changes';

  @override
  String get homeChangesEmpty => 'No changes in the next days';

  @override
  String homeChangesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes',
      one: '1 change',
    );
    return '$_temp0';
  }

  @override
  String get homeNextExam => 'Next exam';

  @override
  String get homeNoExams => 'No exams scheduled';

  @override
  String homeExamIn(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'in $days days',
      one: 'Tomorrow',
      zero: 'Today!',
    );
    return '$_temp0';
  }

  @override
  String homeMoreExams(int count) {
    return '+$count more';
  }

  @override
  String get homeHomework => 'Homework';

  @override
  String get homeHomeworkEmpty => 'Nothing due';

  @override
  String homeMessages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unread messages',
      one: '1 unread message',
    );
    return '$_temp0';
  }

  @override
  String homeGradePrompts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count questions about your exams',
      one: '1 question about your exams',
    );
    return '$_temp0';
  }

  @override
  String get homeGradePromptsAction => 'Answer now';

  @override
  String get homeWatchTitle => 'Schulpult is also there for your watch';

  @override
  String get homeWatchText =>
      'Timetable, next lesson and room right on your wrist.';

  @override
  String get homeWatchInstall => 'Install on watch';

  @override
  String get homeWatchOpened =>
      'Check your watch: the Play Store is open there.';

  @override
  String get homeOpenTimetable => 'Open timetable';

  @override
  String homeSynced(String time) {
    return 'As of $time';
  }

  @override
  String get absencesUnexcusedTitle => 'Unexcused';

  @override
  String absencesHoursOf(int hours, int limit) {
    return '$hours / $limit h';
  }

  @override
  String get absencesLevelNone => 'Everything excused – great!';

  @override
  String get absencesLevelLow => 'Still in the green.';

  @override
  String get absencesLevelElevated => 'Keep an eye on it and excuse soon.';

  @override
  String absencesLevelHigh(int left) {
    return 'Warning: only $left hours left until the limit! Please excuse now.';
  }

  @override
  String absencesLevelCritical(int limit) {
    return '$limit unexcused hours reached! Excuse IMMEDIATELY – otherwise you risk being deregistered from school.';
  }

  @override
  String get absencesExcuseNow => 'Excuse now';

  @override
  String absencesOpenEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open entries',
      one: '1 open entry',
      zero: 'no open entries',
    );
    return '$_temp0';
  }

  @override
  String get gradesTitle => 'Grades';

  @override
  String get gradesTabOverview => 'Overview';

  @override
  String get gradesTabEntries => 'Entries';

  @override
  String get gradesTabStats => 'Statistics';

  @override
  String get gradesOverall => 'Overall average';

  @override
  String get gradesNoGrades => 'No grades yet';

  @override
  String get gradesNoGradesHint =>
      'After every exam Schulpult asks how it went. You can also add grades yourself.';

  @override
  String get gradesAdd => 'Add grade';

  @override
  String get gradesEdit => 'Edit entry';

  @override
  String get gradesSubject => 'Subject';

  @override
  String get gradesCategory => 'Category';

  @override
  String get gradesTitleField => 'Title';

  @override
  String get gradesDate => 'Date';

  @override
  String get gradesGrade => 'Grade';

  @override
  String get gradesPercent => 'Percent';

  @override
  String get gradesEstimate => 'Your estimate';

  @override
  String get gradesResult => 'Result';

  @override
  String get gradesGradeOrPercent => 'Grade and/or percent';

  @override
  String gradesPercentMeans(String grade) {
    return 'equals grade $grade';
  }

  @override
  String get gradesNeedValue => 'Enter a grade or a percentage.';

  @override
  String gradesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count grades',
      one: '1 grade',
      zero: 'no grades',
    );
    return '$_temp0';
  }

  @override
  String gradesPendingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pending',
      one: '1 pending',
    );
    return '$_temp0';
  }

  @override
  String get gradesSourceWebUntis => 'from WebUntis';

  @override
  String get gradesSourceExam => 'Exam';

  @override
  String get gradesSourceManual => 'manual';

  @override
  String get gradesStatusAwaitingEstimate => 'Estimate pending';

  @override
  String get gradesStatusAwaitingResult => 'Result pending';

  @override
  String get gradesStatusDone => 'Done';

  @override
  String get gradesStatusSkipped => 'Not tracked';

  @override
  String get gradesCategorySchoolwork => 'Major exam';

  @override
  String get gradesCategoryTest => 'Test';

  @override
  String get gradesCategoryOral => 'Oral';

  @override
  String get gradesCategoryParticipation => 'Participation';

  @override
  String get gradesCategoryHomework => 'Homework';

  @override
  String get gradesCategoryProject => 'Project';

  @override
  String get gradesCategoryOther => 'Other';

  @override
  String get gradesWeights => 'Weighting';

  @override
  String get gradesWeightsHint =>
      'How much does each category count in this subject?';

  @override
  String get gradesWeightsDefault => 'Default weighting';

  @override
  String get gradesWeightsReset => 'Reset to default';

  @override
  String get gradesWhatDoINeed => 'What do I need?';

  @override
  String get gradesTarget => 'Target grade';

  @override
  String get gradesNextIn => 'Next assessment';

  @override
  String gradesNeedResult(String grade, String percent) {
    return 'You need at least a $grade (≈ $percent %).';
  }

  @override
  String get gradesNeedSafe => 'The target is safe – even with a 5.';

  @override
  String get gradesNeedUnreachable =>
      'Not reachable with one assessment – even a 1 is not enough.';

  @override
  String get gradesNeedNoData => 'Add grades in this subject first.';

  @override
  String get gradesByCategory => 'By category';

  @override
  String gradesEntriesIn(String subject) {
    return 'Entries in $subject';
  }

  @override
  String get gradesDeleteConfirm => 'Delete this entry?';

  @override
  String gradesUntisImported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count grades imported from WebUntis',
      one: '1 grade imported from WebUntis',
    );
    return '$_temp0';
  }

  @override
  String get gradesKey => 'Grading scale';

  @override
  String get gradesKeyHint => 'Minimum percent for each grade';

  @override
  String gradesKeyFrom(int grade) {
    return 'Grade $grade from';
  }

  @override
  String get gradesStatsAccuracy => 'Accuracy';

  @override
  String get gradesStatsAccuracyHint =>
      'How close your estimate is to the real result';

  @override
  String get gradesStatsHitRate => 'Hits (± 0.5)';

  @override
  String get gradesStatsMeanError => 'Avg. deviation';

  @override
  String gradesStatsPessimistic(String value) {
    return 'On average you rate yourself $value grades too low.';
  }

  @override
  String gradesStatsOptimistic(String value) {
    return 'On average you rate yourself $value grades too high.';
  }

  @override
  String get gradesStatsSpotOn => 'On average your estimates are spot on.';

  @override
  String get gradesStatsEmpty => 'No statistics yet';

  @override
  String get gradesStatsEmptyHint =>
      'Once you\'ve rated exams and received the results, you\'ll see here how well you assess yourself.';

  @override
  String get gradesStatsScatter => 'Estimate vs. result';

  @override
  String get gradesStatsScatterHint => 'Dots on the line = perfect estimate';

  @override
  String get gradesStatsTrend => 'Grade trend';

  @override
  String get gradesStatsPerSubject => 'Accuracy per subject';

  @override
  String gradesStatsPairs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'from $count exams',
      one: 'from 1 exam',
    );
    return '$_temp0';
  }

  @override
  String get gradesAxisEstimate => 'Estimate';

  @override
  String get gradesAxisResult => 'Result';

  @override
  String get promptEstimateTitle => 'How did it go?';

  @override
  String promptEstimateQuestion(String title) {
    return 'How do you rate \"$title\"?';
  }

  @override
  String get promptResultTitle => 'Got it back?';

  @override
  String promptResultQuestion(String title) {
    return 'Did you get \"$title\" back? How did it really go?';
  }

  @override
  String promptYourEstimate(String value) {
    return 'Your estimate: $value';
  }

  @override
  String get promptNotYet => 'Not yet';

  @override
  String get promptDontTrack => 'Don\'t track';

  @override
  String get promptLater => 'Later';

  @override
  String promptProgress(int current, int total) {
    return '$current of $total';
  }

  @override
  String get promptAllDone => 'Thanks! All done.';

  @override
  String promptCompare(String estimate, String actual) {
    return 'Estimated $estimate · Actual $actual';
  }

  @override
  String get gradesStatsDeviation => 'How far off were you?';

  @override
  String get gradesStatsDeviationHint => 'Estimate minus result, in grades';

  @override
  String get gradesStatsTooOptimistic => '← too optimistic';

  @override
  String get gradesStatsTooPessimistic => 'too pessimistic →';

  @override
  String gradesStatsExams(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count exams',
      one: '1 exam',
    );
    return '$_temp0';
  }

  @override
  String get gradesStatsRecent => 'Recent comparisons';

  @override
  String gradesStatsAvgOff(String value) {
    return 'avg. $value off';
  }

  @override
  String get gradesSubjectAverage => 'Average';

  @override
  String gradesWeightPercent(int value) {
    return '$value %';
  }

  @override
  String get gradesEstimateOptional => 'Estimate (optional)';

  @override
  String get gradesInvalidKey =>
      'Thresholds must be descending (grade 1 highest).';

  @override
  String widgetNow(String subject, int minutes) {
    return 'Now: $subject · $minutes min left';
  }

  @override
  String widgetNext(String subject, int minutes) {
    return 'Next: $subject in $minutes min';
  }

  @override
  String get widgetSchoolOver => 'School\'s over for today';

  @override
  String get widgetNoLessons => 'No lessons today';

  @override
  String widgetNextDay(String day) {
    return 'Next school day: $day';
  }

  @override
  String get widgetCancelled => 'cancelled';

  @override
  String get widgetSubstitution => 'substitution';

  @override
  String get widgetExam => 'exam';

  @override
  String get widgetWeekTitle => 'Week';

  @override
  String get widgetAbsencesTitle => 'Absences';

  @override
  String widgetAbsenceUnit(int limit) {
    return 'unexcused · limit $limit';
  }

  @override
  String get widgetQuickPrint => 'Print excuse note';

  @override
  String get notifyChannelName => 'Timetable changes';

  @override
  String get notifyChannelDescription =>
      'Cancellations, substitutions, room changes and new exams';

  @override
  String notifyTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count timetable changes',
      one: 'Timetable change',
    );
    return '$_temp0';
  }

  @override
  String notifyCancelled(String subject, String day, String time) {
    return '$subject cancelled ($day, $time)';
  }

  @override
  String notifySubstitution(String subject, String day, String time) {
    return 'Substitution in $subject ($day, $time)';
  }

  @override
  String notifyRoomChange(
    String subject,
    String room,
    String day,
    String time,
  ) {
    return '$subject: room $room ($day, $time)';
  }

  @override
  String notifyNewExam(String subject, String day) {
    return 'New exam: $subject on $day';
  }

  @override
  String notifyMore(int count) {
    return '+$count more';
  }

  @override
  String get absencesTitle => 'Absences';

  @override
  String get absencesExcused => 'Excused';

  @override
  String absencesHoursUnit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count h',
      one: '1 h',
    );
    return '$_temp0';
  }

  @override
  String absencesSchoolYear(String year) {
    return 'School year $year';
  }

  @override
  String get absencesFilterOpen => 'Open';

  @override
  String get absencesFilterExcused => 'Excused';

  @override
  String get absencesFilterAll => 'All';

  @override
  String get absencesEmpty => 'No absences';

  @override
  String get absencesEmptyHint => 'Your absences from WebUntis appear here.';

  @override
  String get absencesEmptyOpen => 'Nothing open – everything is excused.';

  @override
  String get absencesStatusOpen => 'open';

  @override
  String get absencesStatusExcused => 'excused';

  @override
  String absencesOverdue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries are past the deadline',
      one: '1 entry is past the deadline',
    );
    return '$_temp0';
  }

  @override
  String absencesDeadlineIn(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days left',
      one: '1 day left',
      zero: 'deadline is today',
    );
    return '$_temp0';
  }

  @override
  String get absencesReport => 'Report absence';

  @override
  String get absencesReportFrom => 'From';

  @override
  String get absencesReportTo => 'To';

  @override
  String get absencesReportReason => 'Reason';

  @override
  String get absencesReportNote => 'Note (optional)';

  @override
  String get absencesReportSubmit => 'Send to WebUntis';

  @override
  String get absencesReportSent => 'Absence reported';

  @override
  String get absencesReportForbidden =>
      'Your school doesn\'t allow reporting via the app. You can still print an excuse note.';

  @override
  String get absencesReportPrintInstead => 'Print as excuse note instead';

  @override
  String get absencesPrint => 'Print excuse note';

  @override
  String get absencesPrintDay => 'Print for this day';

  @override
  String absencesPrintSummary(int days, int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0 · $hours lessons';
  }

  @override
  String get absencesPrintEmptyForm => 'Blank form';

  @override
  String get absencesPrintAll => 'Print all absences';

  @override
  String get absencesPrintReasonTitle => 'Reason for absence';

  @override
  String get absencesReasonIllness => 'Illness';

  @override
  String get absencesReasonDoctor => 'Doctor\'s appointment';

  @override
  String get absencesReasonPrivate => 'Personal reason';

  @override
  String get absencesReasonBlank => 'Leave blank';

  @override
  String get absencesReasonCustom => 'Custom reason (optional)';

  @override
  String get absencesReasonCustomHint => 'e.g. specialist appointment';

  @override
  String absencesPrintFailed(String error) {
    return 'Could not create the PDF: $error';
  }

  @override
  String get absencesPrintPdfNote =>
      'The form is in German because it\'s handed in at school.';

  @override
  String get absencesMissingTeacher =>
      'The class teacher is missing on the excuse note.';

  @override
  String get absencesMissingTeacherAction => 'Add';

  @override
  String get absencesSettingsHint =>
      'Change the limit and deadline in settings.';

  @override
  String absencesMinutes(String time) {
    return '$time h';
  }

  @override
  String get filterTitle => 'Search & rooms';

  @override
  String get filterModePlans => 'Timetables';

  @override
  String get filterModeFreeRooms => 'Free rooms';

  @override
  String get filterModeTeachers => 'Find teachers';

  @override
  String get filterCategoryTeacher => 'Teacher';

  @override
  String get filterCategoryClass => 'Class';

  @override
  String get filterCategoryRoom => 'Room';

  @override
  String get filterCategorySubject => 'Subject';

  @override
  String get filterSearchHint => 'Search by short name or name…';

  @override
  String get filterNoMasterData => 'No master data';

  @override
  String get filterNoMasterDataHint =>
      'Your school doesn\'t share this list, or it hasn\'t loaded yet.';

  @override
  String get filterNoResults => 'No results';

  @override
  String get filterNoResultsHint => 'Try a different search.';

  @override
  String get filterBackToSearch => 'Back to search';

  @override
  String get filterPlanEmpty => 'No lessons this week';

  @override
  String filterAt(String time) {
    return 'As of $time';
  }

  @override
  String filterFreeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count free rooms',
      one: '1 free room',
      zero: 'no free rooms',
    );
    return '$_temp0';
  }

  @override
  String filterFreeUntil(String time) {
    return 'free until $time';
  }

  @override
  String get filterFreeRestOfDay => 'free for the rest of the day';

  @override
  String get filterLoadDay => 'Load today\'s plan';

  @override
  String get filterRefresh => 'Refresh';

  @override
  String get filterDayNotLoaded =>
      'Free rooms and teacher locations need the school\'s plan for today.';

  @override
  String filterTeacherNow(String room, String subject) {
    return 'now in $room · $subject';
  }

  @override
  String filterTeacherNext(String time, String room) {
    return 'from $time in $room';
  }

  @override
  String get filterTeacherFree => 'no lesson right now';

  @override
  String get filterTeacherDone => 'no more lessons today';

  @override
  String filterTeachersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count teachers',
      one: '1 teacher',
    );
    return '$_temp0';
  }

  @override
  String get filterOpenPlan => 'Open timetable';

  @override
  String get tasksTitle => 'Planner';

  @override
  String get tasksTabExams => 'Exams';

  @override
  String get tasksTabHomework => 'Homework';

  @override
  String get tasksTabDocs => 'Materials';

  @override
  String get tasksTabClassReg => 'Class register';

  @override
  String get tasksExamsEmpty => 'No exams scheduled';

  @override
  String get tasksExamsEmptyHint =>
      'Exams from WebUntis appear here with a countdown.';

  @override
  String get tasksHomeworkEmpty => 'No homework';

  @override
  String get tasksHomeworkEmptyHint => 'Nothing is due right now.';

  @override
  String get tasksClassRegEmpty => 'No entries';

  @override
  String get tasksClassRegEmptyHint =>
      'There are no class register entries for you right now.';

  @override
  String get tasksUpcoming => 'Upcoming';

  @override
  String get tasksPast => 'Past';

  @override
  String tasksDue(String day) {
    return 'due $day';
  }

  @override
  String get tasksDone => 'done';

  @override
  String get tasksOverdue => 'overdue';

  @override
  String get tasksExamCountdownToday => 'Today!';

  @override
  String get tasksExamCountdownTomorrow => 'Tomorrow';

  @override
  String tasksExamCountdownDays(int days) {
    return 'in $days days';
  }

  @override
  String get tasksExamRate => 'Rate it';

  @override
  String tasksExamTime(String start, String end) {
    return '$start–$end';
  }

  @override
  String get messagesTitle => 'Messages';

  @override
  String get messagesEmpty => 'No messages';

  @override
  String get messagesEmptyHint => 'Messages from WebUntis appear here.';

  @override
  String messagesUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unread',
      one: '1 unread',
      zero: 'all read',
    );
    return '$_temp0';
  }

  @override
  String messagesFrom(String sender) {
    return 'from $sender';
  }

  @override
  String get messagesNoBody => 'This message has no text.';

  @override
  String get messagesSelect => 'Select a message.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsSectionProfile => 'Profile';

  @override
  String get settingsSectionAppearance => 'Appearance';

  @override
  String get settingsSectionTimetable => 'Timetable';

  @override
  String get settingsSectionAbsences => 'Absences & excuse notes';

  @override
  String get settingsSectionGrades => 'Grades';

  @override
  String get settingsSectionNotifications => 'Notifications & sync';

  @override
  String get settingsSectionData => 'Data & diagnostics';

  @override
  String get settingsSectionAbout => 'About Schulpult';

  @override
  String get settingsSectionDisplay => 'Display and controls';

  @override
  String get settingsAdvanced => 'Advanced settings';

  @override
  String get settingsAdvancedHide => 'Hide advanced settings';

  @override
  String get settingsOtherProfiles => 'Other profiles';

  @override
  String get settingsStudentName => 'Name on the excuse note';

  @override
  String get settingsClassTeacher => 'Class teacher';

  @override
  String settingsAutoDetected(String value) {
    return 'Detected automatically: $value';
  }

  @override
  String get settingsNotDetected =>
      'Not detected automatically – please enter it.';

  @override
  String get settingsOverrideHint => 'Leave empty to use the detected value';

  @override
  String get settingsSelfAuthorized => 'I\'m of age and sign myself (18+)';

  @override
  String get settingsSelfAuthorizedHint =>
      'Changes the signature field on the excuse note.';

  @override
  String get settingsSchoolName => 'School name';

  @override
  String get settingsSchoolAddress => 'School address';

  @override
  String get settingsSchoolHint => 'Shown in the header of the excuse note.';

  @override
  String get settingsSignOut => 'Sign out';

  @override
  String get settingsSignOutHint => 'Forget the password, keep the profile';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsAccent => 'Accent color';

  @override
  String get settingsSubjectColors => 'Subject colors';

  @override
  String get settingsSubjectColorsUnits => 'Schulpult';

  @override
  String get settingsSubjectColorsWebUntis => 'WebUntis';

  @override
  String get settingsSubjectColorsHint =>
      'Schulpult uses calm colors that don\'t clash with status colors.';

  @override
  String get settingsCompact => 'Compact density';

  @override
  String get settingsDefaultView => 'Default view';

  @override
  String get settingsMerge => 'Merge double lessons';

  @override
  String get settingsMergeHint =>
      'Identical back-to-back lessons become one block.';

  @override
  String get settingsDimPast => 'Dim past lessons';

  @override
  String get settingsDimPastHint =>
      'In the timetable, on the home screen and in widgets';

  @override
  String get settingsTimeAxis => 'Time axis';

  @override
  String get settingsTimeAxisTime => 'Clock time';

  @override
  String get settingsTimeAxisPeriods => 'Period number';

  @override
  String get settingsLongTeacherNames => 'Long teacher names';

  @override
  String get settingsShowLegend => 'Show legend';

  @override
  String get settingsStartTab => 'Start tab';

  @override
  String get settingsThreshold => 'Limit for unexcused hours';

  @override
  String settingsThresholdHint(int hours) {
    return 'At $hours hours everything turns bright red.';
  }

  @override
  String get settingsDeadline => 'Deadline to excuse';

  @override
  String settingsDeadlineValue(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get settingsGradePrompts => 'Ask after exams';

  @override
  String get settingsGradePromptsHint =>
      '\"How did it go?\" the next time you open the app';

  @override
  String get settingsGradeKey => 'Grading scale';

  @override
  String get settingsExportGrades => 'Export backup';

  @override
  String get settingsImportGrades => 'Import backup';

  @override
  String get settingsImportGradesHint =>
      'Paste the content of the backup file (JSON) here.';

  @override
  String get settingsImportFailed =>
      'That doesn\'t look like a Schulpult backup.';

  @override
  String settingsImported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries imported',
      one: '1 entry imported',
    );
    return '$_temp0';
  }

  @override
  String get settingsBackgroundSync => 'Update in the background';

  @override
  String get settingsBackgroundSyncHint =>
      'For widgets and notifications (Android)';

  @override
  String get settingsInterval => 'Interval';

  @override
  String settingsIntervalValue(int minutes) {
    return 'every $minutes min';
  }

  @override
  String get settingsNotifyCancellations => 'Cancellations';

  @override
  String get settingsNotifySubstitutions => 'Substitutions';

  @override
  String get settingsNotifyRooms => 'Room changes';

  @override
  String get settingsNotifyExams => 'New exams';

  @override
  String get settingsNotifyAndroidOnly =>
      'Notifications are currently only available in the Android app.';

  @override
  String get settingsClearCache => 'Clear cache';

  @override
  String get settingsClearCacheHint =>
      'Saved timetables, materials and data of this profile';

  @override
  String get settingsCacheCleared => 'Cache cleared';

  @override
  String get settingsDiagnostics => 'Connection diagnostics';

  @override
  String get settingsDiagnosticsHint =>
      'Shows which WebUntis areas your school allows';

  @override
  String get settingsDiagnosticsOk => 'OK';

  @override
  String get settingsShortcuts => 'Keyboard shortcuts';

  @override
  String settingsVersion(String version) {
    return 'Version $version';
  }

  @override
  String get settingsAboutText =>
      'A fast, beautiful WebUntis client. Not officially affiliated with Untis.';

  @override
  String get settingsProxy => 'CORS proxy (web)';

  @override
  String get updateTitle => 'Update available';

  @override
  String updateBody(String version, String current) {
    return 'Schulpult $version is out – you are using $current.';
  }

  @override
  String get updateWhatsNew => 'What\'s new';

  @override
  String get updateNow => 'Update now';

  @override
  String get updateLater => 'Later';

  @override
  String get updateSkip => 'Skip this version';

  @override
  String get updateHintAndroid =>
      'The APK downloads in your browser. Tap it afterwards and confirm “Install” – your data stays.';

  @override
  String get updateHintWindows =>
      'Download the setup and run it – it replaces the old version.';

  @override
  String get updateHintMacos =>
      'Download the DMG and drag Schulpult into “Applications” to replace the old version.';

  @override
  String get updateHintLinux =>
      'Download the archive and extract it over the old version.';

  @override
  String get updateHintIos =>
      'Install the new version the same way as the first time (AltStore, Sideloadly or Xcode) – instructions are on the release page.';

  @override
  String updateUpToDate(String version) {
    return 'You have the latest version ($version).';
  }

  @override
  String get updateCheckFailed => 'Update check failed. Are you online?';

  @override
  String get settingsCheckUpdates => 'Check for updates automatically';

  @override
  String get settingsCheckUpdatesHint =>
      'On start, at most twice a day – via GitHub or Google Play.';

  @override
  String get settingsCheckNow => 'Check for updates now';

  @override
  String get settingsSyncWatch => 'Send to smartwatch';

  @override
  String get settingsSyncWatchHint =>
      'The next days\' timetable for the Schulpult app on Wear OS and Apple Watch.';

  @override
  String get settingsCalendarSync => 'Add to calendar';

  @override
  String get settingsCalendarSyncHint =>
      'Exams, cancellations, substitutions, a later school start and deadlines go into an own \"Schulpult\" calendar on this device. Turning it off removes that calendar again.';

  @override
  String get settingsCalendarDenied =>
      'This needs access to your calendar. You can allow it in the system settings.';

  @override
  String get filterNow => 'Now';

  @override
  String filterSlot(String name, String time) {
    return '$name. · $time';
  }

  @override
  String get absencesPrintFailedShort => 'Couldn\'t create the PDF.';

  @override
  String get diagStatusForbidden => 'not allowed';

  @override
  String get diagStatusMissing => 'not offered';

  @override
  String get diagStatusOffline => 'no connection';

  @override
  String get diagStatusError => 'error';

  @override
  String get messagesAttachments => 'Attachments';

  @override
  String get messagesAttachment => 'Attachment';

  @override
  String get messagesPreviewOnly =>
      'Preview only – the full text loads once you\'re online.';

  @override
  String get messagesOpenInWebUntis => 'Open in WebUntis';

  @override
  String absencesDeadlinePassed(String date) {
    return 'Deadline passed on $date';
  }

  @override
  String get absencesReportWholeDay => 'Whole day';

  @override
  String get absencesReportFromTime => 'from';

  @override
  String get absencesReportToTime => 'until';

  @override
  String get tasksTabMine => 'Mine';

  @override
  String get todoAdd => 'New task';

  @override
  String get todoEmpty => 'No personal tasks yet';

  @override
  String get todoEmptyHint =>
      'Plan presentations, studying or errands. Your tasks stay on this device only.';

  @override
  String get todoEdit => 'Edit task';

  @override
  String get todoTitle => 'Title';

  @override
  String get todoTitleHint => 'What needs doing?';

  @override
  String get todoSubject => 'Subject';

  @override
  String get todoNoSubject => 'No subject';

  @override
  String get todoDue => 'Due';

  @override
  String get todoNoDue => 'No date';

  @override
  String get todoRemind => 'Reminder';

  @override
  String get todoNoRemind => 'No reminder';

  @override
  String get todoNote => 'Note';

  @override
  String get todoChecklist => 'Checklist';

  @override
  String get todoChecklistAdd => 'Add step';

  @override
  String get todoDeleted => 'Task deleted';

  @override
  String get todoUndo => 'Undo';

  @override
  String get todoClearDone => 'Remove completed';

  @override
  String get todoSectionOpen => 'Open';

  @override
  String get todoSectionDone => 'Done';

  @override
  String get todoToggleDone => 'Toggle done';

  @override
  String get studyPlanCreate => 'Create study plan';

  @override
  String get studyPlanRemove => 'Remove study plan';

  @override
  String get studyPlanActive => 'Study plan active';

  @override
  String studyPlanSessions(int count) {
    return 'Study sessions: $count';
  }

  @override
  String get studyPlanHint =>
      'Schulpult spreads the sessions until the day before the exam and adds them under “Mine”.';

  @override
  String studyPlanStep(String subject, int step, int total) {
    return '$subject: study ($step/$total)';
  }

  @override
  String studyPlanFinal(String subject) {
    return '$subject: final review';
  }

  @override
  String studyPlanCreated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count study sessions added',
      one: '1 study session added',
    );
    return '$_temp0';
  }

  @override
  String get studyPlanTooLate => 'Too little time left for a study plan.';

  @override
  String get homeworkMarkDone => 'Mark as done';

  @override
  String get homeworkMarkOpen => 'Mark as open';

  @override
  String get homeworkFilterOpen => 'Open';

  @override
  String get homeworkFilterAll => 'All';

  @override
  String homeworkTeacher(String teacher) {
    return 'by $teacher';
  }

  @override
  String get homeworkAllDone => 'All done';

  @override
  String get homeworkAllDoneHint =>
      'No open homework. Completed items are under “All”.';

  @override
  String get notesLesson => 'Note for this lesson';

  @override
  String get notesSubject => 'Note for the subject';

  @override
  String get notesHint => 'Saved on this device only';

  @override
  String get notesHasNote => 'Has a note';

  @override
  String get detailsTopic => 'Topic';

  @override
  String get detailsLessonNotes => 'Lesson info';

  @override
  String get detailsLoadingTopic => 'Loading topic…';

  @override
  String holidayCountdown(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days school days left',
      one: '1 school day left',
      zero: 'Off from tomorrow',
    );
    return '$_temp0';
  }

  @override
  String holidayNow(String date) {
    return 'Until $date';
  }

  @override
  String holidayFrom(String start, String end) {
    return '$start – $end';
  }

  @override
  String holidayNoSchool(String name) {
    return '$name: no school';
  }

  @override
  String get homeNewsTitle => 'Today at school';

  @override
  String get homeDueTitle => 'Due today';

  @override
  String get homeDueTomorrow => 'Due tomorrow';

  @override
  String homeDueOverdue(int count) {
    return '$count overdue';
  }

  @override
  String get homeHolidayTitle => 'Holidays';

  @override
  String get searchTitle => 'Search';

  @override
  String get searchHint => 'Subjects, teachers, rooms, tasks …';

  @override
  String searchNoResults(String query) {
    return 'No results for “$query”';
  }

  @override
  String get searchQuick => 'Quick access';

  @override
  String get searchGroupAction => 'Actions';

  @override
  String get searchGroupTodo => 'My tasks';

  @override
  String get searchGroupExam => 'Exams';

  @override
  String get searchGroupHomework => 'Homework';

  @override
  String get searchGroupMaterial => 'Materials';

  @override
  String get searchGroupSubject => 'Subjects';

  @override
  String get searchGroupTeacher => 'Teachers';

  @override
  String get searchGroupRoom => 'Rooms';

  @override
  String get searchGroupClass => 'Classes';

  @override
  String get searchGroupMessage => 'Messages';

  @override
  String get searchGroupNote => 'Notes';

  @override
  String get searchGroupGrade => 'Grades';

  @override
  String get searchGroupSetting => 'Pages & settings';

  @override
  String get searchActionPrint => 'Print excuse note';

  @override
  String get searchActionReport => 'Report absence';

  @override
  String get searchKeywordsAppearance =>
      'design theme dark light color accent font';

  @override
  String get searchKeywordsTimetable =>
      'timetable grid view double lessons legend';

  @override
  String get searchKeywordsNotifications => 'notification reminder push sound';

  @override
  String get searchKeywordsData => 'cache export import backup delete storage';

  @override
  String get searchKeywordsGrades => 'grades average calculator weighting';

  @override
  String get searchKeywordsAbsences => 'absences limit deadline excuse';

  @override
  String get shortcutSearch => 'Search';

  @override
  String get homeCustomize => 'Customize home';

  @override
  String get homeCustomizeHint =>
      'Drag the cards into your order and hide what you don\'t need.';

  @override
  String get homeCardNow => 'Now & next';

  @override
  String get homeCardDay => 'Today';

  @override
  String get homeCardAbsences => 'Absences';

  @override
  String get homeCardDue => 'Due today';

  @override
  String get homeCardNews => 'Today at school';

  @override
  String get homeCardExams => 'Next exam';

  @override
  String get homeCardChanges => 'Changes';

  @override
  String get homeCardHomework => 'Homework';

  @override
  String get homeCardHolidays => 'Holiday countdown';

  @override
  String get homeCardMessages => 'Unread messages';

  @override
  String get timetableJumpToDate => 'Go to date';

  @override
  String get timetableShareImage => 'Share week as image';

  @override
  String get timetableShareImageFailed => 'The image could not be created.';

  @override
  String get shareLesson => 'Share lesson';

  @override
  String get shareExam => 'Share exam';

  @override
  String shareRoom(String room) {
    return 'Room $room';
  }

  @override
  String get gradesCategoryAverages => 'Average by category';

  @override
  String get gradesExportCsv => 'Export grades as CSV';

  @override
  String get absencesExportCsv => 'Export absences as CSV';

  @override
  String get settingsImportFromFile => 'Import from file';

  @override
  String get settingsBackup => 'Backup (grades, planner, notes)';

  @override
  String get settingsBackupHint =>
      'Exports everything that is only stored on this device as a file.';

  @override
  String get settingsBackupExport => 'Export backup';

  @override
  String get settingsBackupImport => 'Import backup';

  @override
  String get deviceSyncTitle => 'Sync devices';

  @override
  String get deviceSyncHint =>
      'Keeps settings, home screen, grades, planner, notes and ticked homework the same on your devices (via Firebase). WebUntis and Eduvidual logins stay on the device.';

  @override
  String get deviceSyncSignIn => 'Sign in';

  @override
  String get deviceSyncSignOut => 'Sign out (data stays)';

  @override
  String get deviceSyncCreate => 'Create account';

  @override
  String get deviceSyncForgot => 'Forgot password?';

  @override
  String get deviceSyncLoginHint =>
      'Sign in with the same e-mail on all devices. New here? Pick a password (at least 6 characters) and tap “Create account”.';

  @override
  String get deviceSyncEmail => 'E-mail';

  @override
  String get deviceSyncPassword => 'Password';

  @override
  String get deviceSyncRunning => 'Syncing …';

  @override
  String get deviceSyncNever => 'Not synced yet';

  @override
  String deviceSyncLast(String time) {
    return 'Synced at $time';
  }

  @override
  String get deviceSyncResetSent => 'Password reset e-mail sent.';

  @override
  String get deviceSyncErrorNetwork => 'No connection, will sync later.';

  @override
  String get deviceSyncErrorCredentials => 'Wrong e-mail or password.';

  @override
  String get deviceSyncErrorExists =>
      'This e-mail already has an account: sign in.';

  @override
  String get deviceSyncErrorWeak => 'The password needs at least 6 characters.';

  @override
  String get deviceSyncErrorEmail => 'Invalid e-mail address.';

  @override
  String get deviceSyncErrorSignedOut => 'Signed out, please sign in again.';

  @override
  String get deviceSyncErrorKeyring =>
      'No keyring available, the sign-in cannot be saved.';

  @override
  String deviceSyncErrorOther(String code) {
    return 'Sync failed ($code).';
  }

  @override
  String get settingsStartTabTasks => 'Planner';

  @override
  String get settingsStartTabMessages => 'Messages';

  @override
  String get settingsStartTabFilter => 'Search & filter';

  @override
  String get csvGradesHeader =>
      'Date;Subject;Category;Title;Estimate;Result;Status';

  @override
  String get csvAbsencesHeader =>
      'Date;From;To;Until;Hours;Reason;Note;Excused';

  @override
  String get settingsPasteInstead => 'Paste text';

  @override
  String get settingsImportChoose => 'Choose file';

  @override
  String reminderBriefingTitle(String weekday, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lessons',
      one: '1 lesson',
    );
    return '$weekday: $_temp0';
  }

  @override
  String reminderBriefingAllCancelled(String weekday) {
    return '$weekday: all lessons cancelled';
  }

  @override
  String reminderBriefingStart(String details) {
    return 'Starts $details';
  }

  @override
  String reminderBriefingCancelled(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cancellations',
      one: '1 cancellation',
    );
    return '$_temp0';
  }

  @override
  String reminderBriefingChanges(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes',
      one: '1 change',
    );
    return '$_temp0';
  }

  @override
  String reminderBriefingHomework(String subjects) {
    return 'Homework due: $subjects';
  }

  @override
  String reminderBriefingExam(String subjects) {
    return 'Exam: $subjects';
  }

  @override
  String reminderBriefingTodos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks due',
      one: '1 task due',
    );
    return '$_temp0';
  }

  @override
  String reminderNextTitle(String subject, int minutes) {
    return '$subject in $minutes min';
  }

  @override
  String reminderLiveUntil(String time) {
    return 'until $time';
  }

  @override
  String reminderLiveNext(String lesson) {
    return 'then $lesson';
  }

  @override
  String reminderExamTomorrow(String subject) {
    return 'Exam tomorrow: $subject';
  }

  @override
  String reminderExamInDays(String subject, int days) {
    return 'Exam in $days days: $subject';
  }

  @override
  String reminderHomeworkTitle(String subjects) {
    return 'Due tomorrow: $subjects';
  }

  @override
  String reminderExcuseTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hand in $count excuses by tomorrow',
      one: 'Hand in your excuse by tomorrow',
    );
    return '$_temp0';
  }

  @override
  String get reminderChannelBriefing => 'Morning summary';

  @override
  String get reminderChannelLessons => 'Next lesson';

  @override
  String get reminderChannelPlanner => 'Exams, homework and tasks';

  @override
  String get reminderChannelLive => 'Current lesson';

  @override
  String get reminderChannelExcuse => 'Excuse deadlines';

  @override
  String get settingsSectionReminders => 'Reminders';

  @override
  String get settingsRemindersHint =>
      'Scheduled locally on this device and updated after every sync.';

  @override
  String get settingsRemindersLinuxHint =>
      'On Linux, reminders only appear while Schulpult is running.';

  @override
  String get settingsRemindBriefing => 'Morning summary';

  @override
  String get settingsRemindBriefingHint =>
      'Lessons, first room, cancellations, homework and exams of the day';

  @override
  String settingsRemindAt(String time) {
    return 'At $time';
  }

  @override
  String get settingsRemindNextLesson => 'Before every lesson';

  @override
  String settingsRemindNextLessonHint(int minutes) {
    return '$minutes minutes before, with room';
  }

  @override
  String get settingsRemindExams => 'Before exams';

  @override
  String settingsRemindExamDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days before',
      one: 'The evening before',
    );
    return '$_temp0';
  }

  @override
  String get settingsRemindHomework => 'Homework the evening before';

  @override
  String get settingsRemindTodos => 'Personal tasks';

  @override
  String get settingsRemindTodosHint => 'At the task\'s reminder time';

  @override
  String get settingsRemindExcuse => 'Excuse deadline';

  @override
  String get settingsRemindExcuseHint => 'The evening before the deadline';

  @override
  String get settingsRemindEvening => 'Time of evening reminders';

  @override
  String get settingsLiveLesson => 'Live lesson';

  @override
  String get settingsLiveLessonHint =>
      'Ongoing notification with time left and the next lesson';

  @override
  String get settingsRemindTest => 'Send test reminder';

  @override
  String get settingsRemindTestBody => 'This is how Schulpult reminders look.';

  @override
  String settingsRemindPlanned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reminders scheduled',
      one: '1 reminder scheduled',
      zero: 'No reminders scheduled',
    );
    return '$_temp0';
  }

  @override
  String settingsRemindDaysShort(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get qrLoginButton => 'Sign in with QR code';

  @override
  String get qrLoginTitle => 'Sign in with a QR code';

  @override
  String get qrLoginHint =>
      'Also works for schools with Microsoft or school sign-in. Open WebUntis in a browser: Profile → Sharing → Data access → “Display”.';

  @override
  String get qrLoginScan => 'Point the camera at the QR code';

  @override
  String get qrLoginNoCamera =>
      'Camera not available – paste the link instead.';

  @override
  String get qrLoginPaste => 'Paste link (untis://setschool…)';

  @override
  String get qrLoginPasteButton => 'From clipboard';

  @override
  String get qrLoginInvalid => 'That is not a valid WebUntis access code.';

  @override
  String qrLoginFound(String user, String school) {
    return '$user at $school';
  }

  @override
  String get qrLoginSubmit => 'Sign in';

  @override
  String get qrLoginSecretBadge => 'Signed in with QR code';

  @override
  String get lockReason => 'Unlock Schulpult to see your timetable';

  @override
  String get lockTitle => 'Schulpult is locked';

  @override
  String get lockHint => 'Unlock with fingerprint, face or device PIN.';

  @override
  String get lockFailed => 'Not unlocked. Please try again.';

  @override
  String get lockUnlock => 'Unlock';

  @override
  String get accentIndigo => 'Indigo';

  @override
  String get accentBlue => 'Blue';

  @override
  String get accentTeal => 'Teal';

  @override
  String get accentGreen => 'Green';

  @override
  String get accentOrange => 'Orange';

  @override
  String get accentPink => 'Pink';

  @override
  String get accentSystem => 'System color';

  @override
  String get accentSystemHint =>
      'Follows your wallpaper or the system accent color.';

  @override
  String get accentCustom => 'Custom color';

  @override
  String get accentHue => 'Hue';

  @override
  String get settingsAmoled => 'Pure black';

  @override
  String get settingsAmoledHint =>
      'Dark theme with a black background, saves battery on OLED screens.';

  @override
  String get settingsReduceMotion => 'Reduce motion';

  @override
  String get settingsReduceMotionHint =>
      'Turns off animations and page transitions.';

  @override
  String get settingsHaptics => 'Haptic feedback';

  @override
  String get settingsHapticsHint =>
      'Short vibration when checking off and switching.';

  @override
  String get settingsSectionSecurity => 'Security';

  @override
  String get settingsAppLock => 'App lock';

  @override
  String get settingsAppLockHint =>
      'Ask for fingerprint, face or device PIN when opening.';

  @override
  String get settingsAppLockUnavailable =>
      'Set up a screen lock on this device first.';

  @override
  String get settingsAppLockAfter => 'Lock after';

  @override
  String get settingsAppLockImmediately => 'Immediately';

  @override
  String settingsAppLockMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get settingsAppLockConfirm => 'Confirm to turn on the app lock';

  @override
  String get commonOfflineRetry => 'Offline. Tap to try again.';

  @override
  String get offlineStaleHint =>
      'You\'ve been offline for a while – data may be out of date.';

  @override
  String get offlineSyncNow => 'Sync now';

  @override
  String widgetMinutesLeft(int minutes) {
    return '$minutes min left';
  }

  @override
  String get widgetNowLabel => 'Now';

  @override
  String get widgetThenLabel => 'Next';

  @override
  String get widgetFreeNow => 'Free right now';

  @override
  String get widgetAgendaTitle => 'Exams & homework';

  @override
  String get widgetAgendaExams => 'Exams';

  @override
  String get widgetAgendaHomework => 'Homework';

  @override
  String get widgetAgendaNoExams => 'No exams coming up';

  @override
  String get widgetAgendaNoHomework => 'All done';

  @override
  String get shortcutTimetable => 'Timetable';

  @override
  String get shortcutNewTask => 'New task';

  @override
  String get shortcutPrintExcuse => 'Print excuse note';

  @override
  String get menuGo => 'Go';

  @override
  String get menuWindow => 'Window';

  @override
  String get menuSearch => 'Search…';

  @override
  String get menuSettings => 'Settings…';

  @override
  String get menuRefresh => 'Refresh';

  @override
  String get errorKeychain =>
      'No keyring found. Install gnome-keyring or KWallet, for example, and restart Schulpult so your login can be stored securely.';

  @override
  String reminderBriefingEduvidual(String names) {
    return 'Eduvidual: $names';
  }

  @override
  String reminderEduvidualTitle(String name) {
    return 'Due tomorrow: $name';
  }

  @override
  String reminderEduvidualSoonTitle(String name) {
    return 'Due in 2 hours: $name';
  }

  @override
  String eduvidualDueAt(String date) {
    return 'due $date';
  }

  @override
  String get eduvidualTitle => 'Eduvidual';

  @override
  String get eduvidualConnect => 'Connect Eduvidual';

  @override
  String get eduvidualConnectHint =>
      'Assignments, deadlines, courses and grades from Eduvidual right in Schulpult, with reminders and offline access. Your password stays encrypted in the device keychain, so you never have to sign in again.';

  @override
  String get eduvidualUsername => 'Username or email';

  @override
  String get eduvidualPassword => 'Eduvidual password';

  @override
  String get eduvidualSsoHint =>
      'This needs your own Eduvidual password. If you only sign in through the Bildungsportal, browser sign-in follows in a later update.';

  @override
  String eduvidualConnected(String name) {
    return 'Connected as $name';
  }

  @override
  String get eduvidualNotConnected => 'Not connected';

  @override
  String get eduvidualDisconnect => 'Disconnect';

  @override
  String get eduvidualDisconnectConfirm =>
      'Disconnect Eduvidual? The stored Eduvidual data is deleted, your ticks are kept.';

  @override
  String get eduvidualReconnect => 'Reconnect';

  @override
  String get eduvidualSyncNow => 'Sync now';

  @override
  String eduvidualLastSync(String time) {
    return 'Last synced $time';
  }

  @override
  String get eduvidualNeverSynced => 'Not synced yet';

  @override
  String get eduvidualErrorAuth =>
      'Eduvidual rejected the sign-in. Please reconnect.';

  @override
  String get eduvidualErrorUnavailable =>
      'Eduvidual does not allow app access for this account.';

  @override
  String get eduvidualErrorMaintenance =>
      'Eduvidual is under maintenance. Try again later.';

  @override
  String get eduvidualErrorNetwork =>
      'Can\'t reach Eduvidual. Showing saved data.';

  @override
  String get eduvidualStateOpen => 'Open';

  @override
  String get eduvidualStateDraft => 'Draft';

  @override
  String get eduvidualStateSubmitted => 'Submitted';

  @override
  String get eduvidualStateReopened => 'Revise';

  @override
  String eduvidualGrade(String grade) {
    return 'Grade: $grade';
  }

  @override
  String get eduvidualFeedback => 'Feedback';

  @override
  String get eduvidualNoDeadline => 'No deadline';

  @override
  String eduvidualCutoff(String date) {
    return 'Final cut-off $date';
  }

  @override
  String get eduvidualOpen => 'Open in Eduvidual';

  @override
  String get eduvidualOtherDeadlines => 'Other deadlines';

  @override
  String get examsEduvidualQuizzes => 'Tests on Eduvidual';

  @override
  String get homeworkConnectEduvidual => 'Show Eduvidual assignments here too';

  @override
  String get eduvidualCourses => 'Courses';

  @override
  String get eduvidualCoursesEmpty => 'No current courses';

  @override
  String eduvidualCourseProgress(int percent) {
    return '$percent% complete';
  }

  @override
  String get eduvidualCourseEmpty => 'This course has no visible content.';

  @override
  String get eduvidualDoneHint =>
      'The task is only done once your submission is handed in on Eduvidual.';

  @override
  String get homeCardEduvidual => 'Eduvidual assignments';

  @override
  String get eduvidualDocsTitle => 'Documents folder';

  @override
  String get eduvidualDocsHint =>
      'Downloads the files of all courses into a folder, sorted by school year, course and section (like 2026-27 › DBI › 01 Week 1). Pages, texts and links are saved as .md. Runs at most every 3 hours after a sync while Schulpult is open and never deletes anything.';

  @override
  String get eduvidualDocsChoose => 'Choose folder';

  @override
  String get eduvidualDocsNone => 'No folder chosen';

  @override
  String get eduvidualDocsSyncNow => 'Download now';

  @override
  String get eduvidualDocsRemove => 'Stop syncing';

  @override
  String get eduvidualDocsOpen => 'Open folder';

  @override
  String get filesNoApp => 'No app on this device can open this file.';

  @override
  String get materialsConnectTitle => 'Materials from Eduvidual';

  @override
  String get materialsConnectHint =>
      'Connect Eduvidual to find the files and links of your courses here, sorted by subject.';

  @override
  String get materialsEmpty => 'No materials yet';

  @override
  String get materialsEmptyHint =>
      'Schulpult fetches the course contents with the next sync.';

  @override
  String materialsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'No materials',
    );
    return '$_temp0';
  }

  @override
  String materialsNewCount(int count) {
    return '$count new';
  }

  @override
  String get materialsNew => 'new';

  @override
  String get materialsOtherCourses => 'Other courses';

  @override
  String get materialsAllSubjects => 'All subjects';

  @override
  String get materialsNone => 'This course has no files or links.';

  @override
  String get materialsOffline => 'Not available offline';

  @override
  String get materialsSaved => 'Saved on this device';

  @override
  String get materialsLargeTitle => 'Large file';

  @override
  String materialsLargeBody(String size) {
    return 'This file is $size. Download it anyway?';
  }

  @override
  String get materialsDownload => 'Download';

  @override
  String materialsAll(int count) {
    return 'All materials ($count)';
  }

  @override
  String get materialsStorage => 'Downloaded materials';

  @override
  String get materialsStorageEmpty => 'No files on this device yet';

  @override
  String get materialsStorageClear => 'Clear';

  @override
  String eduvidualDocsResult(int files, int notes, int unchanged) {
    return '$files files and $notes notes new, $unchanged up to date';
  }

  @override
  String eduvidualDocsFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files could not be downloaded',
      one: '1 file could not be downloaded',
    );
    return '$_temp0';
  }

  @override
  String eduvidualDocsSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files skipped (too large)',
      one: '1 file skipped (too large)',
    );
    return '$_temp0';
  }

  @override
  String get eduvidualDocsLimit => 'Size limit per file';

  @override
  String get eduvidualDocsLimitNone => 'None';

  @override
  String get eduvidualDocsChooseAgain => 'Choose the folder again';

  @override
  String get eduvidualDocsNoAccess =>
      'Schulpult may no longer use this folder.';

  @override
  String get eduvidualDocsNotWritable =>
      'Schulpult cannot write to this folder. Cloud folders like Drive often do not work, a folder in the internal storage does.';

  @override
  String get eduvidualDocsNeedsDesktop =>
      'Syncs only on a monitor or a Chromebook/Googlebook.';

  @override
  String get eduvidualDocsInternal => 'Internal storage';

  @override
  String get eduvidualDocsPicked => 'Folder picked in Android';

  @override
  String get eduvidualDocsOfferTitle => 'Sync your course files to a folder?';

  @override
  String get eduvidualDocsOfferDefault =>
      'Schulpult keeps the files of your courses in Documents › Schulpult, sorted by school year, course and section, and keeps the folder up to date.';

  @override
  String get eduvidualDocsOfferPick =>
      'Schulpult keeps the files of your courses in a folder of your choice, sorted by school year, course and section, and keeps it up to date.';

  @override
  String get eduvidualDocsOfferSetUp => 'Set up';

  @override
  String get eduvidualDocsOfferOther => 'Choose another folder';

  @override
  String get eduvidualDocsOfferLater => 'Not now';

  @override
  String get trayOpen => 'Open';

  @override
  String get trayQuit => 'Quit';

  @override
  String get trayHint =>
      'Schulpult keeps running in the notification area. You can quit it from the icon there.';

  @override
  String get trayAutostart => 'Start with Windows';

  @override
  String get settingsAutostartHint =>
      'Starts hidden in the notification area when you sign in, so reminders and syncing keep running.';

  @override
  String get updateHintWindowsAuto =>
      'Schulpult downloads the update, installs it and starts again.';

  @override
  String get updateDownloading => 'Downloading the update';

  @override
  String get updateRestarting =>
      'Schulpult is being updated and will start again in a moment.';

  @override
  String get absencesColDate => 'Date';

  @override
  String get absencesColLessons => 'Lessons';

  @override
  String get absencesColTime => 'Time';

  @override
  String get absencesColReason => 'Reason';

  @override
  String get absencesColStatus => 'Status';

  @override
  String get eduvidualNotifications => 'Notifications';

  @override
  String get eduvidualNotificationsEmpty => 'No notifications';

  @override
  String get eduvidualUpcoming => 'Upcoming';

  @override
  String get eduvidualUpcomingEmpty => 'No upcoming events';

  @override
  String get eduvidualShowAll => 'All';

  @override
  String get eduvidualTabContent => 'Content';

  @override
  String get eduvidualTabForums => 'Forums';

  @override
  String get eduvidualTabGrades => 'Grades';

  @override
  String get eduvidualForumsEmpty => 'This course has no forums.';

  @override
  String get eduvidualDiscussionsEmpty => 'No posts yet';

  @override
  String get eduvidualPinned => 'Pinned';

  @override
  String get eduvidualGradesEmpty => 'No grades yet';

  @override
  String get eduvidualGradeTotal => 'Course total';

  @override
  String get eduvidualQuizOpen => 'Open quiz in the browser';

  @override
  String get eduvidualQuizAttempts => 'Your attempts';

  @override
  String get eduvidualQuizNoAttempts => 'No attempt yet';

  @override
  String get eduvidualQuizInProgress => 'In progress';

  @override
  String get eduvidualNotFound =>
      'Not found. It may not be loaded for offline use yet.';

  @override
  String eduvidualReplies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count replies',
      one: '1 reply',
    );
    return '$_temp0';
  }

  @override
  String eduvidualQuizAttempt(int number) {
    return 'Attempt $number';
  }

  @override
  String eduvidualQuizTimeLimit(int minutes) {
    return 'Time limit $minutes min';
  }

  @override
  String eduvidualQuizAllowed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count attempts allowed',
      one: '1 attempt allowed',
    );
    return '$_temp0';
  }

  @override
  String eduvidualQuizCloses(String date) {
    return 'Closes $date';
  }

  @override
  String eduvidualQuizPoints(String points) {
    return '$points points';
  }

  @override
  String get eduvidualSubmissionEdit => 'Edit submission';

  @override
  String get eduvidualSubmissionText => 'Online text';

  @override
  String get eduvidualSubmissionFiles => 'Files';

  @override
  String get eduvidualAddFile => 'Add file';

  @override
  String get eduvidualSaveDraft => 'Save as draft';

  @override
  String get eduvidualHandIn => 'Hand in';

  @override
  String get eduvidualHandInConfirmTitle => 'Hand in now?';

  @override
  String get eduvidualHandInConfirm =>
      'Your submission goes to your teacher. Usually you cannot change it afterwards.';

  @override
  String get eduvidualStatement =>
      'I confirm that this submission is my own work.';

  @override
  String get eduvidualSubmissionLocked =>
      'This submission cannot be changed right now.';

  @override
  String get eduvidualSaved => 'Saved';

  @override
  String get eduvidualHandedIn => 'Handed in';

  @override
  String get eduvidualOfflineDraft =>
      'Saving to Eduvidual needs internet. Your text stays on this device until then.';

  @override
  String get eduvidualReply => 'Reply';

  @override
  String get eduvidualSend => 'Send';

  @override
  String get eduvidualNewDiscussion => 'New discussion';

  @override
  String get eduvidualSubject => 'Subject';

  @override
  String get eduvidualMessage => 'Message';

  @override
  String eduvidualUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new notifications',
      one: '1 new notification',
      zero: 'No new notifications',
    );
    return '$_temp0';
  }

  @override
  String get eduvidualOverviewHint => 'Courses, forums and grades';
}
