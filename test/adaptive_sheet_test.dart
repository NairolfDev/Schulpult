import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/widgets/common.dart';

void main() {
  Future<void> open(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showAdaptiveSheet<void>(context: context, builder: (_) => const Text('Inhalt')),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Inhalt'), findsOneWidget);
  }

  testWidgets('phones get a bottom sheet', (tester) async {
    await open(tester, const Size(400, 800));
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('wide windows get a dialog', (tester) async {
    await open(tester, const Size(1400, 900));
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
  });

  Future<void> columns(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: WideColumns(start: [Text('links')], end: [Text('rechts')])),
    ));
  }

  testWidgets('WideColumns sits side by side on wide windows', (tester) async {
    await columns(tester, const Size(1400, 900));
    final start = tester.getTopLeft(find.text('links'));
    final end = tester.getTopLeft(find.text('rechts'));
    expect(end.dy, start.dy);
    expect(end.dx, greaterThan(start.dx));
  });

  testWidgets('WideColumns stacks on narrow windows', (tester) async {
    await columns(tester, const Size(800, 900));
    expect(tester.getTopLeft(find.text('rechts')).dy, greaterThan(tester.getTopLeft(find.text('links')).dy));
  });
}
