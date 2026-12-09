import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/demo_untis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/desktop_window.dart';
import 'package:units/core/services/files_bridge.dart';
import 'package:units/core/services/tray.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/features/shell/desktop_menu.dart';
import 'package:units/l10n/l10n.dart';

import 'support/harness.dart';

List<PlatformMenuItem> _flatten(List<PlatformMenuItem> items) => [
      for (final item in items)
        if (item is PlatformMenu)
          ..._flatten(item.menus)
        else if (item is PlatformMenuItemGroup)
          ..._flatten(item.members)
        else
          item,
    ];

void main() {
  group('files bridge', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('schulpult/files');
    tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    test('off Android: never a desktop, never asks the channel', () async {
      var asked = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        asked = true;
        return true;
      });
      await FilesBridge.refresh();
      expect(FilesBridge.desktop.value, isFalse);
      expect(asked, isFalse);
    });

    test('Android: asks the device, keeps the last answer when the channel fails', () async {
      final wasAndroid = FilesBridge.isAndroid;
      FilesBridge.isAndroid = true;
      addTearDown(() {
        FilesBridge.isAndroid = wasAndroid;
        FilesBridge.desktop.value = false;
      });
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'isDesktop');
        return true;
      });
      await FilesBridge.refresh();
      expect(FilesBridge.desktop.value, isTrue);
      messenger.setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'gone'));
      await FilesBridge.refresh();
      expect(FilesBridge.desktop.value, isTrue, reason: 'the last answer stays');
    });

    test('no app for a file: a clear sentence, not a code', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.arguments, {'path': '/data/eduvidual/a.xyz', 'mime': null});
        throw PlatformException(code: 'no_app');
      });
      final error = await FilesBridge.open('/data/eduvidual/a.xyz').then<Object?>((_) => null, onError: (Object e) => e);
      expect(error, isA<FileOpenException>().having((e) => e.code, 'code', 'no_app'));
      expect(
        friendlyError(lookupAppLocalizations(const Locale('de')), error!),
        'Keine App auf diesem Gerät kann diese Datei öffnen.',
      );
    });

    group('documents folder (SAF)', () {
      const tree = 'content://com.android.externalstorage.documents/tree/primary%3ASchule';
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      test('list: sizes and times, a missing time stays unknown', () async {
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'docsList');
          expect(call.arguments, {'tree': tree});
          return {
            '2026-27/DBI/00 Woche 1/a.pdf': [3, 1793000000000],
            '2026-27/DBI/00 Woche 1/Hinweis.md': [12, null],
          };
        });
        final files = await SafDocsTarget(tree).list();
        expect(files.keys, {'2026-27/DBI/00 Woche 1/a.pdf', '2026-27/DBI/00 Woche 1/Hinweis.md'});
        expect(files['2026-27/DBI/00 Woche 1/a.pdf'], (size: 3, modified: DateTime.fromMillisecondsSinceEpoch(1793000000000)));
        expect(files['2026-27/DBI/00 Woche 1/Hinweis.md'], (size: 12, modified: null));
      });

      test('write: a file goes as its path and is gone afterwards, a text as bytes', () async {
        final dir = Directory.systemTemp.createTempSync('schulpult_saf_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final calls = <MethodCall>[];
        var fail = false;
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          final args = call.arguments as Map;
          if (args['path'] != null) expect(File(args['path'] as String).readAsStringSync(), 'pdf', reason: 'still there while written');
          if (fail) throw PlatformException(code: 'not_writable');
          return null;
        });
        final target = SafDocsTarget(tree);
        final src = File('${dir.path}/0')..writeAsStringSync('pdf');
        await target.writeFile('DBI/a.pdf', src);
        expect(calls.single.method, 'docsWrite');
        expect(calls.single.arguments, {'tree': tree, 'rel': 'DBI/a.pdf', 'path': src.path});
        expect(src.existsSync(), isFalse);

        calls.clear();
        await target.writeText('DBI/Hinweis.md', 'Größe');
        final bytes = (calls.single.arguments as Map)['bytes'];
        expect(bytes, isA<Uint8List>());
        expect(utf8.decode(bytes as Uint8List), 'Größe');

        fail = true;
        final failed = File('${dir.path}/1')..writeAsStringSync('pdf');
        await expectLater(target.writeFile('DBI/b.pdf', failed), throwsA(isA<DocsFolderException>()));
        expect(failed.existsSync(), isFalse, reason: 'no temp file left when writing fails');
      });

      test('read, delete and check; errors are typed', () async {
        messenger.setMockMethodCallHandler(channel, (call) async => switch (call.method) {
              'docsRead' when (call.arguments as Map)['rel'] == 'a.md' => Uint8List.fromList(utf8.encode('# Notiz')),
              'docsRead' => null,
              'docsDelete' => null,
              _ => throw PlatformException(code: 'no_access'),
            });
        final target = SafDocsTarget(tree);
        expect(await target.read('a.md'), '# Notiz');
        expect(await target.read('b.md'), isNull);
        await target.delete('a.md');
        await expectLater(
          target.check(),
          throwsA(isA<DocsFolderException>().having((e) => e.code, 'code', 'no_access')),
        );
      });
    });
  });

  group('desktop window', () {
    const display = Rect.fromLTWH(0, 0, 1920, 1040);

    test('saved bounds survive a round trip', () {
      const bounds = Rect.fromLTWH(120, 80, 1100, 760);
      final back = DesktopWindow.decode(DesktopWindow.encode(bounds, maximized: true))!;
      expect(back.bounds, bounds);
      expect(back.maximized, isTrue);
      expect(DesktopWindow.decode(DesktopWindow.encode(bounds))!.maximized, isFalse);
      expect(DesktopWindow.decode('{"x":1}'), isNull);
      expect(DesktopWindow.decode('nonsense'), isNull);
      expect(DesktopWindow.decode('{"x":0,"y":0,"w":-5,"h":100}'), isNull);
    });

    test('bounds are put back on a visible display and grown to the minimum', () {
      expect(DesktopWindow.restore(const Rect.fromLTWH(100, 100, 900, 700), [display]),
          const Rect.fromLTWH(100, 100, 900, 700));
      // Too small: grown to 360 × 560.
      expect(DesktopWindow.restore(const Rect.fromLTWH(50, 50, 200, 300), [display]),
          const Rect.fromLTWH(50, 50, 360, 560));
      // A second monitor on the left, at negative coordinates.
      const left = Rect.fromLTWH(-1280, 0, 1280, 1000);
      expect(DesktopWindow.restore(const Rect.fromLTWH(-1000, 100, 800, 600), [display, left]),
          isNotNull);
    });

    test('a window on an unplugged monitor falls back to the default', () {
      expect(DesktopWindow.restore(const Rect.fromLTWH(-1000, 100, 800, 600), [display]), isNull);
      // Only a sliver visible: not enough to grab it.
      expect(DesktopWindow.restore(const Rect.fromLTWH(1880, 100, 800, 600), [display]), isNull);
    });
  });

  group('macOS menu bar', () {
    test('Go menu opens today, the neighbour weeks, tabs, search and refresh', () async {
      final controller = await demoController(mondayMorning);
      final links = <String>[];
      final menu = DesktopMenuBar(
        controller: controller,
        onLink: (uri) => links.add(uri.toString()),
        enabled: true,
        child: const SizedBox(),
      );
      final l10n = lookupAppLocalizations(const Locale('de'));
      final top = menu.menus(l10n);
      expect([for (final m in top) (m as PlatformMenu).label], ['Schulpult', 'Gehe zu', 'Fenster']);

      final items = {
        for (final item in _flatten(top))
          if (item is! PlatformProvidedMenuItem) item.label: item,
      };
      for (final label in ['Heute', 'Vorherige Woche', 'Nächste Woche', 'Plan', 'Suchen …', 'Aktualisieren', 'Einstellungen …']) {
        items[label]!.onSelected!();
      }
      final monday = controller.selectedWeekStart;
      String day(DateTime d) =>
          '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
      expect(links, [
        'units://timetable?date=20261130',
        'units://timetable?date=${day(monday.subtract(const Duration(days: 7)))}',
        'units://timetable?date=${day(monday.add(const Duration(days: 7)))}',
        'units://timetable',
        'units://search',
        'units://refresh',
        'units://settings',
      ]);
      // Every item has a ⌘ shortcut.
      for (final item in items.values) {
        expect((item.shortcut as SingleActivator?)?.meta, isTrue, reason: item.label);
      }
      controller.dispose();
    });

    testWidgets('other platforms keep the plain app', (tester) async {
      final controller = await demoController(mondayMorning);
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: localizationDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DesktopMenuBar(controller: controller, onLink: (_) {}, child: const Text('App')),
      ));
      expect(find.byType(PlatformMenuBar), findsNothing);
      expect(find.text('App'), findsOneWidget);
      controller.dispose();
    });
  });

  group('Windows tray', () {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late bool wasSupported;
    late List<MethodCall> calls;

    setUp(() {
      wasSupported = Tray.isSupported;
      Tray.isSupported = true;
      calls = [];
      messenger.setMockMethodCallHandler(Tray.channel, (call) async {
        calls.add(call);
        return null;
      });
    });
    tearDown(() {
      Tray.stop();
      Tray.isSupported = wasSupported;
      messenger.setMockMethodCallHandler(Tray.channel, null);
    });

    Future<AppController> controllerFor(String language, {bool signIn = true}) async {
      const profile = SchoolProfile(id: 'p', server: 'demo.webuntis.com', schoolLoginName: 'demo', username: 'max', schoolDisplayName: 'Demo');
      seedStorage(settings: UserSettings(languageCode: language), profiles: [if (signIn) profile]);
      await LocalCache().saveCredentials(
        profile.id,
        SavedCredentials(server: profile.server, school: profile.schoolLoginName, username: profile.username, password: 'secret'),
      );
      final controller = AppController(
        cache: LocalCache(),
        clock: () => mondayMorning,
        clientFactory: () => DemoUntisClient(clock: () => mondayMorning),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      if (signIn) await controller.activateProfile(profile.id);
      return controller;
    }

    Map<Object?, Object?> sent() => calls.last.arguments as Map<Object?, Object?>;

    test('menu in the app language, the current lesson as tooltip, sent only when changed', () async {
      final controller = await controllerFor('de');
      Tray.start(controller, onSync: () {});
      await pumpEventQueue();
      expect(calls.single.method, 'update');
      expect(sent()['open'], 'Öffnen');
      expect(sent()['sync'], 'Jetzt synchronisieren');
      expect(sent()['quit'], 'Beenden');
      expect(sent()['tooltip'], startsWith('Schulpult\nJetzt: '));

      await Tray.update();
      expect(calls, hasLength(1), reason: 'nothing changed');

      await controller.updateSettings(controller.settings.copyWith(languageCode: 'en'));
      await Tray.update();
      expect(calls, hasLength(2));
      expect(sent()['open'], 'Open');
      expect(sent()['sync'], 'Sync now');
      expect(sent()['quit'], 'Quit');
      expect(sent()['tooltip'], startsWith('Schulpult\nNow: '));
    });

    test('before sign-in the tooltip is just the name', () async {
      final controller = await controllerFor('de', signIn: false);
      Tray.start(controller, onSync: () {});
      await pumpEventQueue();
      expect(sent()['tooltip'], 'Schulpult');
    });

    test('the X hides into the tray: a notification the first time only, also after a restart', () async {
      final controller = await controllerFor('de');
      final shown = <String>[];
      final platformNotify = Tray.notify;
      Tray.notify = (title, body) async => shown.add('$title: $body');
      addTearDown(() => Tray.notify = platformNotify);
      Future<void> closeWindow() => messenger.handlePlatformMessage(
            Tray.channel.name,
            Tray.channel.codec.encodeMethodCall(const MethodCall('closedToTray')),
            (_) {},
          );

      Tray.start(controller, onSync: () {});
      await closeWindow();
      await closeWindow();
      await pumpEventQueue();
      expect(shown, ['Schulpult: Schulpult läuft im Infobereich weiter. Beenden kannst du es über das Symbol dort.']);

      Tray.stop(); // the app starts again
      Tray.start(controller, onSync: () {});
      await closeWindow();
      await pumpEventQueue();
      expect(shown, hasLength(1));
    });

    test('started hidden (autostart): maximized once shown, hidden again in the tray', () async {
      final controller = await controllerFor('de');
      const window = MethodChannel('window_manager');
      final windowCalls = <String>[];
      messenger.setMockMethodCallHandler(window, (call) async {
        windowCalls.add(call.method);
        return call.method == 'isMinimized' ? false : null;
      });
      const screens = MethodChannel('dev.leanflutter.plugins/screen_retriever');
      messenger.setMockMethodCallHandler(screens, (call) async => {
            'displays': [
              {'id': '1', 'size': {'width': 1920.0, 'height': 1080.0}},
            ],
          });
      final platformNotify = Tray.notify;
      Tray.notify = (title, body) async {};
      addTearDown(() {
        messenger.setMockMethodCallHandler(window, null);
        messenger.setMockMethodCallHandler(screens, null);
        Tray.notify = platformNotify;
        DesktopWindow.visible.value = true;
      });
      await (await SharedPreferences.getInstance())
          .setString(DesktopWindow.storageKey, DesktopWindow.encode(const Rect.fromLTWH(0, 0, 900, 700), maximized: true));
      Future<void> runner(String method) => messenger.handlePlatformMessage(
            Tray.channel.name,
            Tray.channel.codec.encodeMethodCall(MethodCall(method)),
            (_) {},
          );

      await DesktopWindow.initialize(hidden: true);
      expect(DesktopWindow.visible.value, isFalse);
      expect(windowCalls, contains('setBounds'), reason: 'placed as before');
      expect(windowCalls, isNot(contains('maximize')), reason: 'maximizing would show it');
      Tray.start(controller, onSync: () {});
      await runner('shown'); // "Öffnen" in the tray
      expect(DesktopWindow.visible.value, isTrue);
      expect(windowCalls.where((m) => m == 'maximize'), hasLength(1));

      await runner('closedToTray');
      expect(DesktopWindow.visible.value, isFalse);
      await runner('shown');
      expect(DesktopWindow.visible.value, isTrue);
      expect(windowCalls.where((m) => m == 'maximize'), hasLength(1), reason: 'only the first time');

      windowCalls.clear();
      await DesktopWindow.show(); // a reminder clicked while in the tray
      expect(windowCalls, ['isMinimized', 'show', 'focus']);
    });

    test('autostart: only for a setup install; the settings and the tray menu agree', () async {
      final controller = await controllerFor('de');
      final wasInstalled = DesktopWindow.installedBySetup;
      addTearDown(() => DesktopWindow.installedBySetup = wasInstalled);
      DesktopWindow.installedBySetup = false;
      Tray.start(controller, onSync: () {});
      await pumpEventQueue();
      expect(Tray.canAutostart, isFalse);
      expect(sent()['autostart'], '', reason: 'unpacked from the ZIP: no menu item');
      expect(calls.map((c) => c.method), isNot(contains('getAutostart')));
      Tray.stop();

      DesktopWindow.installedBySetup = true;
      var registry = false;
      messenger.setMockMethodCallHandler(Tray.channel, (call) async {
        calls.add(call);
        if (call.method == 'getAutostart') return registry;
        if (call.method == 'setAutostart') registry = call.arguments as bool;
        return null;
      });
      calls.clear();
      Tray.start(controller, onSync: () {});
      await pumpEventQueue();
      expect(Tray.autostart.value, isFalse);
      expect((calls.firstWhere((c) => c.method == 'update').arguments as Map)['autostart'], 'Mit Windows starten');

      await Tray.setAutostart(true);
      expect(registry, isTrue);
      expect(Tray.autostart.value, isTrue);
      await messenger.handlePlatformMessage(
        Tray.channel.name,
        Tray.channel.codec.encodeMethodCall(const MethodCall('autostart', false)), // unticked in the tray
        (_) {},
      );
      expect(Tray.autostart.value, isFalse);
    });

    testWidgets('the settings switch "Mit Windows starten"', (tester) async {
      final wasInstalled = DesktopWindow.installedBySetup;
      addTearDown(() => DesktopWindow.installedBySetup = wasInstalled);
      DesktopWindow.installedBySetup = true;
      var registry = false;
      messenger.setMockMethodCallHandler(Tray.channel, (call) async {
        if (call.method == 'getAutostart') return registry;
        if (call.method == 'setAutostart') registry = call.arguments as bool;
        return null;
      });
      setWindowSize(tester, const Size(1200, 900)); // a Windows window
      final controller = (await tester.runAsync(() => controllerFor('de')))!;
      Tray.start(controller, onSync: () {});
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      final router = appRouter(controller)..go('/settings');
      addTearDown(router.dispose);
      await tester.pumpWidget(routerApp(controller, router, ticker: ticker));
      await tester.pumpAndSettle();
      if (find.byType(BottomSheet).evaluate().isNotEmpty) {
        await tester.tapAt(const Offset(200, 10));
        await tester.pumpAndSettle();
      }
      final tile = find.widgetWithText(SwitchListTile, 'Mit Windows starten');
      await tester.scrollUntilVisible(tile, 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(tile).value, isFalse);

      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(registry, isTrue);
      expect(tester.widget<SwitchListTile>(tile).value, isTrue);

      DesktopWindow.installedBySetup = false; // unpacked from the ZIP
      router.go('/home');
      await tester.pumpAndSettle();
      router.go('/settings');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Im Hintergrund aktualisieren'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Mit Windows starten'), findsNothing);
      Tray.stop(); // its minute timer
    });

    test('"Jetzt synchronisieren" in the tray menu syncs', () async {
      final controller = await controllerFor('de');
      var synced = 0;
      Tray.start(controller, onSync: () => synced++);
      await messenger.handlePlatformMessage(
        Tray.channel.name,
        Tray.channel.codec.encodeMethodCall(const MethodCall('sync')),
        (_) {},
      );
      expect(synced, 1);
    });
  });

  group('Linux without a keyring', () {
    test('credentials are neither read nor written, login explains why', () async {
      seedStorage();
      final cache = LocalCache(secretServiceCheck: () async => false);
      expect(await cache.secretStoreAvailable(), isFalse);
      expect(await cache.loadCredentials('p1'), isNull);
      await expectLater(
        cache.saveCredentials(
          'p1',
          const SavedCredentials(server: 's', school: 'x', username: 'u', password: 'p'),
        ),
        throwsA(isA<SecretStoreUnavailableException>()),
      );
      await cache.clearCredentials('p1');

      final controller = AppController(
        cache: cache,
        clock: () => mondayMorning,
        clientFactory: () => DemoUntisClient(clock: () => mondayMorning),
      );
      await controller.initialize();
      final ok = await controller.login(
        server: 'school.webuntis.com',
        school: 'demo',
        username: 'max',
        password: 'secret',
      );
      expect(ok, isFalse);
      expect(controller.error?.kind, AppErrorKind.keychain);
      expect(controller.profiles, isEmpty, reason: 'nothing half-saved');
      expect(lookupAppLocalizations(const Locale('de')).errorKeychain, contains('gnome-keyring'));
      controller.dispose();
    });
  });
}
