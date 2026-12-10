import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/services/desktop_window.dart';
import 'package:units/core/services/file_download.dart';
import 'package:units/core/services/update_service.dart';
import 'package:units/features/update/update_prompt.dart';
import 'package:units/l10n/l10n.dart';

import 'support/harness.dart';

Map<String, dynamic> _release(String tag, {List<String> assets = const []}) => {
  'tag_name': tag,
  'name': 'Schulpult $tag',
  'html_url': 'https://github.com/NairolfDev/Schulpult/releases/tag/$tag',
  'body': '## Neu\n- **Wear OS** App\n- Update-Prüfung\n\n| Datei | Plattform |\n|---|---|',
  'published_at': '2026-12-06T10:00:00Z',
  'assets': [
    for (final name in assets)
      {
        'name': name,
        'size': 1000,
        'browser_download_url':
            'https://github.com/NairolfDev/Schulpult/releases/download/$tag/$name',
      },
  ],
};

/// Answers only the "latest release" endpoint of the Schulpult repository; any
/// other URL gets a 400, which the service reports as an error.
MockClient _github(Object? latest, {int status = 200}) =>
    MockClient((request) async {
      final expected = Uri.https(
        'api.github.com',
        '/repos/NairolfDev/Schulpult/releases/latest',
      );
      if (request.url != expected) return http.Response('wrong url', 400);
      if (latest == null) return http.Response('{"message":"Not Found"}', 404);
      return http.Response.bytes(
        utf8.encode(jsonEncode(latest)),
        status,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    });

const _allAssets = [
  'Schulpult-2.1.0-android.apk',
  'Schulpult-2.1.0-android-play.aab',
  'Schulpult-2.1.0-wearos.apk',
  'Schulpult-2.1.0-windows-setup.exe',
  'Schulpult-2.1.0-windows.zip',
  'Schulpult-2.1.0-macos.dmg',
  'Schulpult-2.1.0-linux-x64.tar.gz',
  'Schulpult-2.1.0-ios.zip',
];

void main() {
  group('AppVersion', () {
    test('parses tags, build numbers and pre-releases', () {
      expect(AppVersion.tryParse('v2.1.0'), const AppVersion(2, 1, 0));
      expect(AppVersion.tryParse('2.0.0+20000'), const AppVersion(2, 0, 0));
      expect(AppVersion.tryParse('3'), const AppVersion(3, 0, 0));
      expect(AppVersion.tryParse('2.1.0-beta.1')!.preRelease, 'beta.1');
      expect(AppVersion.tryParse('latest'), isNull);
    });

    test('orders versions semantically', () {
      AppVersion v(String s) => AppVersion.tryParse(s)!;
      expect(v('2.10.0') > v('2.9.9'), isTrue);
      expect(v('2.1.0') > v('2.1.0-beta.2'), isTrue);
      expect(v('2.1.0-beta.2') > v('2.1.0-beta.1'), isTrue);
      expect(v('2.0.0') > v('2.0.0'), isFalse);
    });
  });

  group('UpdateService', () {
    test('picks the download for each platform', () {
      final assets = [
        for (final name in _allAssets)
          ReleaseAsset(name: name, url: Uri.parse('https://x/$name')),
      ];
      String? pick(UpdatePlatform p) =>
          UpdateService.pickAsset(assets, p)?.name;
      expect(pick(UpdatePlatform.android), 'Schulpult-2.1.0-android.apk');
      expect(pick(UpdatePlatform.windows), 'Schulpult-2.1.0-windows-setup.exe');
      expect(pick(UpdatePlatform.macos), 'Schulpult-2.1.0-macos.dmg');
      expect(pick(UpdatePlatform.linux), 'Schulpult-2.1.0-linux-x64.tar.gz');
      expect(
        pick(UpdatePlatform.ios),
        isNull,
        reason: 'iOS goes to the release page',
      );
    });

    test('reports a newer release with the platform asset', () async {
      final service = UpdateService(
        client: _github(_release('v2.1.0', assets: _allAssets)),
      );
      final update = await service.check(
        currentVersion: '2.0.0',
        platform: UpdatePlatform.android,
      );
      expect(update, isNotNull);
      expect(update!.release.version, const AppVersion(2, 1, 0));
      expect(update.downloadUrl.path, endsWith('/Schulpult-2.1.0-android.apk'));
    });

    test('no update for the same or an older release', () async {
      for (final tag in ['v2.0.0', 'v1.9.3']) {
        final service = UpdateService(
          client: _github(_release(tag, assets: _allAssets)),
        );
        expect(
          await service.check(
            currentVersion: '2.0.0',
            platform: UpdatePlatform.linux,
          ),
          isNull,
        );
      }
    });

    test(
      'a private repository or no release yet (404) means no update',
      () async {
        final service = UpdateService(client: _github(null));
        expect(
          await service.check(
            currentVersion: '2.0.0',
            platform: UpdatePlatform.windows,
          ),
          isNull,
        );
      },
    );

    test(
      'falls back to the release page when the platform has no file',
      () async {
        final service = UpdateService(client: _github(_release('v2.1.0')));
        final update = await service.check(
          currentVersion: '2.0.0',
          platform: UpdatePlatform.macos,
        );
        expect(
          update!.downloadUrl.toString(),
          'https://github.com/NairolfDev/Schulpult/releases/tag/v2.1.0',
        );
      },
    );

    test('server errors surface as UpdateCheckException', () async {
      final service = UpdateService(
        client: _github(_release('v2.1.0'), status: 500),
      );
      expect(
        () => service.check(
          currentVersion: '2.0.0',
          platform: UpdatePlatform.android,
        ),
        throwsA(isA<UpdateCheckException>()),
      );
    });

    test('release notes are shortened to plain text for the dialog', () {
      final notes = UpdateService.shortNotes(
        _release('v2.1.0')['body'] as String,
      );
      expect(notes, contains('Neu'));
      expect(notes, contains('- Wear OS App'));
      expect(notes, isNot(contains('|')));
      expect(notes, isNot(contains('**')));
    });
  });

  group('Windows update in the app', () {
    const setupUrl = 'https://github.com/NairolfDev/Schulpult/releases/download/v4.0.0/Schulpult-4.0.0-windows-setup.exe';
    late bool wasSelfInstallable;
    setUp(() => wasSelfInstallable = UpdateService.selfInstallable);
    tearDown(() => UpdateService.selfInstallable = wasSelfInstallable);

    test('only release files of this repository are trusted', () {
      bool ok(String url) => UpdateService.isTrustedAsset(Uri.parse(url));
      expect(ok(setupUrl), isTrue);
      expect(ok(setupUrl.replaceFirst('https:', 'http:')), isFalse);
      expect(ok(setupUrl.replaceFirst('github.com', 'github.com.evil.example')), isFalse);
      expect(ok(setupUrl.replaceFirst('github.com', 'objects.githubusercontent.com')), isFalse);
      expect(ok(setupUrl.replaceFirst('github.com', 'github.com:8443')), isFalse);
      expect(ok(setupUrl.replaceFirst('github.com', 'max@github.com')), isFalse);
      expect(ok(setupUrl.replaceFirst('NairolfDev', 'someone')), isFalse);
      expect(ok('https://github.com/NairolfDev/Schulpult/releases/download/../../../evil/x/releases/download/a.exe'), isFalse);
    });

    test('the setup arrives whole or not at all', () async {
      final dir = Directory.systemTemp.createTempSync('schulpult_update_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/setup.exe');
      final requests = <http.Request>[];
      final service = UpdateService(client: MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(List.filled(1000, 7), 200);
      }));
      ReleaseAsset asset(String url, int size) =>
          ReleaseAsset(name: 'Schulpult-4.0.0-windows-setup.exe', url: Uri.parse(url), size: size);

      final seen = <int>[];
      await service.download(asset(setupUrl, 1000), file, onProgress: (received, total) {
        expect(total, 1000);
        seen.add(received);
      });
      expect(file.lengthSync(), 1000);
      expect(seen.last, 1000);
      file.deleteSync();

      await expectLater(service.download(asset(setupUrl, 1200), file), throwsA(isA<UpdateCheckException>()));
      expect(dir.listSync(), isEmpty, reason: 'cut short: nothing to run');
      await expectLater(service.download(asset(setupUrl, 1000), file, cancelled: () => true), throwsA(isA<DownloadCancelled>()));
      expect(dir.listSync(), isEmpty);

      requests.clear();
      await expectLater(
        service.download(asset('https://evil.example/Schulpult-4.0.0-windows-setup.exe', 1000), file),
        throwsA(isA<UpdateCheckException>()),
      );
      expect(requests, isEmpty, reason: 'never even asked');
    });

    test('only a per-user setup install updates itself, and only with the setup file', () {
      UpdateInfo info(String name, {int size = 1000, String host = 'github.com'}) => UpdateInfo(
            current: const AppVersion(3, 0, 1),
            release: ReleaseInfo(
              tag: 'v4.0.0',
              version: const AppVersion(4, 0, 0),
              pageUrl: Uri.parse('https://github.com/NairolfDev/Schulpult/releases/tag/v4.0.0'),
            ),
            asset: ReleaseAsset(
              name: name,
              url: Uri.parse('https://$host/NairolfDev/Schulpult/releases/download/v4.0.0/$name'),
              size: size,
            ),
          );
      UpdateService.selfInstallable = true;
      expect(UpdateService.canSelfInstall(info('Schulpult-4.0.0-windows-setup.exe')), isTrue);
      expect(UpdateService.canSelfInstall(info('Schulpult-4.0.0-windows.zip')), isFalse);
      expect(UpdateService.canSelfInstall(info('Schulpult-4.0.0-windows-setup.exe', size: 0)), isFalse);
      expect(UpdateService.canSelfInstall(info('Schulpult-4.0.0-windows-setup.exe', host: 'evil.example')), isFalse);
      UpdateService.selfInstallable = false; // the ZIP, an all-users install, other platforms
      expect(UpdateService.canSelfInstall(info('Schulpult-4.0.0-windows-setup.exe')), isFalse);
    });

    testWidgets('a running sync gets 30 seconds at most before the setup closes Schulpult', (tester) async {
      var done = false;
      unawaited(UpdatePrompter.waitWhile(() => true).then((_) => done = true));
      await tester.pump(const Duration(seconds: 29));
      expect(done, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(done, isTrue);

      var syncing = true;
      done = false;
      unawaited(UpdatePrompter.waitWhile(() => syncing).then((_) => done = true));
      await tester.pump(const Duration(seconds: 3));
      expect(done, isFalse);
      syncing = false;
      await tester.pump(const Duration(seconds: 1));
      expect(done, isTrue);
    });

    /// The update dialog of a 3.0.1 setup install, 4.0.0 out with a setup of
    /// [served] bytes (its release says 1000).
    Future<({List<String> started, List<Uri> opened, int Function() quit})> offerUpdate(
      WidgetTester tester, {
      required int served,
      required bool Function() busy,
      bool nested = false,
    }) async {
      setWindowSize(tester, const Size(900, 700));
      SharedPreferences.setMockInitialValues({});
      PackageInfo.setMockInitialValues(
        appName: 'Schulpult',
        packageName: 'dev.nairolf.schulpult',
        version: '3.0.1',
        buildNumber: '30001',
        buildSignature: '',
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      UpdateService.selfInstallable = true;
      final started = <String>[], opened = <Uri>[];
      var quit = 0;
      final platformStart = UpdatePrompter.startSetup, platformQuit = UpdatePrompter.quit, platformOpen = UpdatePrompter.openUrl;
      UpdatePrompter.startSetup = (setup, args) async => started.add([setup, ...args].join(' '));
      UpdatePrompter.quit = () async => quit++;
      UpdatePrompter.openUrl = (url) async {
        opened.add(url);
        return true;
      };
      final setup = File('${Directory.systemTemp.path}${Platform.pathSeparator}Schulpult-update-setup.exe');
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        UpdatePrompter.startSetup = platformStart;
        UpdatePrompter.quit = platformQuit;
        UpdatePrompter.openUrl = platformOpen;
        if (setup.existsSync()) setup.deleteSync();
      });
      final latest = jsonEncode(_release('v4.0.0', assets: const ['Schulpult-4.0.0-windows-setup.exe']));
      final prompter = UpdatePrompter(
        busy: busy,
        service: UpdateService(client: MockClient((request) async {
          if (request.url.host == 'api.github.com') {
            return http.Response.bytes(utf8.encode(latest), 200, headers: const {'content-type': 'application/json; charset=utf-8'});
          }
          return http.Response.bytes(List.filled(served, 7), 200);
        })),
      );
      late BuildContext appContext;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: localizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('de'),
          // nested: started from Settings, a page in the shell's own navigator.
          home: nested
              ? Navigator(
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (context) {
                      appContext = context;
                      return const Scaffold(body: Text('Einstellungen'));
                    },
                  ),
                )
              : Builder(
                  builder: (context) {
                    appContext = context;
                    return const Scaffold();
                  },
                ),
        ),
      );
      unawaited(prompter.checkOnStart(() => appContext, now: DateTime(2026, 12, 9, 8)));
      await tester.pumpAndSettle();
      expect(find.textContaining('installiert es und startet neu'), findsOneWidget);
      await tester.tap(find.text('Jetzt aktualisieren'));
      await tester.pump();
      expect(find.text('Update wird geladen'), findsOneWidget);
      return (started: started, opened: opened, quit: () => quit);
    }

    /// Lets the real file I/O of the download finish.
    Future<void> settle(WidgetTester tester, bool Function() done) async {
      for (var i = 0; i < 300 && !done(); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      expect(done(), isTrue, reason: 'did not finish');
    }

    testWidgets('"Jetzt aktualisieren": loaded with progress, installed silently after the sync, then Schulpult quits', (tester) async {
      var syncing = true;
      final update = await offerUpdate(tester, served: 1000, busy: () => syncing);
      const restarting = 'Schulpult wird aktualisiert und startet gleich neu.';
      await settle(tester, () => find.text(restarting).evaluate().isNotEmpty);
      await tester.pump(const Duration(seconds: 5));
      expect(update.started, isEmpty, reason: 'a sync is still writing files');
      syncing = false;
      await tester.pump(const Duration(seconds: 1));
      expect(update.started, [
        '${Directory.systemTemp.path}${Platform.pathSeparator}Schulpult-update-setup.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /relaunch=1',
      ]);
      expect(update.quit(), 1);
      expect(update.opened, isEmpty);
    });

    testWidgets('a setup that cannot start closes its dialog, not a sheet that opened above it', (tester) async {
      var syncing = true;
      final update = await offerUpdate(tester, served: 1000, busy: () => syncing);
      UpdatePrompter.startSetup = (setup, args) async => throw const FileSystemException('blocked', 'setup.exe');
      await settle(tester, () => find.text('Schulpult wird aktualisiert und startet gleich neu.').evaluate().isNotEmpty);
      // The sync it waits for ends and opens the grade prompt.
      unawaited(showModalBottomSheet<void>(
        context: tester.element(find.byType(Scaffold).first),
        builder: (_) => const Text('Neue Noten'),
      ));
      await tester.pumpAndSettle();
      syncing = false;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Update wird geladen'), findsNothing);
      expect(find.text('Neue Noten'), findsOneWidget);
      expect(update.opened.single.toString(), setupUrl, reason: 'the browser instead');
      expect(update.quit(), 0);
    });

    testWidgets('a broken download goes to the browser instead, also when started from Settings', (tester) async {
      final update = await offerUpdate(tester, served: 700, busy: () => false, nested: true);
      await settle(tester, () => update.opened.isNotEmpty);
      await tester.pumpAndSettle();
      expect(update.opened.single.toString(), setupUrl);
      expect(update.started, isEmpty);
      expect(update.quit(), 0);
      expect(find.text('Update wird geladen'), findsNothing);
      expect(find.text('Einstellungen'), findsOneWidget, reason: 'Settings stay open');
    });
  });

  group('UpdatePrompter', () {
    test('no automatic check while the window sits in the tray', () async {
      SharedPreferences.setMockInitialValues({});
      DesktopWindow.visible.value = false;
      addTearDown(() => DesktopWindow.visible.value = true);
      var requests = 0;
      final prompter = UpdatePrompter(
        service: UpdateService(client: MockClient((_) async {
          requests++;
          return http.Response('', 404);
        })),
      );
      await prompter.checkOnStart(() => throw StateError('no dialog'), now: DateTime(2026, 12, 6, 8));
      expect(requests, 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(UpdatePrompter.lastCheckKey), isNull, reason: 'the 12 hours start with a real check');
    });

    testWidgets('asks once per version and remembers "skip"', (tester) async {
      setWindowSize(tester, const Size(400, 860));
      SharedPreferences.setMockInitialValues({});
      PackageInfo.setMockInitialValues(
        appName: 'Schulpult',
        packageName: 'dev.nairolf.schulpult',
        version: '2.0.0',
        buildNumber: '20000',
        buildSignature: '',
      );
      final prompter = UpdatePrompter(
        service: UpdateService(
          client: _github(_release('v2.1.0', assets: _allAssets)),
        ),
      );
      late BuildContext appContext;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: localizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('de'),
          home: Builder(
            builder: (context) {
              appContext = context;
              return const Scaffold();
            },
          ),
        ),
      );

      final first = prompter.checkOnStart(
        () => appContext,
        now: DateTime(2026, 12, 6, 8),
      );
      await tester.pumpAndSettle();
      expect(find.text('Update verfügbar'), findsOneWidget);
      expect(find.textContaining('Schulpult 2.1.0 ist da'), findsOneWidget);
      expect(find.textContaining('Wear OS'), findsOneWidget);

      await tester.tap(find.text('Diese Version überspringen'));
      await tester.pumpAndSettle();
      await first;
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(UpdatePrompter.skippedVersionKey), '2.1.0');

      // Within 12 hours: no new check at all.
      final second = prompter.checkOnStart(
        () => appContext,
        now: DateTime(2026, 12, 6, 12),
      );
      await tester.pumpAndSettle();
      await second;
      expect(find.text('Update verfügbar'), findsNothing);

      // Next day: checked again, but the skipped version stays quiet.
      final third = prompter.checkOnStart(
        () => appContext,
        now: DateTime(2026, 12, 7, 9),
      );
      await tester.pumpAndSettle();
      await third;
      expect(find.text('Update verfügbar'), findsNothing);
    });
  });
}
