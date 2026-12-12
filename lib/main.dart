import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/app_shortcuts.dart';
import 'package:units/core/services/background_sync.dart';
import 'package:units/core/services/desktop_window.dart';
import 'package:units/core/services/device_calendar.dart';
import 'package:units/core/services/files_bridge.dart';
import 'package:units/core/services/haptics.dart';
import 'package:units/core/services/notification_service.dart';
import 'package:units/core/services/system_accent.dart';
import 'package:units/core/services/tray.dart';
import 'package:units/core/services/watch_sync_service.dart';
import 'package:units/core/services/widget_sync_service.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/features/absences/absences_screen.dart';
import 'package:units/features/filter/filter_screen.dart';
import 'package:units/features/grades/grades_screen.dart';
import 'package:units/features/home/home_screen.dart';
import 'package:units/features/lock/app_lock.dart';
import 'package:units/features/messages/messages_screen.dart';
import 'package:units/features/settings/settings_screen.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/features/shell/desktop_menu.dart';
import 'package:units/features/tasks/tasks_screen.dart';
import 'package:units/features/timetable/timetable_screen.dart';
import 'package:units/features/update/update_prompt.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/reminder_coordinator.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Size and place the desktop window before the first frame; started by
  // Windows (autostart) it stays in the tray.
  await DesktopWindow.initialize(hidden: args.contains('--hidden'))
      .timeout(const Duration(seconds: 2), onTimeout: () {});
  runApp(const UnitsApp());
}

/// Root widget bootstrapping [AppController], theming, l10n and routing.
class UnitsApp extends StatefulWidget {
  const UnitsApp({
    super.key,
    this.controller,
    this.autoInitialize = true,
    this.ticker,
    this.authenticate,
  });

  final AppController? controller;
  final bool autoInitialize;

  /// App lock prompt (tests inject a fake).
  final AppAuthenticator? authenticate;

  /// Injected clock ticker (tests).
  final NowTicker? ticker;

  @override
  State<UnitsApp> createState() => _UnitsAppState();
}

class _UnitsAppState extends State<UnitsApp> with WidgetsBindingObserver {
  late final AppController _controller;
  late final bool _ownsController;
  late final NowTicker _ticker;
  late final GoRouter _router;
  StreamSubscription<Uri?>? _widgetClickSub;
  StreamSubscription<Uri>? _notificationTapSub;
  late final ReminderCoordinator _reminders;

  /// Desktop apps stay open (or sit in the tray) for hours: sync now and then.
  Timer? _periodicSync;

  /// One for the app's lifetime, so checks never overlap.
  late final _updates = UpdatePrompter(busy: () => _controller.isSyncing || _controller.eduvidual.docsSyncing);

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? AppController();
    _ticker = widget.ticker ?? NowTicker(clock: () => _controller.now);
    if (widget.ticker == null) _ticker.start();
    _controller.onDataSynced = _onDataSynced;
    _controller.onSettingsChanged = _onSettingsChanged;
    _reminders = ReminderCoordinator(_controller);
    _controller.planner.addListener(_reminders.scheduleSoon);
    _controller.eduvidual.addListener(_reminders.scheduleSoon);
    _router = createAppRouter(
      _controller,
      homeBuilder: (_) => const HomeScreen(),
      timetableBuilder: (_) => const TimetableScreen(),
      gradesBuilder: (_) => const GradesScreen(),
      absencesBuilder: (_) => const AbsencesScreen(),
      filterBuilder: (_, UntisEntity? initial) => FilterScreen(initialEntity: initial),
      tasksBuilder: (_) => const TasksScreen(),
      messagesBuilder: (_) => const MessagesScreen(),
      settingsBuilder: (_) => const SettingsScreen(),
    );

    _widgetClickSub = WidgetSyncService.widgetClickStream.listen(_handleWidgetUri);
    _notificationTapSub = NotificationService.taps.listen((uri) {
      unawaited(DesktopWindow.show()); // also out of the tray
      _handleWidgetUri(uri);
    });
    AppShortcuts.initialize(_handleWidgetUri);
    WidgetsBinding.instance.addObserver(this);

    if (widget.autoInitialize) {
      unawaited(_bootstrap());
      Tray.start(_controller, onSync: () => _handleWidgetUri(Uri.parse('units://refresh')));
      DesktopWindow.visible.addListener(_onWindowVisible);
    }
    if (widget.autoInitialize && (DesktopWindow.isSupported || FilesBridge.isAndroid)) {
      _periodicSync = Timer.periodic(const Duration(minutes: 30), (_) {
        // Weeks in the tray: updates are found too (12 h apart at most).
        if (DesktopWindow.isSupported) _checkForUpdates();
        // Phones only on a desktop (Googlebook, monitor): they stay open.
        if (!DesktopWindow.isSupported && !FilesBridge.desktop.value) return;
        // 25 < 30: the last sync ended a bit after the previous tick.
        unawaited(_controller.refreshIfOlderThan(const Duration(minutes: 25)));
      });
    }
  }

  DateTime? _pausedAt;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Desktop windows only ever get `hidden` (minimized, tray), never `paused`.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) _pausedAt ??= DateTime.now();
    if (state != AppLifecycleState.resumed) return;
    final away = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
    _pausedAt = null;
    unawaited(SystemAccent.refresh());
    unawaited(FilesBridge.refresh());
    unawaited(_controller.sync.syncNow());
    // Back from the background: catch up when offline or after a while away.
    if (_controller.phase == AppPhase.ready &&
        !_controller.isDemo &&
        (_controller.isOffline || away >= const Duration(minutes: 10))) {
      unawaited(_controller.refreshAll());
    }
  }

  Future<void> _onDataSynced() async {
    _ticker.tick();
    unawaited(Tray.update());
    await WidgetSyncService.syncFromController(_controller);
    await WatchSyncService.syncFromController(_controller);
    unawaited(DeviceCalendar.syncFromController(_controller));
    _reminders.scheduleSoon();
  }

  static bool _remindersDiffer(UserSettings a, UserSettings b) =>
      a.remindBriefing != b.remindBriefing ||
      a.remindBriefingMinutes != b.remindBriefingMinutes ||
      a.remindNextLesson != b.remindNextLesson ||
      a.remindNextLessonLead != b.remindNextLessonLead ||
      a.remindExams != b.remindExams ||
      a.remindExamDays != b.remindExamDays ||
      a.remindHomework != b.remindHomework ||
      a.remindTodos != b.remindTodos ||
      a.remindExcuse != b.remindExcuse ||
      a.remindEveningMinutes != b.remindEveningMinutes ||
      a.liveLesson != b.liveLesson ||
      a.excuseDeadlineDays != b.excuseDeadlineDays ||
      a.mergeDoubleLessons != b.mergeDoubleLessons ||
      a.languageCode != b.languageCode;

  Future<void> _onSettingsChanged(UserSettings previous, UserSettings next) async {
    if (_remindersDiffer(previous, next)) {
      _reminders.scheduleSoon();
      if (next.anyReminder && !previous.anyReminder) {
        unawaited(NotificationService.requestPermission());
      }
    }
    if (previous.backgroundSyncEnabled != next.backgroundSyncEnabled ||
        previous.syncIntervalMinutes != next.syncIntervalMinutes ||
        previous.anyChangeNotification != next.anyChangeNotification) {
      await BackgroundSync.configure(
        enabled: next.backgroundSyncEnabled,
        intervalMinutes: next.syncIntervalMinutes,
      );
      if (next.anyChangeNotification && !previous.anyChangeNotification) {
        await BackgroundSync.requestNotificationPermission();
      }
    }
    if (previous.mergeDoubleLessons != next.mergeDoubleLessons ||
        previous.dimPastLessons != next.dimPastLessons ||
        previous.languageCode != next.languageCode) {
      await WidgetSyncService.syncFromController(_controller);
    }
    if (previous.languageCode != next.languageCode) {
      unawaited(AppShortcuts.update(WidgetSyncService.localizationsFor(next)));
      unawaited(Tray.update());
    }
    if (previous.mergeDoubleLessons != next.mergeDoubleLessons ||
        previous.languageCode != next.languageCode ||
        (next.syncToWatch && !previous.syncToWatch)) {
      await WatchSyncService.syncFromController(_controller);
    }
    if (next.calendarSync && !previous.calendarSync) {
      unawaited(DeviceCalendar.syncFromController(_controller));
    } else if (!next.calendarSync && previous.calendarSync) {
      unawaited(DeviceCalendar.remove());
    }
  }

  Timer? _metricsDebounce;

  @override
  void didChangeMetrics() {
    // A monitor plugged in or out: is this a desktop now?
    if (!FilesBridge.isAndroid) return;
    _metricsDebounce?.cancel();
    _metricsDebounce = Timer(const Duration(milliseconds: 500), () => unawaited(FilesBridge.refresh()));
  }

  Future<void> _bootstrap() async {
    unawaited(SystemAccent.refresh());
    unawaited(FilesBridge.refresh());
    await _controller.initialize();
    if (!mounted) return;
    unawaited(_controller.startDeviceSync());

    final initialUri = await WidgetSyncService.initiallyLaunchedFromHomeWidget();
    if (mounted && initialUri != null) _handleWidgetUri(initialUri);
    final notificationUri = await NotificationService.launchLink();
    if (mounted && notificationUri != null) _handleWidgetUri(notificationUri);
    _reminders.scheduleSoon();
    unawaited(AppShortcuts.update(WidgetSyncService.localizationsFor(_controller.settings)));

    // A moment after start, so the first frame and sync come first.
    unawaited(Future<void>.delayed(const Duration(seconds: 4), _checkForUpdates));

    try {
      await BackgroundSync.initialize(
        enabled: _controller.settings.backgroundSyncEnabled,
        intervalMinutes: _controller.settings.syncIntervalMinutes,
      );
    } catch (_) {
      // Unsupported platform or tests.
    }
  }

  /// Quiet unless there is an update; [UpdatePrompter.checkOnStart] skips
  /// a window in the tray and checks at most every 12 hours.
  void _checkForUpdates() {
    if (kIsWeb || !mounted || !_controller.settings.checkForUpdates) return;
    unawaited(_updates.checkOnStart(() => _router.routerDelegate.navigatorKey.currentContext ?? context));
  }

  /// Out of the tray (or the hidden autostart): the check that waited.
  void _onWindowVisible() {
    if (DesktopWindow.visible.value) _checkForUpdates();
  }

  int _linkCount = 0;

  void _handleWidgetUri(Uri? uri) {
    if (uri == null || uri.scheme != 'units') return;
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    switch (host) {
      case 'timetable':
        final date = int.tryParse(uri.queryParameters['date'] ?? '');
        // The counter lets the same day be opened again after scrolling away.
        _router.go(date == null ? '/timetable' : '/timetable?date=$date&n=${_linkCount++}');
      case 'settings':
        _router.go('/settings');
      case 'refresh':
        if (_controller.phase == AppPhase.ready) unawaited(_controller.refreshAll());
      case 'home':
        _router.go('/home');
      case 'grades':
        _router.go('/grades');
      case 'absences':
        if (path == '/quickprint') {
          _router.go('/absences?action=quickprint');
        } else if (path == '/report') {
          _router.go('/absences?action=report');
        } else {
          _router.go('/absences');
        }
      case 'tasks' || 'planner':
        final tab = path.replaceFirst('/', '');
        if (tab == 'new') {
          _router.go('/tasks?tab=mine&action=new');
        } else {
          _router.go(tab.isEmpty ? '/tasks' : '/tasks?tab=$tab');
        }
      case 'messages':
        _router.go('/messages');
      case 'filter':
        _router.go('/filter');
      case 'search':
        _router.go('/home?action=search');
    }
  }

  @override
  void dispose() {
    _periodicSync?.cancel();
    _metricsDebounce?.cancel();
    if (widget.autoInitialize) {
      Tray.stop();
      DesktopWindow.visible.removeListener(_onWindowVisible);
    }
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_widgetClickSub?.cancel());
    unawaited(_notificationTapSub?.cancel());
    _controller.planner.removeListener(_reminders.scheduleSoon);
    _controller.eduvidual.removeListener(_reminders.scheduleSoon);
    _reminders.dispose();
    _router.dispose();
    if (widget.ticker == null) _ticker.dispose();
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: _controller,
      child: NowScope(
        ticker: _ticker,
        child: ListenableBuilder(
          listenable: Listenable.merge([_controller, SystemAccent.color]),
          builder: (context, _) {
            final settings = _controller.settings;
            Haptics.enabled = settings.haptics;
            ThemeData theme(Brightness brightness) => AppTheme.build(
                  brightness,
                  accent: settings.accentColor,
                  compact: settings.compactDensity,
                  systemAccent: SystemAccent.color.value,
                  hue: settings.accentHue,
                  amoled: settings.amoledDark,
                  reduceMotion: settings.reduceMotion,
                );
            return MaterialApp.router(
              title: 'Schulpult',
              onGenerateTitle: (context) => context.l10n.appName,
              debugShowCheckedModeBanner: false,
              theme: theme(Brightness.light),
              darkTheme: theme(Brightness.dark),
              themeMode: _controller.themeMode,
              locale: _controller.locale,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              localeResolutionCallback: (locale, supported) {
                if (locale != null && locale.languageCode == 'de') {
                  return const Locale('de');
                }
                return const Locale('en');
              },
              routerConfig: _router,
              builder: (context, child) {
                final media = MediaQuery.of(context);
                return MediaQuery(
                  // The in-app "reduce motion" switch joins the system one.
                  data: media.copyWith(
                    disableAnimations: media.disableAnimations || settings.reduceMotion,
                  ),
                  child: DesktopMenuBar(
                    controller: _controller,
                    onLink: _handleWidgetUri,
                    child: AppLockGate(
                      enabled: settings.appLock && AppLockService.isSupported,
                      timeout: Duration(minutes: settings.appLockMinutes),
                      authenticate: widget.authenticate ?? AppLockService.authenticate,
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
