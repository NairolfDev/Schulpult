import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/demo_untis_client.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/features/absences/absences_screen.dart';
import 'package:units/features/filter/filter_screen.dart';
import 'package:units/features/grades/grades_screen.dart';
import 'package:units/features/home/home_screen.dart';
import 'package:units/features/messages/messages_screen.dart';
import 'package:units/features/settings/settings_screen.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/features/tasks/tasks_screen.dart';
import 'package:units/features/timetable/timetable_screen.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

/// Monday 30 Nov 2026, 08:20 – during the demo's double AM lesson (08:00–09:40).
final mondayMorning = DateTime(2026, 11, 30, 8, 20);

/// Resets SharedPreferences / secure storage with optional settings and profiles.
void seedStorage({
  UserSettings? settings,
  List<SchoolProfile> profiles = const [],
  Map<String, String> credentials = const {},
}) {
  SharedPreferences.setMockInitialValues({
    if (settings != null) LocalCache.settingsKey: jsonEncode(settings.toJson()),
    if (profiles.isNotEmpty)
      LocalCache.profilesKey: jsonEncode(
        profiles.map((p) => p.toJson()).toList(),
      ),
  });
  FlutterSecureStorage.setMockInitialValues({...credentials});
}

/// Controller running the offline demo profile at a fixed time.
Future<AppController> demoController(
  DateTime now, {
  UserSettings? settings,
}) async {
  seedStorage(settings: settings);
  final controller = AppController(
    cache: LocalCache(),
    clock: () => now,
    client: DemoUntisClient(clock: () => now),
  );
  await controller.initialize();
  await controller.startDemo();
  return controller;
}

/// Controller with a real (mocked-HTTP) client and an empty store.
AppController controllerWith(
  WebUntisClient Function() clientFactory, {
  DateTime? now,
}) {
  final clock = now == null ? DateTime.now : () => now;
  return AppController(
    cache: LocalCache(),
    clock: clock,
    clientFactory: clientFactory,
  );
}

const localizationDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];

/// A single screen inside the app's scopes, theme and localizations.
Widget screenApp(
  AppController controller,
  Widget child, {
  required NowTicker ticker,
  Locale locale = const Locale('de'),
  Brightness brightness = Brightness.light,
}) {
  return AppScope(
    controller: controller,
    child: NowScope(
      ticker: ticker,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(brightness),
        locale: locale,
        localizationsDelegates: localizationDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
}

/// The full router (same builders as `main.dart`).
GoRouter appRouter(AppController controller) => createAppRouter(
  controller,
  homeBuilder: (_) => const HomeScreen(),
  timetableBuilder: (_) => const TimetableScreen(),
  gradesBuilder: (_) => const GradesScreen(),
  absencesBuilder: (_) => const AbsencesScreen(),
  filterBuilder: (_, UntisEntity? initial) =>
      FilterScreen(initialEntity: initial),
  tasksBuilder: (_) => const TasksScreen(),
  messagesBuilder: (_) => const MessagesScreen(),
  settingsBuilder: (_) => const SettingsScreen(),
);

Widget routerApp(
  AppController controller,
  GoRouter router, {
  required NowTicker ticker,
  Locale? locale,
}) {
  return AppScope(
    controller: controller,
    child: NowScope(
      ticker: ticker,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.build(Brightness.light),
          locale: locale ?? controller.locale ?? const Locale('de'),
          localizationsDelegates: localizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    ),
  );
}

/// Sets the logical window size for the current test.
void setWindowSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
