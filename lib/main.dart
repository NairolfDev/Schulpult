import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/services/background_sync.dart';
import 'package:units/core/services/widget_sync_service.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/absences/absences_screen.dart';
import 'package:units/features/filter/filter_screen.dart';
import 'package:units/features/home/bento_home_screen.dart';
import 'package:units/features/messages/messages_screen.dart';
import 'package:units/features/settings/settings_screen.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/features/tasks/tasks_screen.dart';
import 'package:units/features/timetable/timetable_screen.dart';
import 'package:units/state/app_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const UnitsApp());
}

/// Root widget bootstrapping [AppController], theming, and [GoRouter].
class UnitsApp extends StatefulWidget {
  const UnitsApp({
    super.key,
    this.controller,
    this.autoInitialize = true,
  });

  final AppController? controller;
  final bool autoInitialize;

  @override
  State<UnitsApp> createState() => _UnitsAppState();
}

class _UnitsAppState extends State<UnitsApp> {
  late final AppController _controller;
  late final bool _ownsController;
  late final GoRouter _router;
  StreamSubscription<Uri?>? _widgetClickSub;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? AppController();
    _controller.onDataSynced = () => WidgetSyncService.syncFromController(_controller);
    _router = createAppRouter(
      _controller,
      homeBuilder: (_) => const BentoHomeScreen(),
      timetableBuilder: (_) => const TimetableScreen(),
      filterBuilder: (_) => const FilterScreen(),
      absencesBuilder: (_) => const AbsencesScreen(),
      tasksBuilder: (_) => const TasksScreen(),
      messagesBuilder: (_) => const MessagesScreen(),
      settingsBuilder: (_) => const SettingsScreen(),
    );

    _widgetClickSub = WidgetSyncService.widgetClickStream.listen(_handleWidgetUri);

    if (widget.autoInitialize) {
      unawaited(_bootstrap());
    }
  }

  Future<void> _bootstrap() async {
    await _controller.initialize();
    if (!mounted) return;

    final initialUri = await WidgetSyncService.initiallyLaunchedFromHomeWidget();
    if (mounted && initialUri != null) {
      _handleWidgetUri(initialUri);
    }

    try {
      await BackgroundSync.initialize(
        enabled: _controller.settings.backgroundSyncEnabled,
        intervalMinutes: _controller.settings.syncIntervalMinutes,
      );
    } catch (_) {
      // Ignore background sync initialization errors on unsupported platforms or tests.
    }
  }

  void _handleWidgetUri(Uri? uri) {
    if (uri == null || uri.scheme != 'units') return;
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();

    if (host == 'timetable') {
      _router.go('/timetable');
      return;
    }

    if (host == 'absences') {
      if (path == '/quickprint') {
        _router.go('/absences?action=quickprint');
      } else if (path == '/report') {
        _router.go('/absences?action=report');
      } else {
        _router.go('/absences');
      }
    }
  }

  @override
  void dispose() {
    unawaited(_widgetClickSub?.cancel());
    _router.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: _controller,
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          return MaterialApp.router(
            title: 'Units',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: _controller.themeMode,
            routerConfig: _router,
            builder: (context, child) {
              if (_controller.isInitializing && !_controller.isAuthenticated) {
                return const Scaffold(
                  body: Center(
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              return child ?? const SizedBox.shrink();
            },
          );
        },
      ),
    );
  }
}
