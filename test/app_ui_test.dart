import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/demo_untis_client.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/absences/absences_screen.dart';
import 'package:units/features/timetable/week_grid.dart';
import 'package:units/features/filter/filter_screen.dart';
import 'package:units/features/grades/grades_screen.dart';
import 'package:units/features/home/home_screen.dart';
import 'package:units/features/home/watch_install_card.dart';
import 'package:units/features/messages/messages_screen.dart';
import 'package:units/features/onboarding/school_search_screen.dart';
import 'package:units/features/settings/settings_screen.dart';
import 'package:units/features/tasks/tasks_screen.dart';
import 'package:units/features/timetable/timetable_screen.dart';
import 'package:units/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

/// Keys of demo lesson blocks: `<id>-<date>-<start>`, id = date * 100 + slot.
const _mondayAm = ValueKey('2026113000-20261130-800');
const _mondayAmSecondPeriod = ValueKey('2026113001-20261130-850');
const _mondayPos = ValueKey('2026113004-20261130-1145');
const _fridaySyp = ValueKey('2026120400-20261204-800');

/// A school whose students get no messages (WebUntis: no right).
class _NoMessagesUntis extends DemoUntisClient {
  _NoMessagesUntis({super.clock});

  @override
  Future<List<UntisMessage>> getMessages() async => throw const UntisPermissionException('no right for messages');
}

void main() {
  group('Home', () {
    testWidgets('the "now" progress bar follows the clock', (tester) async {
      setWindowSize(tester, const Size(400, 860));
      final controller = await demoController(mondayMorning);
      addTearDown(controller.dispose);
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);

      await tester.pumpWidget(
        screenApp(controller, const HomeScreen(), ticker: ticker),
      );
      await tester.pumpAndSettle();

      expect(find.text('JETZT'), findsOneWidget);
      expect(find.text('Angewandte Mathematik'), findsWidgets);
      // Double lesson 08:00–09:40 is one block: 20 of 100 minutes done.
      expect(find.text('08:00–09:40'), findsWidgets);
      double progress() => tester
          .widget<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator).first,
          )
          .value!;
      expect(progress(), closeTo(0.2, 0.01));
      expect(find.text('noch 80 min'), findsOneWidget);

      ticker.value = DateTime(2026, 11, 30, 9, 0);
      await tester.pumpAndSettle();
      expect(progress(), closeTo(0.6, 0.01));
      expect(find.text('noch 40 min'), findsOneWidget);
    });

    testWidgets('no Messages tab when the school has no messages', (tester) async {
      setWindowSize(tester, const Size(1300, 900));
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      for (final (client, shown) in [
        (() => DemoUntisClient(clock: () => mondayMorning), true),
        (() => _NoMessagesUntis(clock: () => mondayMorning), false),
      ]) {
        seedStorage();
        final controller = controllerWith(client, now: mondayMorning);
        addTearDown(controller.dispose);
        await controller.initialize();
        expect(
          await controller.login(server: 'school.webuntis.com', school: 'demo', username: 'max', password: 'secret'),
          isTrue,
        );
        await controller.refreshAll();
        final router = appRouter(controller);
        addTearDown(router.dispose);
        await tester.pumpWidget(routerApp(controller, router, ticker: ticker));
        await tester.pumpAndSettle();
        expect(controller.hasMessages, shown);
        expect(find.text('Nachrichten'), shown ? findsWidgets : findsNothing);
        expect(find.text('Hausaufgaben'), findsWidgets, reason: 'the other tabs stay');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('offers the watch app while a watch lacks it; closing hides it for good', (tester) async {
      setWindowSize(tester, const Size(400, 2400));
      const channel = MethodChannel('schulpult/watch');
      final calls = <String>[];
      var missing = 1;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return missing;
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      final controller = await demoController(mondayMorning);
      addTearDown(controller.dispose);

      await tester.pumpWidget(screenApp(controller, const HomeScreen(), ticker: ticker));
      await tester.pumpAndSettle();
      expect(find.text('Schulpult gibt es auch für deine Uhr'), findsOneWidget);

      await tester.tap(find.text('Auf der Uhr installieren'));
      await tester.pumpAndSettle();
      expect(calls, ['missing', 'install']);
      expect(find.text('Schau auf deine Uhr: dort ist der Play Store offen.'), findsOneWidget);

      await tester.tap(find.byTooltip('Schließen'));
      await tester.pumpAndSettle();
      expect(find.text('Schulpult gibt es auch für deine Uhr'), findsNothing);
      expect((await SharedPreferences.getInstance()).getBool(WatchInstallCard.dismissedKey), isTrue);

      // Watch app installed (or nothing paired): no card at all.
      (await SharedPreferences.getInstance()).remove(WatchInstallCard.dismissedKey);
      missing = 0;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(screenApp(controller, const HomeScreen(), ticker: ticker));
      await tester.pumpAndSettle();
      expect(find.text('Schulpult gibt es auch für deine Uhr'), findsNothing);
    });

    testWidgets('offers to connect Eduvidual, but not in the demo', (tester) async {
      setWindowSize(tester, const Size(400, 2400));
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      final demo = await demoController(mondayMorning);
      addTearDown(demo.dispose);
      await tester.pumpWidget(screenApp(demo, const HomeScreen(), ticker: ticker));
      await tester.pumpAndSettle();
      expect(find.text('Mit Eduvidual verbinden'), findsNothing);

      seedStorage(profiles: const [
        SchoolProfile(
          id: 'a',
          server: 'htbla-grieskirchen.webuntis.com',
          schoolLoginName: 'htbla-grieskirchen',
          username: 'max',
          schoolDisplayName: 'HTBLA Grieskirchen',
        ),
      ]);
      final real = controllerWith(() => DemoUntisClient(clock: () => mondayMorning), now: mondayMorning);
      addTearDown(real.dispose);
      await real.initialize();
      expect(real.activeProfile, isNotNull);
      expect(real.isDemo, isFalse);
      await tester.pumpWidget(screenApp(real, const HomeScreen(), ticker: ticker));
      await tester.pumpAndSettle();
      expect(find.text('Mit Eduvidual verbinden'), findsOneWidget);
    });

    testWidgets(
      'shows the strong warning once the limit of unexcused hours is reached',
      (tester) async {
        setWindowSize(tester, const Size(400, 860));
        final controller = await demoController(
          mondayMorning,
          // The demo student has 21 unexcused hours.
          settings: const UserSettings(absenceThresholdHours: 21),
        );
        addTearDown(controller.dispose);
        expect(controller.absenceSummary.severity.isCritical, isTrue);
        final ticker = NowTicker(clock: () => mondayMorning);
        addTearDown(ticker.dispose);

        await tester.pumpWidget(
          screenApp(controller, const HomeScreen(), ticker: ticker),
        );
        await tester.pump(const Duration(seconds: 1));

        expect(
          find.textContaining('21 unentschuldigte Stunden erreicht'),
          findsWidgets,
        );
        expect(find.textContaining('Abmeldung vom Schulbesuch'), findsWidgets);
      },
    );
  });

  group('Timetable', () {
    Future<(AppController, NowTicker)> pumpTimetable(
      WidgetTester tester,
      DateTime now, {
      Size size = const Size(1440, 900),
      UserSettings? settings,
    }) async {
      setWindowSize(tester, size);
      final controller = await demoController(now, settings: settings);
      addTearDown(controller.dispose);
      final ticker = NowTicker(clock: () => now);
      addTearDown(ticker.dispose);
      await tester.pumpWidget(
        screenApp(controller, const TimetableScreen(), ticker: ticker),
      );
      await tester.pumpAndSettle();
      return (controller, ticker);
    }

    testWidgets(
      'opens the current week in week view; on weekends the next week',
      (tester) async {
        final (controller, _) = await pumpTimetable(
          tester,
          DateTime(2026, 12, 5, 10),
        );
        expect(controller.selectedWeekStart, DateTime(2026, 12, 7));
        expect(find.textContaining('KW 50'), findsWidgets);
        // Segment value `false` = week view, `true` = day view.
        final toggle = tester.widget<SegmentedButton<bool>>(
          find.byType(SegmentedButton<bool>),
        );
        expect(toggle.selected, {false});
      },
    );

    testWidgets('joins double lessons into one block', (tester) async {
      await pumpTimetable(tester, mondayMorning);
      expect(find.byKey(_mondayAm), findsOneWidget);
      expect(find.byKey(_mondayAmSecondPeriod), findsNothing);
    });

    testWidgets('keeps periods separate when merging is switched off', (
      tester,
    ) async {
      await pumpTimetable(
        tester,
        mondayMorning,
        settings: const UserSettings(mergeDoubleLessons: false),
      );
      expect(find.byKey(_mondayAm), findsOneWidget);
      expect(find.byKey(_mondayAmSecondPeriod), findsOneWidget);
    });

    testWidgets('dims lessons that are already over', (tester) async {
      await pumpTimetable(tester, DateTime(2026, 12, 2, 12));
      Iterable<double> opacities(Key key) => tester
          .widgetList<Opacity>(
            find.descendant(
              of: find.byKey(key),
              matching: find.byType(Opacity),
            ),
          )
          .map((o) => o.opacity);
      expect(opacities(_mondayAm), contains(lessThan(0.6)));
      expect(opacities(_fridaySyp).where((o) => o < 0.6), isEmpty);
    });

    testWidgets('explains the colors in a legend', (tester) async {
      await pumpTimetable(tester, mondayMorning);
      expect(find.text('Legende'), findsWidgets);
      expect(find.text('Entfall'), findsWidgets);
      expect(find.text('Vertretung'), findsWidgets);
      expect(find.text('Prüfung'), findsWidgets);
    });

    for (final size in const [Size(400, 860), Size(1440, 900)]) {
      testWidgets(
        'lesson details open on tap and close on outside tap (${size.width.toInt()} px)',
        (tester) async {
          await pumpTimetable(tester, mondayMorning, size: size);
          await tester.ensureVisible(find.byKey(_mondayPos));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(_mondayPos));
          await tester.pumpAndSettle();

          expect(
            find.text('Programmieren & Software Engineering'),
            findsWidgets,
          );
          final teacher = find.textContaining(
            'Prof. DI Gruber',
            findRichText: true,
          );
          expect(teacher, findsWidgets);

          await tester.tapAt(const Offset(4, 4));
          await tester.pumpAndSettle();
          expect(teacher, findsNothing);
        },
      );
    }
  });

  group('Start flow', () {
    testWidgets('first start shows onboarding without a demo; sign-in paths lead on', (
      tester,
    ) async {
      setWindowSize(tester, const Size(400, 860));
      seedStorage();
      final controller = controllerWith(
        () => DemoUntisClient(clock: () => mondayMorning),
        now: mondayMorning,
      );
      addTearDown(controller.dispose);
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      final router = appRouter(controller);
      addTearDown(router.dispose);

      await tester.pumpWidget(routerApp(controller, router, ticker: ticker));
      await controller.initialize();
      await tester.pumpAndSettle();
      expect(controller.phase, AppPhase.onboarding);
      expect(find.text('Willkommen bei Schulpult'), findsOneWidget);

      // No demo mode: only real sign-in paths.
      expect(find.text('Demo ansehen'), findsNothing);
      expect(find.text('Mit QR-Code anmelden'), findsOneWidget);

      await tester.tap(find.text('Schule auswählen'));
      await tester.pumpAndSettle();
      expect(find.byType(SchoolSearchScreen), findsOneWidget);
    });

    testWidgets(
      'asks which school to use when there is more than one profile',
      (tester) async {
        setWindowSize(tester, const Size(400, 860));
        seedStorage(
          profiles: const [
            SchoolProfile(
              id: 'a',
              server: 'htbla-grieskirchen.webuntis.com',
              schoolLoginName: 'htbla-grieskirchen',
              username: 'max',
              schoolDisplayName: 'HTBLA Grieskirchen',
            ),
            SchoolProfile(
              id: 'b',
              server: 'borg-ried.webuntis.com',
              schoolLoginName: 'borg-ried',
              username: 'max',
              schoolDisplayName: 'BORG Ried',
              colorIndex: 2,
            ),
          ],
        );
        final controller = controllerWith(
          () => DemoUntisClient(clock: () => mondayMorning),
          now: mondayMorning,
        );
        addTearDown(controller.dispose);
        final ticker = NowTicker(clock: () => mondayMorning);
        addTearDown(ticker.dispose);
        final router = appRouter(controller);
        addTearDown(router.dispose);

        await tester.pumpWidget(routerApp(controller, router, ticker: ticker));
        await controller.initialize();
        await tester.pumpAndSettle();

        expect(controller.phase, AppPhase.choosingProfile);
        expect(find.text('Welche Schule?'), findsOneWidget);
        expect(find.text('HTBLA Grieskirchen'), findsOneWidget);
        expect(find.text('BORG Ried'), findsOneWidget);
      },
    );
  });

  group('Settings', () {
    testWidgets('settings show the basics; the rest only under advanced settings', (tester) async {
      setWindowSize(tester, const Size(420, 900));
      final controller = await demoController(mondayMorning);
      addTearDown(controller.dispose);
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      await tester.pumpWidget(screenApp(controller, const SettingsScreen(), ticker: ticker));
      await tester.pumpAndSettle();

      for (final basic in ['Darstellung', 'Design', 'Akzentfarbe']) {
        expect(find.text(basic), findsOneWidget, reason: basic);
      }
      expect(find.text('Lila'), findsNothing);
      expect(find.text('Indigo'), findsNothing);
      for (final advanced in ['Anzeige und Bedienung', 'Notenschlüssel', 'Reines Schwarz']) {
        expect(find.text(advanced, skipOffstage: false), findsNothing, reason: advanced);
      }

      final open = find.text('Erweiterte Einstellungen');
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.text('Erweiterte Einstellungen ausblenden'), findsOneWidget);
      for (final advanced in ['Anzeige und Bedienung', 'Notenschlüssel']) {
        expect(find.text(advanced, skipOffstage: false), findsOneWidget, reason: advanced);
      }
      await tester.ensureVisible(find.text('Erweiterte Einstellungen ausblenden'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Erweiterte Einstellungen ausblenden'));
      await tester.pumpAndSettle();
      expect(find.text('Notenschlüssel', skipOffstage: false), findsNothing);
    });

    testWidgets('switch the app language', (tester) async {
      setWindowSize(tester, const Size(1440, 900));
      final controller = await demoController(mondayMorning);
      addTearDown(controller.dispose);
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);

      await tester.pumpWidget(
        screenApp(controller, const SettingsScreen(), ticker: ticker),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('English'));
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(controller.settings.languageCode, 'en');
      expect(controller.locale, const Locale('en'));
    });
  });

  group('Desktop', () {
    testWidgets('absences become a table on big windows', (tester) async {
      setWindowSize(tester, const Size(1920, 1080));
      final controller = await demoController(mondayMorning);
      addTearDown(controller.dispose);
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      await tester.pumpWidget(screenApp(controller, const AbsencesScreen(), ticker: ticker));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alle'));
      await tester.pumpAndSettle();
      expect(find.text('Grund'), findsOneWidget);
      expect(find.byType(DateBadge), findsNothing, reason: 'rows, not cards');
    });

    testWidgets('absences stay cards on a laptop', (tester) async {
      setWindowSize(tester, const Size(1440, 900));
      final controller = await demoController(mondayMorning);
      addTearDown(controller.dispose);
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      await tester.pumpWidget(screenApp(controller, const AbsencesScreen(), ticker: ticker));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alle'));
      await tester.pumpAndSettle();
      expect(find.text('Grund'), findsNothing);
      expect(find.byType(DateBadge), findsWidgets);
    });
  });

  group('Desktop home', () {
    Future<(double, double)> columnsOf(WidgetTester tester, Size size) async {
      setWindowSize(tester, size);
      final controller = await demoController(mondayMorning);
      addTearDown(controller.dispose);
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      await tester.pumpWidget(screenApp(controller, const HomeScreen(), ticker: ticker));
      await tester.pumpAndSettle();
      return (
        tester.getTopLeft(find.text('Nächste Prüfung')).dx,
        tester.getTopLeft(find.text('Änderungen').first).dx,
      );
    }

    testWidgets('side cards share one column on a laptop', (tester) async {
      final (exam, changes) = await columnsOf(tester, const Size(1440, 900));
      expect(exam, changes);
    });

    testWidgets('side cards split into two columns on big windows', (tester) async {
      final (exam, changes) = await columnsOf(tester, const Size(1920, 1080));
      expect(exam, isNot(changes));
    });
  });

  group('Desktop details', () {
    Future<AppController> pumpScreen(WidgetTester tester, Size size, Widget screen) async {
      setWindowSize(tester, size);
      final controller = await demoController(mondayMorning);
      addTearDown(controller.dispose);
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      await tester.pumpWidget(screenApp(controller, screen, ticker: ticker));
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('grades: header button on desktop, FAB on phones', (tester) async {
      await pumpScreen(tester, const Size(1440, 900), const GradesScreen());
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Note eintragen'), findsOneWidget);

      await pumpScreen(tester, const Size(360, 780), const GradesScreen());
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });

    testWidgets('week grid grows with the window height', (tester) async {
      double gridHeight() => tester
          .getSize(find.descendant(
            of: find.descendant(of: find.byType(WeekGrid), matching: find.byType(SingleChildScrollView)),
            matching: find.byType(SizedBox),
          ).first)
          .height;
      await pumpScreen(tester, const Size(1920, 800), const TimetableScreen());
      final short = gridHeight();
      await pumpScreen(tester, const Size(1920, 1200), const TimetableScreen());
      expect(gridHeight(), greaterThan(short));
    });
  });

  group('All screens', () {
    final screens = <String, Widget>{
      'home': const HomeScreen(),
      'timetable': const TimetableScreen(),
      'grades': const GradesScreen(),
      'absences': const AbsencesScreen(),
      'filter': const FilterScreen(),
      'tasks': const TasksScreen(),
      'messages': const MessagesScreen(),
      'settings': const SettingsScreen(),
    };
    const sizes = {'phone': Size(360, 780), 'googlebook': Size(1440, 900), 'desktop': Size(1920, 1080)};

    for (final size in sizes.entries) {
      for (final locale in const [Locale('de'), Locale('en')]) {
        for (final brightness in Brightness.values) {
          testWidgets(
            'render without errors: ${size.key}, ${locale.languageCode}, ${brightness.name}',
            (tester) async {
              setWindowSize(tester, size.value);
              final controller = await demoController(mondayMorning);
              addTearDown(controller.dispose);
              final ticker = NowTicker(clock: () => mondayMorning);
              addTearDown(ticker.dispose);

              for (final screen in screens.entries) {
                await tester.pumpWidget(
                  screenApp(
                    controller,
                    KeyedSubtree(
                      key: ValueKey(screen.key),
                      child: screen.value,
                    ),
                    ticker: ticker,
                    locale: locale,
                    brightness: brightness,
                  ),
                );
                await tester.pump(const Duration(milliseconds: 500));
                await tester.pump(const Duration(seconds: 2));
                expect(tester.takeException(), isNull, reason: screen.key);
              }
            },
          );
        }
      }
    }
  });
}
