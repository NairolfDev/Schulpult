/// Global (device-wide) user preferences. Person-specific values such as the
/// student name or class teacher live in `SchoolProfile`.
class UserSettings {
  const UserSettings({
    this.themeMode = 'system',
    this.languageCode = 'system',
    this.accentColor = 'indigo',
    this.subjectColorSource = 'units',
    this.compactDensity = false,
    this.defaultTimetableView = 'week',
    this.mergeDoubleLessons = true,
    this.dimPastLessons = true,
    this.timeAxisMode = 'time',
    this.showLegend = true,
    this.preferLongTeacherNames = false,
    this.startTab = '/home',
    this.absenceThresholdHours = 32,
    this.excuseDeadlineDays = 7,
    this.backgroundSyncEnabled = true,
    this.syncIntervalMinutes = 30,
    this.notifyCancellations = true,
    this.notifySubstitutions = true,
    this.notifyRoomChanges = true,
    this.notifyNewExams = true,
    this.gradePromptsEnabled = true,
    this.corsProxyUrl = '',
    this.checkForUpdates = true,
    this.syncToWatch = true,
    this.calendarSync = false,
    this.homeCardOrder = homeCardIds,
    this.homeHiddenCards = const [],
    this.remindBriefing = false,
    this.remindBriefingMinutes = 405,
    this.remindNextLesson = false,
    this.remindNextLessonLead = 5,
    this.remindExams = true,
    this.remindExamDays = 1,
    this.remindHomework = true,
    this.remindTodos = true,
    this.remindExcuse = true,
    this.remindEveningMinutes = 1080,
    this.liveLesson = false,
    this.amoledDark = false,
    this.accentHue = 265,
    this.appLock = false,
    this.appLockMinutes = 0,
    this.reduceMotion = false,
    this.haptics = true,
  });

  static const themeModes = ['system', 'light', 'dark'];
  static const languages = ['system', 'de', 'en'];
  static const accentColors = [
    'indigo',
    'blue',
    'teal',
    'green',
    'orange',
    'pink',
    'system',
    'custom',
  ];
  static const startTabs = [
    '/home',
    '/timetable',
    '/grades',
    '/absences',
    '/tasks',
    '/messages',
    '/filter',
  ];

  /// Home cards in their default order.
  static const homeCardIds = [
    'now',
    'day',
    'due',
    'news',
    'absences',
    'exams',
    'changes',
    'homework',
    'eduvidual',
    'holidays',
    'messages',
  ];

  /// Known ids from [raw] in that order, followed by any missing ones.
  static List<String> homeOrder(Object? raw) {
    final known = stringList(raw).where(homeCardIds.contains).toSet().toList();
    return List.unmodifiable([...known, ...homeCardIds.where((id) => !known.contains(id))]);
  }

  static List<String> stringList(Object? raw) =>
      raw is List ? raw.map((e) => e.toString()).toList(growable: false) : const [];

  /// Visible home cards in the user's order.
  List<String> get visibleHomeCards =>
      homeCardOrder.where((id) => !homeHiddenCards.contains(id)).toList(growable: false);

  final String themeMode;

  /// `system`, `de` or `en`.
  final String languageCode;

  /// One of [accentColors]: `system` follows the wallpaper (Android 12+) or
  /// the desktop accent, `custom` uses [accentHue].
  final String accentColor;

  /// `units` (calm palette) or `webuntis` (colors configured by the school).
  final String subjectColorSource;
  final bool compactDensity;

  /// `week` or `day`.
  final String defaultTimetableView;
  final bool mergeDoubleLessons;
  final bool dimPastLessons;

  /// `time` (clock labels) or `periods` (1., 2., … from the timegrid).
  final String timeAxisMode;
  final bool showLegend;
  final bool preferLongTeacherNames;
  final String startTab;

  /// Unexcused school hours per school year at which the warning is maxed out.
  final int absenceThresholdHours;
  final int excuseDeadlineDays;
  final bool backgroundSyncEnabled;
  final int syncIntervalMinutes;
  final bool notifyCancellations;
  final bool notifySubstitutions;
  final bool notifyRoomChanges;
  final bool notifyNewExams;
  final bool gradePromptsEnabled;
  final String corsProxyUrl;

  /// Look for new versions on GitHub (or Google Play) when the app starts.
  final bool checkForUpdates;

  /// Send today's and the next days' plan to a paired Wear OS / Apple Watch.
  final bool syncToWatch;

  /// Write exams, cancellations and deadlines into an own device calendar
  /// (Android, iOS).
  final bool calendarSync;

  /// Order of the home cards (all known ids).
  final List<String> homeCardOrder;

  /// Home cards the user switched off.
  final List<String> homeHiddenCards;

  /// Morning summary of the school day.
  final bool remindBriefing;

  /// Time of the morning summary (minutes after midnight).
  final int remindBriefingMinutes;

  /// Notification shortly before each lesson.
  final bool remindNextLesson;

  /// Minutes before a lesson.
  final int remindNextLessonLead;

  /// Reminder before exams.
  final bool remindExams;

  /// Days before an exam.
  final int remindExamDays;

  /// Evening reminder for homework due the next day.
  final bool remindHomework;

  /// Reminders of personal tasks.
  final bool remindTodos;

  /// Reminder the evening before an excuse is due.
  final bool remindExcuse;

  /// Time of evening reminders (minutes after midnight).
  final int remindEveningMinutes;

  /// Android: ongoing notification with a countdown during lessons.
  final bool liveLesson;

  /// Pure black canvas in dark mode (saves power on OLED screens).
  final bool amoledDark;

  /// Hue (0–359) of the accent when [accentColor] is `custom`.
  final int accentHue;

  /// Ask for fingerprint, face or device PIN when opening Schulpult.
  final bool appLock;

  /// Minutes in the background before the lock applies again (0 = immediately).
  final int appLockMinutes;

  /// Turn off decorative animations (also follows the system setting).
  final bool reduceMotion;

  /// Short vibration when checking off items and switching options.
  final bool haptics;

  bool get anyChangeNotification =>
      notifyCancellations ||
      notifySubstitutions ||
      notifyRoomChanges ||
      notifyNewExams;

  bool get anyReminder =>
      remindBriefing ||
      remindNextLesson ||
      remindExams ||
      remindHomework ||
      remindTodos ||
      remindExcuse ||
      liveLesson;

  factory UserSettings.fromJson(Map<String, dynamic> json) {
    String pick(String key, List<String> allowed, String fallback) {
      final value = json[key]?.toString() ?? fallback;
      return allowed.contains(value) ? value : fallback;
    }

    bool flag(String key, bool fallback) {
      final value = json[key];
      if (value is bool) return value;
      if (value is num) return value != 0;
      if (value is String) return value == 'true' || value == '1';
      return fallback;
    }

    int number(String key, int fallback, {int min = 0, int max = 1 << 30}) {
      final value = json[key];
      final parsed = value is num
          ? value.toInt()
          : int.tryParse(value?.toString() ?? '') ?? fallback;
      return parsed.clamp(min, max);
    }

    return UserSettings(
      themeMode: pick('themeMode', themeModes, 'system'),
      languageCode: pick('languageCode', languages, 'system'),
      accentColor: pick('accentColor', accentColors, 'indigo'),
      subjectColorSource:
          pick('subjectColorSource', const ['units', 'webuntis'], 'units'),
      compactDensity: flag('compactDensity', false),
      defaultTimetableView:
          pick('defaultTimetableView', const ['week', 'day'], 'week'),
      mergeDoubleLessons: flag('mergeDoubleLessons', true),
      dimPastLessons: flag('dimPastLessons', true),
      timeAxisMode: pick('timeAxisMode', const ['time', 'periods'], 'time'),
      showLegend: flag('showLegend', true),
      preferLongTeacherNames: flag('preferLongTeacherNames', false),
      startTab: pick('startTab', startTabs, '/home'),
      absenceThresholdHours:
          number('absenceThresholdHours', 32, min: 1, max: 500),
      excuseDeadlineDays: number('excuseDeadlineDays', 7, min: 1, max: 60),
      backgroundSyncEnabled: flag('backgroundSyncEnabled', true),
      syncIntervalMinutes:
          number('syncIntervalMinutes', 30, min: 15, max: 24 * 60),
      notifyCancellations: flag('notifyCancellations', true),
      notifySubstitutions: flag('notifySubstitutions', true),
      notifyRoomChanges: flag('notifyRoomChanges', true),
      notifyNewExams: flag('notifyNewExams', true),
      gradePromptsEnabled: flag('gradePromptsEnabled', true),
      corsProxyUrl: json['corsProxyUrl']?.toString() ?? '',
      checkForUpdates: flag('checkForUpdates', true),
      syncToWatch: flag('syncToWatch', true),
      calendarSync: flag('calendarSync', false),
      homeCardOrder: homeOrder(json['homeCardOrder']),
      homeHiddenCards: stringList(json['homeHiddenCards']).where(homeCardIds.contains).toList(growable: false),
      remindBriefing: flag('remindBriefing', false),
      remindBriefingMinutes: number('remindBriefingMinutes', 405, min: 0, max: 24 * 60 - 1),
      remindNextLesson: flag('remindNextLesson', false),
      remindNextLessonLead: number('remindNextLessonLead', 5, min: 1, max: 30),
      remindExams: flag('remindExams', true),
      remindExamDays: number('remindExamDays', 1, min: 1, max: 7),
      remindHomework: flag('remindHomework', true),
      remindTodos: flag('remindTodos', true),
      remindExcuse: flag('remindExcuse', true),
      remindEveningMinutes: number('remindEveningMinutes', 1080, min: 0, max: 24 * 60 - 1),
      liveLesson: flag('liveLesson', false),
      amoledDark: flag('amoledDark', false),
      accentHue: number('accentHue', 265, min: 0, max: 359),
      appLock: flag('appLock', false),
      appLockMinutes: number('appLockMinutes', 0, min: 0, max: 60),
      reduceMotion: flag('reduceMotion', false),
      haptics: flag('haptics', true),
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode,
        'languageCode': languageCode,
        'accentColor': accentColor,
        'subjectColorSource': subjectColorSource,
        'compactDensity': compactDensity,
        'defaultTimetableView': defaultTimetableView,
        'mergeDoubleLessons': mergeDoubleLessons,
        'dimPastLessons': dimPastLessons,
        'timeAxisMode': timeAxisMode,
        'showLegend': showLegend,
        'preferLongTeacherNames': preferLongTeacherNames,
        'startTab': startTab,
        'absenceThresholdHours': absenceThresholdHours,
        'excuseDeadlineDays': excuseDeadlineDays,
        'backgroundSyncEnabled': backgroundSyncEnabled,
        'syncIntervalMinutes': syncIntervalMinutes,
        'notifyCancellations': notifyCancellations,
        'notifySubstitutions': notifySubstitutions,
        'notifyRoomChanges': notifyRoomChanges,
        'notifyNewExams': notifyNewExams,
        'gradePromptsEnabled': gradePromptsEnabled,
        'corsProxyUrl': corsProxyUrl,
        'checkForUpdates': checkForUpdates,
        'syncToWatch': syncToWatch,
        'calendarSync': calendarSync,
        'homeCardOrder': homeCardOrder,
        'homeHiddenCards': homeHiddenCards,
        'remindBriefing': remindBriefing,
        'remindBriefingMinutes': remindBriefingMinutes,
        'remindNextLesson': remindNextLesson,
        'remindNextLessonLead': remindNextLessonLead,
        'remindExams': remindExams,
        'remindExamDays': remindExamDays,
        'remindHomework': remindHomework,
        'remindTodos': remindTodos,
        'remindExcuse': remindExcuse,
        'remindEveningMinutes': remindEveningMinutes,
        'liveLesson': liveLesson,
        'amoledDark': amoledDark,
        'accentHue': accentHue,
        'appLock': appLock,
        'appLockMinutes': appLockMinutes,
        'reduceMotion': reduceMotion,
        'haptics': haptics,
      };

  UserSettings copyWith({
    String? themeMode,
    String? languageCode,
    String? accentColor,
    String? subjectColorSource,
    bool? compactDensity,
    String? defaultTimetableView,
    bool? mergeDoubleLessons,
    bool? dimPastLessons,
    String? timeAxisMode,
    bool? showLegend,
    bool? preferLongTeacherNames,
    String? startTab,
    int? absenceThresholdHours,
    int? excuseDeadlineDays,
    bool? backgroundSyncEnabled,
    int? syncIntervalMinutes,
    bool? notifyCancellations,
    bool? notifySubstitutions,
    bool? notifyRoomChanges,
    bool? notifyNewExams,
    bool? gradePromptsEnabled,
    String? corsProxyUrl,
    bool? checkForUpdates,
    bool? syncToWatch,
    bool? calendarSync,
    List<String>? homeCardOrder,
    List<String>? homeHiddenCards,
    bool? remindBriefing,
    int? remindBriefingMinutes,
    bool? remindNextLesson,
    int? remindNextLessonLead,
    bool? remindExams,
    int? remindExamDays,
    bool? remindHomework,
    bool? remindTodos,
    bool? remindExcuse,
    int? remindEveningMinutes,
    bool? liveLesson,
    bool? amoledDark,
    int? accentHue,
    bool? appLock,
    int? appLockMinutes,
    bool? reduceMotion,
    bool? haptics,
  }) {
    return UserSettings(
      themeMode: themeMode ?? this.themeMode,
      languageCode: languageCode ?? this.languageCode,
      accentColor: accentColor ?? this.accentColor,
      subjectColorSource: subjectColorSource ?? this.subjectColorSource,
      compactDensity: compactDensity ?? this.compactDensity,
      defaultTimetableView: defaultTimetableView ?? this.defaultTimetableView,
      mergeDoubleLessons: mergeDoubleLessons ?? this.mergeDoubleLessons,
      dimPastLessons: dimPastLessons ?? this.dimPastLessons,
      timeAxisMode: timeAxisMode ?? this.timeAxisMode,
      showLegend: showLegend ?? this.showLegend,
      preferLongTeacherNames:
          preferLongTeacherNames ?? this.preferLongTeacherNames,
      startTab: startTab ?? this.startTab,
      absenceThresholdHours:
          absenceThresholdHours ?? this.absenceThresholdHours,
      excuseDeadlineDays: excuseDeadlineDays ?? this.excuseDeadlineDays,
      backgroundSyncEnabled:
          backgroundSyncEnabled ?? this.backgroundSyncEnabled,
      syncIntervalMinutes: syncIntervalMinutes ?? this.syncIntervalMinutes,
      notifyCancellations: notifyCancellations ?? this.notifyCancellations,
      notifySubstitutions: notifySubstitutions ?? this.notifySubstitutions,
      notifyRoomChanges: notifyRoomChanges ?? this.notifyRoomChanges,
      notifyNewExams: notifyNewExams ?? this.notifyNewExams,
      gradePromptsEnabled: gradePromptsEnabled ?? this.gradePromptsEnabled,
      corsProxyUrl: corsProxyUrl ?? this.corsProxyUrl,
      checkForUpdates: checkForUpdates ?? this.checkForUpdates,
      syncToWatch: syncToWatch ?? this.syncToWatch,
      calendarSync: calendarSync ?? this.calendarSync,
      homeCardOrder: homeCardOrder ?? this.homeCardOrder,
      homeHiddenCards: homeHiddenCards ?? this.homeHiddenCards,
      remindBriefing: remindBriefing ?? this.remindBriefing,
      remindBriefingMinutes: remindBriefingMinutes ?? this.remindBriefingMinutes,
      remindNextLesson: remindNextLesson ?? this.remindNextLesson,
      remindNextLessonLead: remindNextLessonLead ?? this.remindNextLessonLead,
      remindExams: remindExams ?? this.remindExams,
      remindExamDays: remindExamDays ?? this.remindExamDays,
      remindHomework: remindHomework ?? this.remindHomework,
      remindTodos: remindTodos ?? this.remindTodos,
      remindExcuse: remindExcuse ?? this.remindExcuse,
      remindEveningMinutes: remindEveningMinutes ?? this.remindEveningMinutes,
      liveLesson: liveLesson ?? this.liveLesson,
      amoledDark: amoledDark ?? this.amoledDark,
      accentHue: accentHue ?? this.accentHue,
      appLock: appLock ?? this.appLock,
      appLockMinutes: appLockMinutes ?? this.appLockMinutes,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      haptics: haptics ?? this.haptics,
    );
  }
}
