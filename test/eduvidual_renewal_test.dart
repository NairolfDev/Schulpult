import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/eduvidual_client.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/state/eduvidual_store.dart';

String _fixture(String name) => File('test/fixtures/eduvidual/$name.json').readAsStringSync();

http.Response _ok(String body) => http.Response.bytes(utf8.encode(body), 200, headers: {'content-type': 'application/json'});

/// Fake Eduvidual whose only valid token is [valid]; token.php hands out
/// `new-<n>` while [password] matches, and every REST call answers like
/// the default fixtures.
class _Site {
  _Site({this.password = 'geheim', this.valid = 'x'});

  String password;
  String valid;
  int logins = 0;
  final calls = <String>[];

  late final client = MockClient((request) async {
    if (request.url.path.endsWith('/login/token.php')) {
      logins++;
      if (request.bodyFields['password'] != password) return _ok(_fixture('token_invalid_login'));
      valid = 'new-$logins';
      return _ok(jsonEncode({'token': valid}));
    }
    final f = request.bodyFields;
    calls.add('${f['wsfunction']}@${f['wstoken']}');
    if (f['wstoken'] != valid) return _ok(_fixture('invalidtoken'));
    return switch (f['wsfunction']) {
      EduvidualClient.fnSiteInfo => _ok(_fixture('site_info')),
      EduvidualClient.fnCourses => _ok(_fixture('courses_last_empty')),
      _ => _ok('{"courses": [], "events": [], "grades": []}'),
    };
  });
}

void main() {
  group('silent renewal (client)', () {
    test('an expired token is renewed once for parallel calls', () async {
      final site = _Site();
      final renewed = <String>[];
      final client = EduvidualClient(httpClient: site.client)
        ..restore('old', username: 'max', password: 'geheim')
        ..onTokenRenewed = renewed.add;

      await Future.wait([client.siteInfo(), client.siteInfo(), client.siteInfo()]);

      expect(site.logins, 1);
      expect(renewed, ['new-1']);
      expect(client.token, 'new-1');
      await client.siteInfo();
      expect(site.logins, 1, reason: 'the new token keeps working');
    });

    test('without a stored password nothing is retried', () async {
      final site = _Site();
      final client = EduvidualClient(httpClient: site.client)..restore('old');
      await expectLater(
        client.siteInfo(),
        throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.auth)),
      );
      expect(site.logins, 0);
    });

    test('a rejected password is dropped and never tried again', () async {
      final site = _Site(password: 'anders');
      var rejected = 0;
      final client = EduvidualClient(httpClient: site.client)
        ..restore('old', username: 'max', password: 'geheim')
        ..onCredentialsRejected = () => rejected++;

      for (var i = 0; i < 2; i++) {
        await expectLater(
          client.siteInfo(),
          throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.auth)),
        );
      }
      expect(site.logins, 1);
      expect(rejected, 1);
    });
  });

  group('silent renewal (store)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
    });

    test('after a restart an expired token is renewed and saved, no sign-in needed', () async {
      final site = _Site(valid: 'x');
      final cache = LocalCache();
      final store = EduvidualStore(cache: cache, clientFactory: () => EduvidualClient(httpClient: site.client));
      await store.load('p1');
      await store.connect(username: ' max ', password: 'geheim');
      expect(await cache.loadEduvidualLogin('p1'), (username: 'max', password: 'geheim'));
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        expect('${prefs.get(k)}', isNot(contains('geheim')));
      }

      site.valid = 'expired-on-server'; // Eduvidual dropped the token
      final restarted = EduvidualStore(cache: cache, clientFactory: () => EduvidualClient(httpClient: site.client));
      await restarted.load('p1');
      await restarted.refresh();

      expect(restarted.error, isNull);
      expect(restarted.needsReconnect, isFalse);
      expect(await cache.loadEduvidualToken('p1'), site.valid);
    });

    test('a changed password ends in "sign in again" and forgets the old one', () async {
      final site = _Site(valid: 'x');
      final cache = LocalCache();
      final store = EduvidualStore(cache: cache, clientFactory: () => EduvidualClient(httpClient: site.client));
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');

      site
        ..valid = 'expired-on-server'
        ..password = 'neu';
      final restarted = EduvidualStore(cache: cache, clientFactory: () => EduvidualClient(httpClient: site.client));
      await restarted.load('p1');
      await restarted.refresh();
      await Future<void>.delayed(Duration.zero);

      expect(restarted.needsReconnect, isTrue);
      expect(await cache.loadEduvidualLogin('p1'), isNull);
    });

    test('disconnect forgets the login', () async {
      final site = _Site(valid: 'x');
      final cache = LocalCache();
      final store = EduvidualStore(cache: cache, clientFactory: () => EduvidualClient(httpClient: site.client));
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.disconnect();
      expect(await cache.loadEduvidualLogin('p1'), isNull);
    });
  });
}
