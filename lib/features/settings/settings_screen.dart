import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:units/core/models/school_profile.dart';
import 'package:units/core/models/user_settings.dart';
import 'package:units/core/services/absence_stats.dart';
import 'package:units/core/services/backup_codec.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/sync/device_sync.dart';
import 'package:units/core/services/csv_export.dart';
import 'package:units/core/services/device_calendar.dart';
import 'package:units/core/services/files_bridge.dart';
import 'package:units/core/services/haptics.dart';
import 'package:units/core/services/notification_service.dart';
import 'package:units/core/services/reminder_planner.dart';
import 'package:units/core/services/reminder_scheduler.dart';
import 'package:units/core/services/share_service.dart';
import 'package:units/core/services/system_accent.dart';
import 'package:units/core/services/tray.dart';
import 'package:units/core/services/update_service.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/core/widgets/units_logo.dart';
import 'package:units/features/auth/login_screen.dart';
import 'package:units/features/eduvidual/eduvidual_ui.dart';
import 'package:units/features/eduvidual/materials_ui.dart';
import 'package:units/features/grades/grade_entry_editor.dart';
import 'package:units/features/grades/grade_widgets.dart';
import 'package:units/features/profiles/profile_picker_screen.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/features/update/update_prompt.dart';
import 'package:units/features/home/home_customizer.dart';
import 'package:units/features/lock/app_lock.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/eduvidual_store.dart';
import 'package:units/state/reminder_coordinator.dart';

/// Installed version, read once from the platform's package metadata.
final Future<String> _installedVersion = UpdateService.installedVersion();

/// Wear OS / Apple Watch companions exist for Android and iOS phones.
bool get _watchSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// All preferences, grouped. Global settings plus the active profile's data.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final settings = controller.settings;
    void update(UserSettings next) =>
        unawaited(controller.updateSettings(next));
    final wide = MediaQuery.sizeOf(context).width >= 1000;

    final left = <Widget>[
      _ProfileSection(controller: controller),
      if (controller.activeProfile != null && !controller.isDemo) _EduvidualSection(controller: controller),
      _Section(
        title: l10n.settingsSectionAppearance,
        icon: Icons.palette_outlined,
        children: [
          _ChoiceRow<String>(
            label: l10n.settingsLanguage,
            value: settings.languageCode,
            options: {
              'system': l10n.languageSystemShort,
              'de': l10n.languageGerman,
              'en': l10n.languageEnglish,
            },
            onChanged: (v) => update(settings.copyWith(languageCode: v)),
          ),
          _ChoiceRow<String>(
            label: l10n.settingsTheme,
            value: settings.themeMode,
            options: {
              'system': l10n.settingsThemeSystem,
              'light': l10n.settingsThemeLight,
              'dark': l10n.settingsThemeDark,
            },
            onChanged: (v) => update(settings.copyWith(themeMode: v)),
          ),
          _AccentPicker(settings: settings, onChanged: update),
          if (settings.themeMode != 'light')
            _Switch(
              title: l10n.settingsAmoled,
              subtitle: l10n.settingsAmoledHint,
              value: settings.amoledDark,
              onChanged: (v) => update(settings.copyWith(amoledDark: v)),
            ),
          _ChoiceRow<String>(
            label: l10n.settingsSubjectColors,
            hint: l10n.settingsSubjectColorsHint,
            value: settings.subjectColorSource,
            options: {
              'units': l10n.settingsSubjectColorsUnits,
              'webuntis': l10n.settingsSubjectColorsWebUntis,
            },
            onChanged: (v) => update(settings.copyWith(subjectColorSource: v)),
          ),
          _Switch(
            title: l10n.settingsCompact,
            value: settings.compactDensity,
            onChanged: (v) => update(settings.copyWith(compactDensity: v)),
          ),
          _Switch(
            title: l10n.settingsReduceMotion,
            subtitle: l10n.settingsReduceMotionHint,
            value: settings.reduceMotion,
            onChanged: (v) => update(settings.copyWith(reduceMotion: v)),
          ),
          if (!kIsWeb)
            _Switch(
              title: l10n.settingsHaptics,
              subtitle: l10n.settingsHapticsHint,
              value: settings.haptics,
              onChanged: (v) => update(settings.copyWith(haptics: v)),
            ),
        ],
      ),
      if (AppLockService.isSupported)
        _Section(
          title: l10n.settingsSectionSecurity,
          icon: Icons.lock_outline_rounded,
          children: [
            _Switch(
              title: l10n.settingsAppLock,
              subtitle: l10n.settingsAppLockHint,
              value: settings.appLock,
              onChanged: (v) => _toggleAppLock(context, settings, v, update),
            ),
            if (settings.appLock)
              _Tile(
                title: l10n.settingsAppLockAfter,
                trailing: DropdownButton<int>(
                  isExpanded: context.largeText,
                  value: const [0, 1, 5, 15].contains(settings.appLockMinutes) ? settings.appLockMinutes : 0,
                  underline: const SizedBox.shrink(),
                  borderRadius: BorderRadius.circular(AppTheme.radius),
                  items: [
                    for (final minutes in const [0, 1, 5, 15])
                      DropdownMenuItem(
                        value: minutes,
                        child: Text(minutes == 0 ? l10n.settingsAppLockImmediately : l10n.settingsAppLockMinutes(minutes)),
                      ),
                  ],
                  onChanged: (v) => update(settings.copyWith(appLockMinutes: v ?? 0)),
                ),
              ),
          ],
        ),
      _Section(
        title: l10n.settingsSectionTimetable,
        icon: Icons.calendar_view_week_outlined,
        children: [
          _ChoiceRow<String>(
            label: l10n.settingsDefaultView,
            value: settings.defaultTimetableView,
            options: {
              'week': l10n.timetableViewWeek,
              'day': l10n.timetableViewDay,
            },
            onChanged: (v) =>
                update(settings.copyWith(defaultTimetableView: v)),
          ),
          _Switch(
            title: l10n.settingsMerge,
            subtitle: l10n.settingsMergeHint,
            value: settings.mergeDoubleLessons,
            onChanged: (v) => update(settings.copyWith(mergeDoubleLessons: v)),
          ),
          _Switch(
            title: l10n.settingsDimPast,
            subtitle: l10n.settingsDimPastHint,
            value: settings.dimPastLessons,
            onChanged: (v) => update(settings.copyWith(dimPastLessons: v)),
          ),
          _ChoiceRow<String>(
            label: l10n.settingsTimeAxis,
            value: settings.timeAxisMode,
            options: {
              'time': l10n.settingsTimeAxisTime,
              'periods': l10n.settingsTimeAxisPeriods,
            },
            onChanged: (v) => update(settings.copyWith(timeAxisMode: v)),
          ),
          _Switch(
            title: l10n.settingsLongTeacherNames,
            value: settings.preferLongTeacherNames,
            onChanged: (v) =>
                update(settings.copyWith(preferLongTeacherNames: v)),
          ),
          _Switch(
            title: l10n.settingsShowLegend,
            value: settings.showLegend,
            onChanged: (v) => update(settings.copyWith(showLegend: v)),
          ),
          _Tile(
            title: l10n.settingsStartTab,
            trailing: DropdownButton<String>(
              isExpanded: context.largeText,
              value: settings.startTab,
              underline: const SizedBox.shrink(),
              items: [
                for (final tab in UserSettings.startTabs)
                  DropdownMenuItem(
                    value: tab,
                    child: Text(switch (tab) {
                      '/timetable' => l10n.navTimetable,
                      '/grades' => l10n.navGrades,
                      '/absences' => l10n.navAbsences,
                      '/tasks' => l10n.settingsStartTabTasks,
                      '/messages' => l10n.settingsStartTabMessages,
                      '/filter' => l10n.settingsStartTabFilter,
                      _ => l10n.navHome,
                    }),
                  ),
              ],
              onChanged: (v) => update(settings.copyWith(startTab: v)),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.dashboard_customize_outlined),
            title: Text(l10n.homeCustomize),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showHomeCustomizer(context, controller),
          ),
        ],
      ),
    ];

    final right = <Widget>[
      _Section(
        title: l10n.settingsSectionAbsences,
        icon: Icons.event_busy_outlined,
        children: [
          _Tile(
            title: l10n.settingsThreshold,
            subtitle: l10n.settingsThresholdHint(
              settings.absenceThresholdHours,
            ),
            trailing: _Stepper(
              value: settings.absenceThresholdHours,
              min: 4,
              max: 200,
              step: 2,
              onChanged: (v) =>
                  update(settings.copyWith(absenceThresholdHours: v)),
            ),
          ),
          _Tile(
            title: l10n.settingsDeadline,
            subtitle: l10n.settingsDeadlineValue(settings.excuseDeadlineDays),
            trailing: _Stepper(
              value: settings.excuseDeadlineDays,
              min: 1,
              max: 60,
              onChanged: (v) =>
                  update(settings.copyWith(excuseDeadlineDays: v)),
            ),
          ),
        ],
      ),
      _Section(
        title: l10n.settingsSectionGrades,
        icon: Icons.school_outlined,
        children: [
          _Switch(
            title: l10n.settingsGradePrompts,
            subtitle: l10n.settingsGradePromptsHint,
            value: settings.gradePromptsEnabled,
            onChanged: (v) => update(settings.copyWith(gradePromptsEnabled: v)),
          ),
          _Tile(
            title: l10n.settingsGradeKey,
            subtitle: controller.gradeBook.gradeKey.thresholds
                .asMap()
                .entries
                .map(
                  (e) =>
                      '${e.key + 1}: ≥${e.value.toStringAsFixed(e.value == e.value.roundToDouble() ? 0 : 1)} %',
                )
                .join('  '),
            onTap: () async {
              final key = await showGradeKeyDialog(
                context,
                controller.gradeBook.gradeKey,
              );
              if (key != null) {
                await controller.updateGradeBook(
                  controller.gradeBook.copyWith(gradeKey: key),
                );
              }
            },
          ),
          _Tile(
            title: l10n.gradesExportCsv,
            leading: Icons.table_chart_outlined,
            onTap: () => _exportGradesCsv(context, controller),
          ),
        ],
      ),
      _Section(
        title: l10n.settingsBackup,
        icon: Icons.save_alt_outlined,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              l10n.settingsBackupHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          _Tile(
            title: l10n.settingsBackupExport,
            leading: Icons.upload_outlined,
            onTap: () => _exportBackup(controller),
          ),
          _Tile(
            title: l10n.settingsBackupImport,
            leading: Icons.download_outlined,
            onTap: () => _importBackup(context, controller),
          ),
          _Tile(
            title: l10n.absencesExportCsv,
            leading: Icons.table_chart_outlined,
            onTap: () => _exportAbsencesCsv(context, controller),
          ),
        ],
      ),
      _DeviceSyncSection(controller: controller),
      _Section(
        title: l10n.settingsSectionNotifications,
        icon: Icons.notifications_outlined,
        children: [
          if (kIsWeb || !const {TargetPlatform.android, TargetPlatform.windows}.contains(defaultTargetPlatform))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                l10n.settingsNotifyAndroidOnly,
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.colors.textTertiary,
                ),
              ),
            ),
          if (Tray.canAutostart)
            ValueListenableBuilder<bool?>(
              valueListenable: Tray.autostart,
              builder: (context, on, _) => _Switch(
                title: l10n.trayAutostart,
                subtitle: l10n.settingsAutostartHint,
                value: on ?? false,
                onChanged: (v) => unawaited(Tray.setAutostart(v)),
              ),
            ),
          _Switch(
            title: l10n.settingsBackgroundSync,
            subtitle: l10n.settingsBackgroundSyncHint,
            value: settings.backgroundSyncEnabled,
            onChanged: (v) =>
                update(settings.copyWith(backgroundSyncEnabled: v)),
          ),
          if (settings.backgroundSyncEnabled) ...[
            _Tile(
              title: l10n.settingsInterval,
              trailing: DropdownButton<int>(
                isExpanded: context.largeText,
                value:
                    const [
                      15,
                      30,
                      60,
                      120,
                      240,
                    ].contains(settings.syncIntervalMinutes)
                    ? settings.syncIntervalMinutes
                    : 30,
                underline: const SizedBox.shrink(),
                items: [
                  for (final m in const [15, 30, 60, 120, 240])
                    DropdownMenuItem(
                      value: m,
                      child: Text(l10n.settingsIntervalValue(m)),
                    ),
                ],
                onChanged: (v) =>
                    update(settings.copyWith(syncIntervalMinutes: v)),
              ),
            ),
            _Switch(
              title: l10n.settingsNotifyCancellations,
              value: settings.notifyCancellations,
              onChanged: (v) =>
                  update(settings.copyWith(notifyCancellations: v)),
            ),
            _Switch(
              title: l10n.settingsNotifySubstitutions,
              value: settings.notifySubstitutions,
              onChanged: (v) =>
                  update(settings.copyWith(notifySubstitutions: v)),
            ),
            _Switch(
              title: l10n.settingsNotifyRooms,
              value: settings.notifyRoomChanges,
              onChanged: (v) => update(settings.copyWith(notifyRoomChanges: v)),
            ),
            _Switch(
              title: l10n.settingsNotifyExams,
              value: settings.notifyNewExams,
              onChanged: (v) => update(settings.copyWith(notifyNewExams: v)),
            ),
          ],
          if (_watchSupported)
            _Switch(
              title: l10n.settingsSyncWatch,
              subtitle: l10n.settingsSyncWatchHint,
              value: settings.syncToWatch,
              onChanged: (v) => update(settings.copyWith(syncToWatch: v)),
            ),
          if (DeviceCalendar.isSupported)
            _Switch(
              title: l10n.settingsCalendarSync,
              subtitle: l10n.settingsCalendarSyncHint,
              value: settings.calendarSync,
              onChanged: (v) async {
                if (v && !await DeviceCalendar.requestAccess()) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.settingsCalendarDenied)));
                  }
                  return;
                }
                update(settings.copyWith(calendarSync: v));
              },
            ),
        ],
      ),
      if (NotificationService.isSupported)
        _Section(
          title: l10n.settingsSectionReminders,
          icon: Icons.alarm_outlined,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                NotificationService.canSchedule
                    ? l10n.settingsRemindersHint
                    : '${l10n.settingsRemindersHint} ${l10n.settingsRemindersLinuxHint}',
                style: TextStyle(fontSize: 12.5, color: context.colors.textTertiary),
              ),
            ),
            _Switch(
              title: l10n.settingsRemindBriefing,
              subtitle: l10n.settingsRemindBriefingHint,
              value: settings.remindBriefing,
              onChanged: (v) => update(settings.copyWith(remindBriefing: v)),
            ),
            if (settings.remindBriefing)
              _TimeTile(
                title: l10n.settingsRemindAt(_hhmm(settings.remindBriefingMinutes)),
                minutes: settings.remindBriefingMinutes,
                onChanged: (m) => update(settings.copyWith(remindBriefingMinutes: m)),
              ),
            _Switch(
              title: l10n.settingsRemindNextLesson,
              subtitle: l10n.settingsRemindNextLessonHint(settings.remindNextLessonLead),
              value: settings.remindNextLesson,
              onChanged: (v) => update(settings.copyWith(remindNextLesson: v)),
            ),
            if (settings.remindNextLesson)
              _Tile(
                title: l10n.settingsRemindNextLessonHint(settings.remindNextLessonLead),
                trailing: DropdownButton<int>(
                  isExpanded: context.largeText,
                  value: const [2, 5, 10, 15].contains(settings.remindNextLessonLead)
                      ? settings.remindNextLessonLead
                      : 5,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final m in const [2, 5, 10, 15])
                      DropdownMenuItem(value: m, child: Text('$m min')),
                  ],
                  onChanged: (v) => update(settings.copyWith(remindNextLessonLead: v)),
                ),
              ),
            if (NotificationService.isAndroid)
              _Switch(
                title: l10n.settingsLiveLesson,
                subtitle: l10n.settingsLiveLessonHint,
                value: settings.liveLesson,
                onChanged: (v) => update(settings.copyWith(liveLesson: v)),
              ),
            _Switch(
              title: l10n.settingsRemindExams,
              subtitle: l10n.settingsRemindExamDays(settings.remindExamDays),
              value: settings.remindExams,
              onChanged: (v) => update(settings.copyWith(remindExams: v)),
            ),
            if (settings.remindExams)
              _Tile(
                title: l10n.settingsRemindExamDays(settings.remindExamDays),
                trailing: DropdownButton<int>(
                  isExpanded: context.largeText,
                  value: const [1, 2, 3, 5, 7].contains(settings.remindExamDays) ? settings.remindExamDays : 1,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final d in const [1, 2, 3, 5, 7])
                      DropdownMenuItem(value: d, child: Text(l10n.settingsRemindDaysShort(d))),
                  ],
                  onChanged: (v) => update(settings.copyWith(remindExamDays: v)),
                ),
              ),
            _Switch(
              title: l10n.settingsRemindHomework,
              value: settings.remindHomework,
              onChanged: (v) => update(settings.copyWith(remindHomework: v)),
            ),
            _Switch(
              title: l10n.settingsRemindTodos,
              subtitle: l10n.settingsRemindTodosHint,
              value: settings.remindTodos,
              onChanged: (v) => update(settings.copyWith(remindTodos: v)),
            ),
            _Switch(
              title: l10n.settingsRemindExcuse,
              subtitle: l10n.settingsRemindExcuseHint,
              value: settings.remindExcuse,
              onChanged: (v) => update(settings.copyWith(remindExcuse: v)),
            ),
            if (settings.remindExams || settings.remindHomework || settings.remindExcuse)
              _TimeTile(
                title: l10n.settingsRemindEvening,
                minutes: settings.remindEveningMinutes,
                onChanged: (m) => update(settings.copyWith(remindEveningMinutes: m)),
              ),
            _Tile(
              title: l10n.settingsRemindTest,
              subtitle: l10n.settingsRemindPlanned(
                ReminderPlanner.plan(ReminderCoordinator.inputFor(controller), l10n).length,
              ),
              leading: Icons.notifications_active_outlined,
              onTap: () async {
                await NotificationService.requestPermission();
                await ReminderScheduler.showNow(
                  PlannedReminder(
                    id: ReminderPlanner.idFor(ReminderKind.briefing, 'test'),
                    kind: ReminderKind.briefing,
                    at: controller.now,
                    title: 'Schulpult',
                    body: l10n.settingsRemindTestBody,
                    payload: 'units://home',
                  ),
                  l10n,
                );
              },
            ),
          ],
        ),
      _Section(
        title: l10n.settingsSectionData,
        icon: Icons.storage_outlined,
        children: [
          _Tile(
            title: l10n.settingsDiagnostics,
            subtitle: l10n.settingsDiagnosticsHint,
            leading: Icons.network_check,
            onTap: controller.isAuthenticated
                ? () => _diagnostics(context, controller)
                : null,
          ),
          _Tile(
            title: l10n.settingsClearCache,
            subtitle: l10n.settingsClearCacheHint,
            leading: Icons.cleaning_services_outlined,
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              await controller.clearCache();
              messenger.showSnackBar(
                SnackBar(content: Text(l10n.settingsCacheCleared)),
              );
            },
          ),
          if (kIsWeb)
            _ProxyField(
              value: settings.corsProxyUrl,
              onSaved: (v) => update(settings.copyWith(corsProxyUrl: v)),
            ),
        ],
      ),
      _Section(
        title: l10n.settingsSectionAbout,
        icon: Icons.info_outline,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                const UnitsLogo(size: 44),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Schulpult',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      FutureBuilder<String>(
                        future: _installedVersion,
                        builder: (context, snapshot) => Text(
                          l10n.settingsVersion(
                            snapshot.data ?? UpdateService.fallbackVersion,
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.settingsAboutText,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!kIsWeb) ...[
            _Switch(
              title: l10n.settingsCheckUpdates,
              subtitle: l10n.settingsCheckUpdatesHint,
              value: settings.checkForUpdates,
              onChanged: (v) => update(settings.copyWith(checkForUpdates: v)),
            ),
            _Tile(
              title: l10n.settingsCheckNow,
              leading: Icons.system_update_outlined,
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                final version = await _installedVersion;
                if (!context.mounted) return;
                final outcome = await UpdatePrompter(
                  busy: () => controller.isSyncing || controller.eduvidual.docsSyncing,
                ).checkNow(() => context);
                final message = switch (outcome) {
                  UpdateCheckOutcome.upToDate => l10n.updateUpToDate(version),
                  UpdateCheckOutcome.failed => l10n.updateCheckFailed,
                  _ => null,
                };
                if (message != null) {
                  messenger.showSnackBar(SnackBar(content: Text(message)));
                }
              },
            ),
          ],
          _Tile(
            title: l10n.settingsShortcuts,
            leading: Icons.keyboard_outlined,
            onTap: () => showShortcutsHelp(context),
          ),
          _Tile(
            title: MaterialLocalizations.of(context).licensesPageTitle,
            leading: Icons.description_outlined,
            onTap: () async {
              final version = await _installedVersion;
              if (!context.mounted) return;
              showLicensePage(
                context: context,
                applicationName: 'Schulpult',
                applicationVersion: version,
              );
            },
          ),
        ],
      ),
    ];

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          ContentWidth(
            maxWidth: 1200,
            child: PageHeader(title: l10n.settingsTitle),
          ),
          ContentWidth(
            maxWidth: 1200,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Column(children: left)),
                        const SizedBox(width: 16),
                        Expanded(child: Column(children: right)),
                      ],
                    )
                  : Column(children: [...left, ...right]),
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _exportBackup(AppController controller) async {
    final json = BackupCodec.encode(
      gradeBook: controller.gradeBook,
      planner: controller.planner.data,
      now: controller.now,
    );
    await ShareService.bytes(
      Uint8List.fromList(utf8.encode(json)),
      name: 'units-backup.json',
      mimeType: 'application/json',
    );
  }

  static Future<void> _exportGradesCsv(
    BuildContext context,
    AppController controller,
  ) async {
    final l10n = context.l10n;
    final csv = CsvExport.grades(
      controller.gradeBook,
      header: l10n.csvGradesHeader.split(';'),
      category: (e) => categoryLabel(l10n, e.category),
      status: (e) => e.hasResult ? '' : l10n.gradesPendingCount(1),
      decimal: Localizations.localeOf(context).languageCode == 'de' ? ',' : '.',
    );
    await ShareService.bytes(
      Uint8List.fromList(utf8.encode(csv)),
      name: 'units-noten.csv',
      mimeType: 'text/csv',
    );
  }

  static Future<void> _exportAbsencesCsv(
    BuildContext context,
    AppController controller,
  ) async {
    final l10n = context.l10n;
    final csv = CsvExport.absences(
      controller.absences,
      header: l10n.csvAbsencesHeader.split(';'),
      hours: (a) => AbsenceStats.lessonUnits(
        a,
        controller.masterData.timegrid,
        holidays: controller.holidays,
      ),
      yes: l10n.commonYes,
      no: l10n.commonNo,
    );
    await ShareService.bytes(
      Uint8List.fromList(utf8.encode(csv)),
      name: 'units-fehlzeiten.csv',
      mimeType: 'text/csv',
    );
  }

  /// Reads a backup from a file; falls back to pasting the text.
  static Future<void> _importBackup(
    BuildContext context,
    AppController controller,
  ) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    String? raw;
    final source = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.settingsBackupImport),
        content: Text(l10n.settingsImportGradesHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'paste'),
            child: Text(l10n.settingsPasteInstead),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, 'file'),
            icon: const Icon(Icons.folder_open_outlined),
            label: Text(l10n.settingsImportChoose),
          ),
        ],
      ),
    );
    if (source == null || !context.mounted) return;
    if (source == 'file') {
      try {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['json'],
        );
        if (file == null) return;
        raw = await file.xFile.readAsString();
      } catch (_) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.settingsImportFailed)));
        return;
      }
    } else {
      raw = await _pasteDialog(context);
    }
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final contents = BackupCodec.decode(raw);
      final book = contents.gradeBook;
      if (book != null) {
        await controller.updateGradeBook(BackupCodec.mergeGrades(controller.gradeBook, book));
      }
      final planner = contents.planner;
      if (planner != null) {
        await controller.planner.replace(BackupCodec.mergePlanner(controller.planner.data, planner));
      }
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.settingsImported(contents.itemCount))),
      );
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.settingsImportFailed)));
    }
  }

  static Future<String?> _pasteDialog(BuildContext context) async {
    final l10n = context.l10n;
    final text = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.settingsBackupImport),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: text,
            maxLines: 8,
            decoration: InputDecoration(hintText: l10n.settingsImportGradesHint),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, text.text),
            child: Text(l10n.commonOk),
          ),
        ],
      ),
    );
    text.dispose();
    return raw;
  }

  static Future<void> _diagnostics(
    BuildContext context,
    AppController controller,
  ) async {
    final l10n = context.l10n;
    final future = controller.probeEndpoints();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.settingsDiagnostics),
        content: SizedBox(
          width: 420,
          child: FutureBuilder<Map<String, String>>(
            future: future,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const SizedBox(
                  height: 120,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final colors = context.colors;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final e in snapshot.data!.entries)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        e.value == 'ok'
                            ? Icons.check_circle
                            : Icons.remove_circle_outline,
                        color: e.value == 'ok'
                            ? colors.signalSuccess
                            : colors.textTertiary,
                      ),
                      title: Text(e.key),
                      trailing: Text(
                        switch (e.value) {
                          'ok' => l10n.settingsDiagnosticsOk,
                          'forbidden' => l10n.diagStatusForbidden,
                          'missing' => l10n.diagStatusMissing,
                          'offline' => l10n.diagStatusOffline,
                          _ => l10n.diagStatusError,
                        },
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonClose),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Profile
// -----------------------------------------------------------------------------

/// Eduvidual account of the active profile: status, sync, connect/disconnect.
/// Size of the downloaded course files, with "Clear". Measured again when
/// downloads come or go (not on every sync).
class _DownloadsTile extends StatefulWidget {
  const _DownloadsTile({required this.store});

  final EduvidualStore store;

  @override
  State<_DownloadsTile> createState() => _DownloadsTileState();
}

class _DownloadsTileState extends State<_DownloadsTile> {
  int? _version;
  late Future<int> _size;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final store = widget.store;
    if (_version != store.downloadsVersion) {
      _version = store.downloadsVersion;
      _size = store.downloadsSize();
    }
    return FutureBuilder<int>(
      future: _size,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        return ListTile(
          leading: const Icon(Icons.download_done_rounded),
          title: Text(l10n.materialsStorage),
          subtitle: bytes == null
              ? null
              : Text(bytes == 0 ? l10n.materialsStorageEmpty : formatFileSize(bytes, l10n.localeName)),
          trailing: TextButton(
            onPressed: (bytes ?? 0) == 0 ? null : () => unawaited(store.deleteDownloads()),
            child: Text(l10n.materialsStorageClear),
          ),
        );
      },
    );
  }
}

class _EduvidualSection extends StatelessWidget {
  const _EduvidualSection({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final store = controller.eduvidual;
    final dates = Dates.of(context);
    final synced = store.lastSyncedAt;
    return _Section(
      title: l10n.eduvidualTitle,
      icon: Icons.school_outlined,
      children: [
        if (!store.isConnected)
          ListTile(
            title: Text(l10n.eduvidualNotConnected),
            subtitle: Text(kIsWeb ? l10n.eduvidualWebHint : l10n.eduvidualConnectHint),
            trailing: kIsWeb
                ? null
                : FilledButton(
                    onPressed: () => unawaited(showEduvidualConnectSheet(context, controller)),
                    child: Text(l10n.eduvidualConnect),
                  ),
          )
        else ...[
          ListTile(
            title: Text(l10n.eduvidualConnected(store.account?.fullName ?? '')),
            subtitle: store.error != null
                ? ErrorNotice(error: store.error!)
                : Text(synced == null
                    ? l10n.eduvidualNeverSynced
                    : l10n.eduvidualLastSync('${dates.medium(synced)} ${dates.time(synced)}')),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (store.needsReconnect)
                  FilledButton(
                    onPressed: () => unawaited(showEduvidualConnectSheet(context, controller)),
                    child: Text(l10n.eduvidualReconnect),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: store.isSyncing ? null : () => unawaited(store.refresh()),
                    icon: const Icon(Icons.sync, size: 18),
                    label: Text(l10n.eduvidualSyncNow),
                  ),
                OutlinedButton.icon(
                  onPressed: () => unawaited(showEduvidualCourses(context, controller)),
                  icon: const Icon(Icons.class_outlined, size: 18),
                  label: Text('${l10n.eduvidualCourses} (${store.currentCourses.length})'),
                ),
                TextButton(
                  onPressed: () => unawaited(_disconnect(context)),
                  child: Text(l10n.eduvidualDisconnect),
                ),
              ],
            ),
          ),
          _DownloadsTile(store: store),
          // Android: on a Chromebook/Googlebook or a monitor; a folder set
          // there stays visible when the monitor is unplugged.
          if (EduvidualStore.documentsSupported || FilesBridge.isAndroid)
            ValueListenableBuilder<bool>(
              valueListenable: FilesBridge.desktop,
              builder: (context, _, _) => EduvidualStore.canSyncDocs || store.docsFolder != null
                  ? _documents(context, store)
                  : const SizedBox.shrink(),
            ),
        ],
      ],
    );
  }

  Widget _documents(BuildContext context, EduvidualStore store) {
    final l10n = context.l10n;
    final dates = Dates.of(context);
    final folder = store.docsFolder;
    final result = store.docsResult;
    final synced = store.docsSyncedAt;
    final canSync = EduvidualStore.canSyncDocs;
    final folderError = store.docsError is DocsFolderException;
    Future<void> choose() => pickDocsFolder(context, store);

    Future<void> remove() async {
      final old = store.docsFolder;
      await store.setDocsFolder(null);
      await store.releaseDocsFolder(old);
    }

    // A higher limit loads the skipped files right away.
    Future<void> setLimit(int? mb) async {
      if (mb == null) return;
      final old = store.docsLimitMb;
      await store.setDocsLimitMb(mb);
      if (mb == 0 || (old != 0 && mb > old)) await store.syncDocuments();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        ListTile(
          leading: const Icon(Icons.folder_copy_outlined),
          title: Text(l10n.eduvidualDocsTitle),
          subtitle: Text(folder == null
              ? l10n.eduvidualDocsHint
              : [
                  _docsFolderLabel(folder, l10n),
                  if (synced != null) l10n.eduvidualLastSync('${dates.medium(synced)} ${dates.time(synced)}'),
                ].join('\n')),
        ),
        if (!canSync)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(l10n.eduvidualDocsNeedsDesktop, style: Theme.of(context).textTheme.bodySmall),
          ),
        if (store.docsSyncing)
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: LinearProgressIndicator())
        else if (store.docsError != null)
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: ErrorNotice(error: store.docsError!))
        else if (result != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              [
                l10n.eduvidualDocsResult(result.downloaded, result.notes, result.unchanged),
                if (result.skipped > 0) l10n.eduvidualDocsSkipped(result.skipped),
                if (result.failed.isNotEmpty) l10n.eduvidualDocsFailed(result.failed.length),
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (folder == null || folderError)
                FilledButton.icon(
                  onPressed: () => unawaited(choose()),
                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                  label: Text(folderError ? l10n.eduvidualDocsChooseAgain : l10n.eduvidualDocsChoose),
                ),
              if (folder != null) ...[
                OutlinedButton.icon(
                  onPressed: store.docsSyncing || !canSync ? null : () => unawaited(store.syncDocuments()),
                  icon: const Icon(Icons.download, size: 18),
                  label: Text(l10n.eduvidualDocsSyncNow),
                ),
                if (!folder.startsWith('content://'))
                  TextButton(
                    onPressed: () => unawaited(launchUrl(Uri.directory(folder))),
                    child: Text(l10n.eduvidualDocsOpen),
                  ),
                if (!folderError) TextButton(onPressed: () => unawaited(choose()), child: Text(l10n.eduvidualDocsChoose)),
                TextButton(
                  onPressed: () => unawaited(remove()),
                  child: Text(l10n.eduvidualDocsRemove),
                ),
              ],
            ],
          ),
        ),
        if (folder != null)
          _Tile(
            title: l10n.eduvidualDocsLimit,
            trailing: DropdownButton<int>(
              isExpanded: context.largeText,
              value: const [50, 200, 1000, 0].contains(store.docsLimitMb)
                  ? store.docsLimitMb
                  : EduvidualStore.defaultDocsLimitMb,
              underline: const SizedBox.shrink(),
              items: [
                for (final mb in const [50, 200, 1000, 0])
                  DropdownMenuItem(
                    value: mb,
                    child: Text(mb == 0 ? l10n.eduvidualDocsLimitNone : mb >= 1000 ? '${mb ~/ 1000} GB' : '$mb MB'),
                  ),
              ],
              onChanged: (v) => unawaited(setLimit(v)),
            ),
          ),
      ],
    );
  }

  Future<void> _disconnect(BuildContext context) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.eduvidualDisconnect),
        content: Text(l10n.eduvidualDisconnectConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.commonCancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.eduvidualDisconnect)),
        ],
      ),
    );
    if (ok == true) await controller.eduvidual.disconnect();
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final profile = controller.activeProfile;
    if (profile == null) return const SizedBox.shrink();
    final others = controller.profiles
        .where((p) => p.id != profile.id && !p.isDemo)
        .toList();
    void save(SchoolProfile next) => unawaited(controller.updateProfile(next));

    return _Section(
      title: l10n.settingsSectionProfile,
      icon: Icons.person_outline,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: ProfileCard(profile: profile, active: true),
        ),
        if (!profile.isDemo) ...[
          _TextSetting(
            key: ValueKey('name-${profile.id}'),
            label: l10n.settingsStudentName,
            value: profile.studentNameOverride,
            autoValue: profile.studentDisplayName,
            icon: Icons.badge_outlined,
            onSaved: (v) => save(profile.copyWith(studentNameOverride: v)),
          ),
          _TextSetting(
            key: ValueKey('teacher-${profile.id}'),
            label: l10n.settingsClassTeacher,
            value: profile.classTeacherOverride,
            autoValue: profile.classTeacherAuto,
            icon: Icons.supervisor_account_outlined,
            onSaved: (v) => save(profile.copyWith(classTeacherOverride: v)),
          ),
          _Switch(
            title: l10n.settingsSelfAuthorized,
            subtitle: l10n.settingsSelfAuthorizedHint,
            value: profile.isSelfAuthorized,
            onChanged: (v) => save(profile.copyWith(isSelfAuthorized: v)),
          ),
          _TextSetting(
            key: ValueKey('school-${profile.id}'),
            label: l10n.settingsSchoolName,
            value: profile.schoolDisplayName,
            hint: l10n.settingsSchoolHint,
            icon: Icons.school_outlined,
            onSaved: (v) => save(profile.copyWith(schoolDisplayName: v)),
          ),
          _TextSetting(
            key: ValueKey('address-${profile.id}'),
            label: l10n.settingsSchoolAddress,
            value: profile.schoolAddress,
            icon: Icons.place_outlined,
            onSaved: (v) => save(profile.copyWith(schoolAddress: v)),
          ),
        ],
        if (others.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Text(
              l10n.settingsOtherProfiles,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          for (final other in others)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: ProfileCard(
                profile: other,
                onTap: () => controller.activateProfile(other.id),
                onRemove: () async {
                  if (await confirmRemoveProfile(context, other)) {
                    await controller.removeProfile(other.id);
                  }
                },
              ),
            ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: controller.beginAddProfile,
                icon: const Icon(Icons.add),
                label: Text(l10n.profilesAdd),
              ),
              if (!profile.isDemo)
                TextButton.icon(
                  onPressed: controller.signOut,
                  icon: const Icon(Icons.logout),
                  label: Text(l10n.settingsSignOut),
                ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.signalDanger,
                ),
                onPressed: () async {
                  if (await confirmRemoveProfile(context, profile)) {
                    await controller.removeProfile(profile.id);
                  }
                },
                icon: const Icon(Icons.delete_outline),
                label: Text(l10n.loginRemoveProfile),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Building blocks
// -----------------------------------------------------------------------------

/// "Geräte synchronisieren": Firebase login, status, sign out.
class _DeviceSyncSection extends StatelessWidget {
  const _DeviceSyncSection({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sync = controller.sync;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final last = sync.lastSyncedAt;
        final status = sync.isSyncing
            ? l10n.deviceSyncRunning
            : sync.error != null
                ? deviceSyncErrorText(l10n, sync.error!)
                : last == null
                    ? l10n.deviceSyncNever
                    : l10n.deviceSyncLast(MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(last)));
        return _Section(
          title: l10n.deviceSyncTitle,
          icon: Icons.devices_outlined,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(l10n.deviceSyncHint, style: Theme.of(context).textTheme.bodySmall),
            ),
            if (!sync.signedIn)
              _Tile(
                title: l10n.deviceSyncSignIn,
                subtitle: sync.error == null ? null : status,
                leading: Icons.login,
                onTap: () => showDialog<void>(context: context, builder: (_) => _DeviceSyncLogin(sync: sync)),
              )
            else ...[
              _Tile(
                title: sync.email ?? '',
                subtitle: status,
                leading: Icons.sync,
                trailing: sync.isSyncing ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                onTap: sync.isSyncing ? null : () => sync.syncNow(),
              ),
              _Tile(title: l10n.deviceSyncSignOut, leading: Icons.logout, onTap: () => sync.signOut()),
            ],
          ],
        );
      },
    );
  }
}

String deviceSyncErrorText(AppLocalizations l10n, String code) => switch (code) {
      'network' => l10n.deviceSyncErrorNetwork,
      'INVALID_LOGIN_CREDENTIALS' || 'INVALID_PASSWORD' || 'EMAIL_NOT_FOUND' => l10n.deviceSyncErrorCredentials,
      'EMAIL_EXISTS' => l10n.deviceSyncErrorExists,
      'WEAK_PASSWORD' => l10n.deviceSyncErrorWeak,
      'INVALID_EMAIL' || 'MISSING_EMAIL' => l10n.deviceSyncErrorEmail,
      'keyring' => l10n.deviceSyncErrorKeyring,
      'TOKEN_EXPIRED' || 'USER_NOT_FOUND' || 'INVALID_REFRESH_TOKEN' || 'USER_DISABLED' => l10n.deviceSyncErrorSignedOut,
      _ => l10n.deviceSyncErrorOther(code),
    };

class _DeviceSyncLogin extends StatefulWidget {
  const _DeviceSyncLogin({required this.sync});

  final DeviceSync sync;

  @override
  State<_DeviceSyncLogin> createState() => _DeviceSyncLoginState();
}

class _DeviceSyncLoginState extends State<_DeviceSyncLogin> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _go({bool create = false, bool reset = false}) async {
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (reset) {
        await widget.sync.sendPasswordReset(_email.text);
        if (mounted) setState(() => _message = l10n.deviceSyncResetSent);
      } else {
        await widget.sync.signIn(_email.text, _password.text, create: create);
        if (mounted) Navigator.pop(context);
        return;
      }
    } on SyncException catch (e) {
      if (mounted) setState(() => _message = deviceSyncErrorText(l10n, e.code));
    } catch (e) {
      if (mounted) setState(() => _message = deviceSyncErrorText(l10n, e is SecretStoreUnavailableException ? 'keyring' : '$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.deviceSyncTitle),
      content: SizedBox(
        width: 380,
        child: AutofillGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.deviceSyncLoginHint, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(labelText: l10n.deviceSyncEmail),
              ),
              TextField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(labelText: l10n.deviceSyncPassword),
                onSubmitted: (_) => _busy ? null : _go(),
              ),
              if (_message != null) ...[
                const SizedBox(height: 12),
                Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              const SizedBox(height: 8),
              TextButton(onPressed: _busy ? null : () => _go(reset: true), child: Text(l10n.deviceSyncForgot)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(l10n.commonCancel)),
        TextButton(onPressed: _busy ? null : () => _go(create: true), child: Text(l10n.deviceSyncCreate)),
        FilledButton(onPressed: _busy ? null : _go, child: Text(l10n.deviceSyncSignIn)),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SectionCard(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: colors.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.title,
    this.subtitle,
    this.trailing,
    this.leading,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final IconData? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Large text: controls move below the title instead of squeezing it.
    if (trailing != null && context.largeText) {
      return ListTile(
        leading: leading != null ? Icon(leading) : null,
        title: Text(title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (subtitle != null) Text(subtitle!),
            Align(alignment: AlignmentDirectional.centerStart, child: trailing),
          ],
        ),
        onTap: onTap,
      );
    }
    return ListTile(
      leading: leading != null ? Icon(leading) : null,
      title: Text(title),
      subtitle: subtitle != null ? Text(subtitle!) : null,
      trailing:
          trailing ?? (onTap != null ? const Icon(Icons.chevron_right) : null),
      onTap: onTap,
    );
  }
}

String _hhmm(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

/// A time of day setting (minutes after midnight).
class _TimeTile extends StatelessWidget {
  const _TimeTile({required this.title, required this.minutes, required this.onChanged});

  final String title;
  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return _Tile(
      title: title,
      leading: Icons.schedule_outlined,
      trailing: Text(_hhmm(minutes), style: Theme.of(context).textTheme.titleSmall),
      onTap: () async {
        final picked = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
        );
        if (picked != null) onChanged(picked.hour * 60 + picked.minute);
      },
    );
  }
}

/// Turning the lock on asks for the device prompt first, so nobody locks
/// themselves out on a device without a screen lock.
Future<void> _toggleAppLock(
  BuildContext context,
  UserSettings settings,
  bool enable,
  void Function(UserSettings) update,
) async {
  if (!enable) {
    update(settings.copyWith(appLock: false));
    return;
  }
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (!await AppLockService.available()) {
    messenger?.showSnackBar(SnackBar(content: Text(l10n.settingsAppLockUnavailable)));
    return;
  }
  if (await AppLockService.authenticate(l10n.settingsAppLockConfirm)) {
    update(settings.copyWith(appLock: true));
  }
}

/// Accent swatches: six presets, the system color (wallpaper / desktop
/// accent, where available) and a custom hue with a slider.
class _AccentPicker extends StatelessWidget {
  const _AccentPicker({required this.settings, required this.onChanged});

  final UserSettings settings;
  final void Function(UserSettings) onChanged;

  static String _name(AppLocalizations l10n, String key) => switch (key) {
        'blue' => l10n.accentBlue,
        'teal' => l10n.accentTeal,
        'green' => l10n.accentGreen,
        'orange' => l10n.accentOrange,
        'pink' => l10n.accentPink,
        'system' => l10n.accentSystem,
        'custom' => l10n.accentCustom,
        _ => l10n.accentIndigo,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return ValueListenableBuilder<Color?>(
      valueListenable: SystemAccent.color,
      builder: (context, system, _) {
        final keys = [
          for (final key in UserSettings.accentColors)
            if (key != 'system' || system != null || settings.accentColor == 'system') key,
        ];
        final selected = settings.accentColor;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.settingsAccent, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final key in keys)
                    _Swatch(
                      color: switch (key) {
                        'system' => AccentPalette.resolve('system', Brightness.light, system: system),
                        'custom' => AccentPalette.fromHue(settings.accentHue, Brightness.light),
                        _ => AccentPalette.swatch(key),
                      },
                      gradient: key == 'custom'
                          ? const SweepGradient(colors: [
                              Color(0xFFEF4444), Color(0xFFF59E0B), Color(0xFF22C55E),
                              Color(0xFF06B6D4), Color(0xFF6366F1), Color(0xFFD946EF), Color(0xFFEF4444),
                            ])
                          : null,
                      icon: key == 'system' ? Icons.wallpaper_rounded : null,
                      selected: selected == key,
                      label: _name(l10n, key),
                      onTap: () => onChanged(settings.copyWith(accentColor: key)),
                    ),
                ],
              ),
              if (selected == 'system') ...[
                const SizedBox(height: 8),
                Text(l10n.accentSystemHint, style: theme.textTheme.bodySmall),
              ],
              if (selected == 'custom') ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(l10n.accentHue, style: theme.textTheme.bodySmall),
                    Expanded(
                      child: Slider(
                        value: settings.accentHue.toDouble(),
                        max: 359,
                        divisions: 72,
                        activeColor: AccentPalette.fromHue(settings.accentHue, brightness),
                        label: '${settings.accentHue}°',
                        semanticFormatterCallback: (v) => '${l10n.accentHue} ${v.round()}°',
                        onChanged: (v) => onChanged(settings.copyWith(accentHue: v.round())),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: Text(title),
      subtitle: subtitle != null ? Text(subtitle!) : null,
      value: value,
      onChanged: (v) {
        Haptics.selection();
        onChanged(v);
      },
    );
  }
}

class _ChoiceRow<T extends Object> extends StatelessWidget {
  const _ChoiceRow({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint,
  });

  final String label;
  final String? hint;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyLarge),
          if (hint != null)
            Text(hint!, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          SegmentedButton<T>(
            showSelectedIcon: false,
            segments: [
              for (final e in options.entries)
                ButtonSegment(value: e.key, label: Text(e.value)),
            ],
            selected: {value},
            onSelectionChanged: (s) => onChanged(s.first),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.label,
    required this.onTap,
    this.gradient,
    this.icon,
  });

  final Color color;
  final bool selected;
  final String label;
  final VoidCallback onTap;
  final Gradient? gradient;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            Haptics.selection();
            onTap();
          },
          child: AnimatedContainer(
            duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 150),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: gradient == null ? color : null,
              gradient: gradient,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? context.colors.textPrimary : Colors.transparent,
                width: 2.5,
              ),
            ),
            child: selected
                ? const Icon(Icons.check, size: 18, color: Colors.white)
                : icon != null
                    ? Icon(icon, size: 16, color: Colors.white)
                    : null,
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
  });

  final int value;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: value - step >= min ? () => onChanged(value - step) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: context.scaled(36),
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: tabularStyle(
              const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: value + step <= max ? () => onChanged(value + step) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}

/// Text setting that saves when editing ends (enter or focus loss).
class _TextSetting extends StatefulWidget {
  const _TextSetting({
    super.key,
    required this.label,
    required this.value,
    required this.onSaved,
    this.autoValue,
    this.hint,
    this.icon,
  });

  final String label;
  final String value;
  final String? autoValue;
  final String? hint;
  final IconData? icon;
  final ValueChanged<String> onSaved;

  @override
  State<_TextSetting> createState() => _TextSettingState();
}

class _TextSettingState extends State<_TextSetting> {
  late final TextEditingController _text = TextEditingController(
    text: widget.value,
  );
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  void _commit() {
    final value = _text.text.trim();
    if (value != widget.value) widget.onSaved(value);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final auto = widget.autoValue;
    String? helper = widget.hint;
    if (auto != null) {
      helper = auto.trim().isNotEmpty
          ? l10n.settingsAutoDetected(auto)
          : l10n.settingsNotDetected;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: TextField(
        controller: _text,
        focusNode: _focus,
        onSubmitted: (_) => _commit(),
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: auto != null && auto.trim().isNotEmpty
              ? auto
              : (auto != null ? null : l10n.settingsOverrideHint),
          helperText: helper,
          helperMaxLines: 2,
          prefixIcon: widget.icon != null ? Icon(widget.icon) : null,
          isDense: true,
        ),
      ),
    );
  }
}

class _ProxyField extends StatelessWidget {
  const _ProxyField({required this.value, required this.onSaved});

  final String value;
  final ValueChanged<String> onSaved;

  @override
  Widget build(BuildContext context) {
    return _TextSetting(
      label: context.l10n.settingsProxy,
      value: value,
      hint: context.l10n.loginProxyHint,
      icon: Icons.shield_outlined,
      onSaved: onSaved,
    );
  }
}

/// "C:\Users\…\Schule" as it is; a folder picked through Android as
/// "Interner Speicher › Schule".
String _docsFolderLabel(String folder, AppLocalizations l10n) {
  if (!folder.startsWith('content://')) return folder;
  final uri = Uri.parse(folder);
  // ponytail: only the system's storage provider is readable; others (Drive)
  // get a general name.
  if (uri.host != 'com.android.externalstorage.documents' || uri.pathSegments.length < 2) return l10n.eduvidualDocsPicked;
  final id = uri.pathSegments[1]; // "primary:Schule/Mathe", decoded
  final colon = id.indexOf(':');
  final volume = colon < 0 ? '' : id.substring(0, colon);
  return [
    volume == 'primary' ? l10n.eduvidualDocsInternal : volume,
    ...id.substring(colon + 1).split('/').where((p) => p.isNotEmpty),
  ].where((p) => p.isNotEmpty).join(' › ');
}
