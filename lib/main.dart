import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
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

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? AppController();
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
    if (widget.autoInitialize) {
      unawaited(_controller.initialize());
    }
  }

  @override
  void dispose() {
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
