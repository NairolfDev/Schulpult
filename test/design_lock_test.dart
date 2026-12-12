import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/demo_untis_client.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/features/lock/app_lock.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

import 'support/harness.dart';

/// Demo client whose timetable request fails while [offline] is set.
class _FlakyDemoClient extends DemoUntisClient {
  _FlakyDemoClient({super.clock});

  bool offline = false;

  @override
  Future<List<UntisLesson>> getTimetable({
    required int elementId,
    required int elementType,
    required DateTime start,
    required DateTime end,
  }) {
    if (offline) throw const UntisNetworkException('no route to host');
    return super.getTimetable(elementId: elementId, elementType: elementType, start: start, end: end);
  }
}

Widget _lockApp({
  required bool enabled,
  required AppAuthenticator authenticate,
  Duration timeout = Duration.zero,
  DateTime Function()? clock,
}) {
  return MaterialApp(
    theme: AppTheme.build(Brightness.light),
    locale: const Locale('de'),
    localizationsDelegates: localizationDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => AppLockGate(
      enabled: enabled,
      timeout: timeout,
      authenticate: authenticate,
      clock: clock ?? DateTime.now,
      child: child!,
    ),
    home: const Scaffold(body: Center(child: Text('Geheimer Stundenplan'))),
  );
}

void main() {
  group('accent and theme', () {
    test('system accent falls back to blue without a platform color', () {
      expect(
        AccentPalette.resolve('system', Brightness.light),
        AccentPalette.of('blue', Brightness.light),
      );
    });

    test('system colors are brought into a readable lightness band', () {
      const pale = Color(0xFFE0F0FF);
      final light = HSLColor.fromColor(AccentPalette.resolve('system', Brightness.light, system: pale));
      final dark = HSLColor.fromColor(AccentPalette.resolve('system', Brightness.dark, system: pale));
      expect(light.lightness, closeTo(0.45, 0.01));
      expect(dark.lightness, closeTo(0.72, 0.01));
      // The hue of the wallpaper color is kept.
      expect(light.hue, closeTo(HSLColor.fromColor(pale).hue, 1));
    });

    test('no accent is purple; old indigo or custom settings fall back to blue', () {
      for (final brightness in Brightness.values) {
        for (final key in UserSettings.accentColors) {
          final hue = HSLColor.fromColor(AccentPalette.resolve(key, brightness)).hue;
          expect(hue < 250 || hue > 310, isTrue, reason: '$key $brightness hue $hue');
        }
        expect(AccentPalette.resolve('indigo', brightness), AccentPalette.of('blue', brightness));
      }
      expect(UserSettings.fromJson({'accentColor': 'indigo'}).accentColor, 'blue');
      expect(UserSettings.fromJson({'accentColor': 'custom'}).accentColor, 'blue');
      final hue = HSLColor.fromColor(BrandColors.blue).hue;
      expect(hue < 250, isTrue, reason: 'brand hue $hue');
    });

    test('AMOLED turns the dark canvas pure black, light mode is unaffected', () {
      final amoled = AppTheme.build(Brightness.dark, amoled: true).extension<AppColors>()!;
      final normal = AppTheme.build(Brightness.dark).extension<AppColors>()!;
      final light = AppTheme.build(Brightness.light, amoled: true).extension<AppColors>()!;
      expect(amoled.canvas, const Color(0xFF000000));
      expect(normal.canvas, isNot(const Color(0xFF000000)));
      expect(amoled.isDark, isTrue);
      expect(light.canvas, AppColors.light(Colors.indigo).canvas);
    });

    test('reduce motion makes page transitions instant', () {
      final theme = AppTheme.build(Brightness.light, reduceMotion: true);
      final builder = theme.pageTransitionsTheme.builders[TargetPlatform.android]!;
      expect(builder.transitionDuration, Duration.zero);
    });

    test('new settings survive a JSON round trip and are clamped', () {
      const settings = UserSettings(
        accentColor: 'teal',
        accentHue: 33,
        amoledDark: true,
        appLock: true,
        appLockMinutes: 5,
        reduceMotion: true,
        haptics: false,
      );
      final back = UserSettings.fromJson(settings.toJson());
      expect(back.accentColor, 'teal');
      expect(back.accentHue, 33);
      expect(back.amoledDark, isTrue);
      expect(back.appLock, isTrue);
      expect(back.appLockMinutes, 5);
      expect(back.reduceMotion, isTrue);
      expect(back.haptics, isFalse);

      final clamped = UserSettings.fromJson({'accentHue': 999, 'appLockMinutes': -3, 'accentColor': 'rainbow'});
      expect(clamped.accentHue, 359);
      expect(clamped.appLockMinutes, 0);
      expect(clamped.accentColor, 'blue');
      expect(const UserSettings().haptics, isTrue);
      expect(const UserSettings().appLock, isFalse);
    });
  });

  group('app lock', () {
    testWidgets('locks at start and opens after authentication', (tester) async {
      final completer = Completer<bool>();
      var calls = 0;
      await tester.pumpWidget(_lockApp(
        enabled: true,
        authenticate: (reason) {
          calls++;
          expect(reason, isNotEmpty);
          return completer.future;
        },
      ));
      await tester.pump();
      expect(find.text('Schulpult ist gesperrt'), findsOneWidget);
      expect(calls, 1, reason: 'the prompt opens by itself');
      // The content is hidden from screen readers while locked.
      expect(find.bySemanticsLabel('Geheimer Stundenplan'), findsNothing);

      completer.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('Schulpult ist gesperrt'), findsNothing);
      expect(find.text('Geheimer Stundenplan'), findsOneWidget);
    });

    testWidgets('a failed attempt keeps it locked and allows retrying', (tester) async {
      final results = [false, true];
      await tester.pumpWidget(_lockApp(enabled: true, authenticate: (_) async => results.removeAt(0)));
      await tester.pumpAndSettle();
      expect(find.text('Nicht entsperrt. Versuch es noch einmal.'), findsOneWidget);

      await tester.tap(find.text('Entsperren'));
      await tester.pumpAndSettle();
      expect(find.text('Schulpult ist gesperrt'), findsNothing);
    });

    testWidgets('locks again only after the timeout in the background', (tester) async {
      var now = DateTime(2026, 12, 7, 8);
      var calls = 0;
      await tester.pumpWidget(_lockApp(
        enabled: true,
        timeout: const Duration(minutes: 5),
        clock: () => now,
        authenticate: (_) async {
          calls++;
          return true;
        },
      ));
      await tester.pumpAndSettle();
      expect(calls, 1);

      // Two minutes away: still open.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(minutes: 2));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('Geheimer Stundenplan'), findsOneWidget);

      // Ten minutes away: locked, prompt shown again.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(minutes: 10));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(calls, 2);
    });

    testWidgets('disabled lock never asks', (tester) async {
      await tester.pumpWidget(_lockApp(enabled: false, authenticate: (_) async => fail('must not ask')));
      await tester.pumpAndSettle();
      expect(find.text('Geheimer Stundenplan'), findsOneWidget);
    });
  });

  testWidgets('offline chip shows the last sync and retries', (tester) async {
    setWindowSize(tester, const Size(400, 800));
    seedStorage();
    // A regular (non-demo) profile, served by the demo data.
    final client = _FlakyDemoClient(clock: () => mondayMorning);
    final controller = controllerWith(() => client, now: mondayMorning);
    await controller.initialize();
    expect(
      await controller.login(server: 'school.webuntis.com', school: 'demo', username: 'max', password: 'secret'),
      isTrue,
    );
    await controller.refreshAll();
    expect(controller.isOffline, isFalse);

    client.offline = true;
    await controller.refreshAll();
    expect(controller.isOffline, isTrue);

    final ticker = NowTicker(clock: () => mondayMorning);
    await tester.pumpWidget(routerApp(controller, appRouter(controller)..go('/timetable'), ticker: ticker));
    await tester.pumpAndSettle();
    expect(find.textContaining('Offline · Stand'), findsOneWidget);
    // The big error banner is not shown for a mere connection problem.
    expect(find.text('Keine Verbindung zu WebUntis. Es werden gespeicherte Daten angezeigt.'), findsNothing);

    client.offline = false;
    // The grade prompt sheet may open after the first sync; close it.
    if (find.byType(BottomSheet).evaluate().isNotEmpty) {
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.textContaining('Offline · Stand'));
    await tester.pumpAndSettle();
    expect(controller.isOffline, isFalse);
    expect(find.textContaining('Offline · Stand'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    ticker.dispose();
    controller.dispose();
  });

  testWidgets('after 24 h offline the chip warns and syncs from its dialog', (tester) async {
    setWindowSize(tester, const Size(400, 800));
    seedStorage();
    var clock = mondayMorning;
    final client = _FlakyDemoClient(clock: () => clock);
    final controller = AppController(cache: LocalCache(), clock: () => clock, clientFactory: () => client);
    await controller.initialize();
    expect(
      await controller.login(server: 'school.webuntis.com', school: 'demo', username: 'max', password: 'secret'),
      isTrue,
    );
    await controller.refreshAll();
    clock = mondayMorning.add(const Duration(days: 3));
    client.offline = true;
    await controller.refreshAll();
    expect(controller.isOffline, isTrue);

    final ticker = NowTicker(clock: () => clock);
    await tester.pumpWidget(routerApp(controller, appRouter(controller)..go('/timetable'), ticker: ticker));
    await tester.pumpAndSettle();
    expect(find.text('Offline · Stand vor 3 Tagen'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Daten könnten veraltet sein')), findsOneWidget);

    client.offline = false;
    // The grade prompt sheet may open after the first sync; close it.
    if (find.byType(BottomSheet).evaluate().isNotEmpty) {
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Offline · Stand vor 3 Tagen'));
    await tester.pumpAndSettle();
    expect(find.text('Du warst länger offline – Daten könnten veraltet sein.'), findsOneWidget);
    expect(controller.isOffline, isTrue, reason: 'the tap explains first');
    await tester.tap(find.text('Jetzt synchronisieren'));
    await tester.pumpAndSettle();
    expect(controller.isOffline, isFalse);
    expect(find.textContaining('Offline · Stand'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    ticker.dispose();
    controller.dispose();
  });

  testWidgets('the offline chip counts calendar days', (tester) async {
    setWindowSize(tester, const Size(400, 800));
    seedStorage();
    var clock = DateTime(2026, 11, 30, 22); // Monday evening
    final client = _FlakyDemoClient(clock: () => clock);
    final controller = AppController(cache: LocalCache(), clock: () => clock, clientFactory: () => client);
    await controller.initialize();
    expect(
      await controller.login(server: 'school.webuntis.com', school: 'demo', username: 'max', password: 'secret'),
      isTrue,
    );
    await controller.refreshAll();
    clock = DateTime(2026, 12, 2, 21); // Wednesday, 47 h later
    client.offline = true;
    await controller.refreshAll();

    final ticker = NowTicker(clock: () => clock);
    await tester.pumpWidget(routerApp(controller, appRouter(controller)..go('/timetable'), ticker: ticker));
    await tester.pumpAndSettle();
    expect(find.text('Offline · Stand vor 2 Tagen'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    ticker.dispose();
    controller.dispose();
  });

  testWidgets('main tabs fit at 200 % text size on a phone', (tester) async {
    setWindowSize(tester, const Size(360, 780));
    final controller = await demoController(mondayMorning);
    await controller.refreshAll();
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final ticker = NowTicker(clock: () => mondayMorning);
    for (final location in ['/tasks?tab=exams', '/tasks?tab=homework', '/home', '/grades', '/absences', '/messages', '/settings']) {
      await tester.pumpWidget(routerApp(controller, appRouter(controller)..go(location), ticker: ticker));
      await tester.pumpAndSettle();
      // Dismiss the demo's grade prompt if it shows up.
      if (find.byType(BottomSheet).evaluate().isNotEmpty) {
        await tester.tapAt(const Offset(180, 20));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull, reason: location);
      expect(MediaQuery.textScalerOf(tester.element(find.byType(Scaffold).first)).scale(10), 20);
    }
    await tester.pumpWidget(const SizedBox());
    ticker.dispose();
    controller.dispose();
  });
}
