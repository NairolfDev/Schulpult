import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units_watch_payload/units_watch_payload.dart';
import 'package:units_wear/src/payload_store.dart';
import 'package:units_wear/src/round_scale.dart';
import 'package:units_wear/src/theme.dart';
import 'package:units_wear/src/wear_home.dart';

class FakeLink implements PhoneLink {
  FakeLink([this.initial = const []]);

  final List<Map<String, dynamic>> initial;
  final controller = StreamController<Map<String, dynamic>>.broadcast();

  @override
  Future<List<Map<String, dynamic>>> receivedContexts() async => initial;

  @override
  Stream<Map<String, dynamic>> get contexts => controller.stream;
}

DateTime at(int h, int m, {int day = 7}) => DateTime(2026, 12, day, h, m);

WatchPayload samplePayload({String lang = 'de', DateTime? generatedAt}) {
  WatchLesson l(
    int h1,
    int m1,
    int h2,
    int m2,
    String sub, {
    String room = '',
    WatchLessonState st = WatchLessonState.normal,
    int day = 7,
  }) => WatchLesson(
    start: at(h1, m1, day: day),
    end: at(h2, m2, day: day),
    subject: sub,
    room: room,
    teacher: 'MAI',
    state: st,
    color: 0xFF60A5FA,
  );
  return WatchPayload(
    generatedAt: generatedAt ?? at(7, 42),
    language: lang,
    profile: 'HTL Grieskirchen · 4AHIT',
    days: [
      WatchDay(
        date: DateTime(2026, 12, 7),
        lessons: [
          l(8, 0, 9, 40, 'AM', room: 'E12'),
          l(9, 55, 10, 45, 'E', st: WatchLessonState.cancelled),
          l(10, 45, 12, 25, 'NVS', room: 'Labor 3', st: WatchLessonState.exam),
          l(13, 15, 14, 55, 'SEW', room: 'E21', st: WatchLessonState.changed),
        ],
      ),
      WatchDay(
        date: DateTime(2026, 12, 8),
        lessons: [
          l(8, 0, 9, 40, 'D', room: 'E12', day: 8),
          l(9, 55, 11, 35, 'GGP', room: 'E12', day: 8),
        ],
      ),
    ],
    absence: const WatchAbsence(hours: 21, limit: 32),
    nextExam: WatchExam(
      date: DateTime(2026, 12, 7),
      subject: 'NVS',
      title: 'Test',
    ),
    nextDeadline: WatchExam(
      date: DateTime(2026, 12, 9),
      subject: 'Physik',
      title: 'Protokoll',
    ),
  );
}

Future<PayloadStore> startedStore(List<Map<String, dynamic>> contexts) async {
  final store = PayloadStore(link: FakeLink(contexts));
  await store.start();
  return store;
}

Widget app(PayloadStore store, DateTime now) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: wearTheme(),
  home: WearHome(store: store, clock: () => now, rotary: const Stream.empty()),
);

void setWatch(WidgetTester tester, double size) {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = Size(size * 2, size * 2);
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() => initializeDateFormatting());
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in [192.0, 227.0]) {
    testWidgets('timeline fits a ${size.toInt()} dp round watch', (
      tester,
    ) async {
      setWatch(tester, size);
      final store = await tester.runAsync(
        () => startedStore([samplePayload().toContext()]),
      );
      await tester.pumpWidget(app(store!, at(9, 10)));
      await tester.pump();

      expect(find.text('JETZT'), findsOneWidget);
      expect(find.text('AM'), findsWidgets);
      expect(find.text('noch 30 min'), findsOneWidget);
      expect(find.text('09:10'), findsOneWidget, reason: 'clock at the top');
      expect(tester.takeException(), isNull);

      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Entfall'),
        60,
        scrollable: list,
      );
      expect(find.text('Entfall'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Morgen'),
        60,
        scrollable: list,
      );
      await tester.scrollUntilVisible(
        find.text('Nächste Abgabe'),
        60,
        scrollable: list,
      );
      expect(find.textContaining('Physik'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Fehlstunden'),
        60,
        scrollable: list,
      );
      expect(find.text('21 / 32 h'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('break shows the next lesson, evening the next day', (
    tester,
  ) async {
    setWatch(tester, 227);
    final store = await tester.runAsync(
      () => startedStore([samplePayload(lang: 'en').toContext()]),
    );
    await tester.pumpWidget(app(store!, at(9, 45)));
    expect(find.text('UP NEXT'), findsOneWidget);
    expect(find.text('NVS'), findsWidgets, reason: 'E is cancelled');
    expect(find.text('in 60 min'), findsNothing);
    expect(find.text('in 1 h'), findsOneWidget);

    await tester.pumpWidget(app(store, at(18, 0)));
    await tester.pump();
    expect(find.text('TOMORROW'), findsOneWidget);
    expect(find.text('from 08:00'), findsOneWidget);
    expect(find.text('Tomorrow'), findsOneWidget);
  });

  testWidgets('without data it explains what to do', (tester) async {
    setWatch(tester, 192);
    final store = await tester.runAsync(() => startedStore(const []));
    await tester.pumpWidget(app(store!, at(9, 0)));
    expect(find.textContaining('Schulpult'), findsWidgets);
    expect(find.textContaining('phone'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('items shrink to the chord near the edge of a round screen', () {
    double scale(double distance) => RenderRoundScreenScale.scaleFor(
      width: 180,
      distance: distance,
      radius: 113.5,
      minScale: .6,
    );
    expect(scale(0), 1, reason: 'full width in the middle');
    expect(scale(60), 1);
    expect(scale(80), closeTo(.86, .02));
    expect(scale(110), .6, reason: 'clamped at the very edge');
    expect(scale(200), .6);
  });

  test('store keeps the newest payload and restores it offline', () async {
    final link = FakeLink([samplePayload(generatedAt: at(7, 0)).toContext()]);
    var redraws = 0;
    final store = PayloadStore(
      link: link,
      refreshSurfaces: () async => redraws++,
    );
    await store.start();
    expect(store.payload!.generatedAt, at(7, 0));
    await Future<void>.delayed(Duration.zero);
    expect(redraws, 1, reason: 'tile and complication redraw after new data');

    link.controller.add(samplePayload(generatedAt: at(6, 0)).toContext());
    await Future<void>.delayed(Duration.zero);
    expect(store.payload!.generatedAt, at(7, 0), reason: 'older is ignored');
    expect(redraws, 1);

    link.controller.add(samplePayload(generatedAt: at(8, 0)).toContext());
    await Future<void>.delayed(Duration.zero);
    expect(store.payload!.generatedAt, at(8, 0));
    await Future<void>.delayed(Duration.zero);
    expect(redraws, 2);
    store.dispose();

    // Next start without the phone: the saved copy is shown.
    final offline = PayloadStore(
      link: FakeLink(),
      refreshSurfaces: () async => redraws++,
    );
    await offline.start();
    expect(redraws, 2, reason: 'reading the saved copy changes nothing');
    expect(offline.payload!.generatedAt, at(8, 0));
    expect(offline.payload!.days.first.lessons.length, 4);
  });
}
