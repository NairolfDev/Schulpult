import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/services/desktop_window.dart';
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
