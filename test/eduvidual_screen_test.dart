import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/demo_untis_client.dart';
import 'package:units/core/api/eduvidual_client.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/features/eduvidual/eduvidual_screen.dart';
import 'package:units/state/app_controller.dart';

import 'support/eduvidual_fake.dart';
import 'support/harness.dart';

void main() {
  testWidgets('overview, course page, forum, quiz and grades show the Eduvidual data', (tester) async {
    final now = DateTime(2026, 10, 14, 10);
    setWindowSize(tester, const Size(500, 1000));
    seedStorage();
    final controller = (await tester.runAsync(() async {
      final c = AppController(
        cache: LocalCache(),
        clock: () => now,
        client: DemoUntisClient(clock: () => now),
        eduvidualClientFactory: () =>
            EduvidualClient(httpClient: eduvidualSite([], functions: EduvidualClient.readOnlyFunctions.toList())),
      );
      await c.initialize();
      await c.startDemo();
      await c.eduvidual.connect(username: 'a', password: 'b');
      return c;
    }))!;
    addTearDown(controller.dispose);
    final ticker = NowTicker(clock: () => now);
    addTearDown(ticker.dispose);

    Future<void> back() async {
      tester.state<NavigatorState>(find.byType(Navigator).last).pop();
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(screenApp(controller, EduvidualScreen(controller: controller), ticker: ticker));
    await tester.pumpAndSettle();
    expect(find.text('Mitteilungen'), findsOneWidget);
    expect(find.text('Neue Bewertung'), findsOneWidget);
    expect(find.text('Schularbeit'), findsOneWidget);

    final course = controller.eduvidual.currentCourses.first;
    await tester.tap(find.text(course.fullName));
    await tester.pumpAndSettle();
    expect(find.text('Bitte Hefte mitnehmen'), findsOneWidget, reason: 'labels show inline');

    // A page opens natively.
    await tester.tap(find.text('Skriptum'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hallo'), findsOneWidget);
    await back();

    // A quiz: attempts and the way to the browser.
    await tester.tap(find.text('Wiederholung'));
    await tester.pumpAndSettle();
    expect(find.text('Versuch 1'), findsOneWidget);
    expect(find.text('7,50 Punkte'), findsOneWidget);
    expect(find.text('Test im Browser öffnen'), findsOneWidget);
    await back();

    // Forums tab: announcements first, then the discussion with its posts.
    await tester.tap(find.text('Foren'));
    await tester.pumpAndSettle();
    final forums = tester.widgetList<ListTile>(find.byType(ListTile)).map((t) => (t.title as Text?)?.data).toList();
    expect(forums.indexOf('Ankündigungen'), lessThan(forums.indexOf('Fragen')));
    await tester.tap(find.text('Ankündigungen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test am Montag'));
    await tester.pumpAndSettle();
    expect(find.text('Danke'), findsOneWidget);
    expect(find.text('stoff.pdf'), findsOneWidget);
    await back();
    await back();

    await tester.tap(find.text('Noten'));
    await tester.pumpAndSettle();
    expect(find.text('Test 1'), findsOneWidget);
    expect(find.text('7,50 (75,00 %)'), findsOneWidget);
  });
}
