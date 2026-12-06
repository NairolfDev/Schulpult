import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/auth/totp.dart';
import 'package:units/core/auth/untis_qr.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/features/auth/qr_login_sheet.dart';
import 'package:units/state/app_controller.dart';

import 'support/harness.dart';

/// RFC 6238 SHA1 test key "12345678901234567890" in Base32.
const _rfcSecret = 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ';
const _secret = 'JBSWY3DPEHPK3PXP';

DateTime _t(int seconds) => DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);

http.Response _json(Object body, {Map<String, String>? headers}) =>
    http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json', ...?headers});

/// A WebUntis that answers the app login (getUserData2017) and the JWT.
MockClient _server({required List<http.Request> requests, Object? error, String elemType = 'STUDENT'}) {
  var logins = 0;
  return MockClient((request) async {
    requests.add(request);
    if (request.url.path == '/WebUntis/jsonrpc_intern.do') {
      logins++;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (error != null) return _json({'jsonrpc': '2.0', 'id': body['id'], 'error': error});
      return _json(
        {
          'jsonrpc': '2.0',
          'id': body['id'],
          'result': {
            'userData': {'elemType': elemType, 'elemId': 4711, 'displayName': 'Max Muster'},
          },
        },
        headers: {'set-cookie': 'JSESSIONID=otp-session-$logins; Path=/; HttpOnly'},
      );
    }
    if (request.url.path == '/WebUntis/api/token/new') return http.Response('jwt-$logins', 200);
    if (request.url.path == '/WebUntis/jsonrpc.do') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['method'] == 'getTimetable' && request.headers['Cookie']!.contains('otp-session-1')) {
        return _json({'jsonrpc': '2.0', 'id': body['id'], 'error': {'code': -8520, 'message': 'not authenticated'}});
      }
      return _json({'jsonrpc': '2.0', 'id': body['id'], 'result': <Object>[]});
    }
    return http.Response('Not found', 404);
  });
}

void main() {
  group('TOTP (RFC 6238)', () {
    test('matches the SHA1 test vectors', () {
      final key = utf8.encode('12345678901234567890');
      expect(Totp.codeFromKey(key, _t(59), digits: 8), '94287082');
      expect(Totp.codeFromKey(key, _t(1111111109), digits: 8), '07081804');
      expect(Totp.codeFromKey(key, _t(1234567890), digits: 8), '89005924');
      expect(Totp.codeFromKey(key, _t(2000000000), digits: 8), '69279037');
      expect(Totp.code(_rfcSecret, _t(59)), '287082');
      expect(Totp.code(_rfcSecret, _t(1111111109)), '081804');
      expect(Totp.code(_rfcSecret, _t(1234567890)), '005924');
    });

    test('decodes Base32 and rejects other characters', () {
      expect(utf8.decode(Totp.base32Decode('MZXW6YTBOI======')), 'foobar');
      expect(utf8.decode(Totp.base32Decode('mzxw 6ytb-oi')), 'foobar');
      expect(() => Totp.base32Decode('MZXW1'), throwsFormatException);
      expect(Totp.isValidSecret(_secret), isTrue);
      expect(Totp.isValidSecret('ABC'), isFalse);
    });

    test('the code changes every 30 seconds', () {
      expect(Totp.code(_secret, _t(60)), Totp.code(_secret, _t(89)));
      expect(Totp.code(_secret, _t(60)), isNot(Totp.code(_secret, _t(90))));
    });
  });

  group('QR code', () {
    test('reads the setschool link', () {
      final data = UntisQrData.parse('untis://setschool?url=mese.webuntis.com&school=htl-demo&user=max.muster&key=$_secret&schoolNumber=123')!;
      expect(data.server, 'mese.webuntis.com');
      expect(data.school, 'htl-demo');
      expect(data.username, 'max.muster');
      expect(data.secret, _secret);
    });

    test('accepts a full URL, other case, spaces in the key and surrounding text', () {
      final data = UntisQrData.parse(
        'Mein Code: UNTIS://setschool?URL=https://mese.webuntis.com/WebUntis&school=HTL%20Demo&user=Max&key=jbsw y3dp ehpk 3pxp danke',
      );
      // Spaces end the link in plain text, so the key is cut off there.
      expect(data, isNull);
      final clean = UntisQrData.parse(
        'Mein Code: UNTIS://setschool?URL=https://mese.webuntis.com/WebUntis&school=HTL%20Demo&user=Max&key=jbswy3dpehpk3pxp danke',
      )!;
      expect(clean.server, 'mese.webuntis.com');
      expect(clean.school, 'HTL Demo');
      expect(clean.secret, _secret);
    });

    test('rejects incomplete or foreign codes', () {
      expect(UntisQrData.parse('untis://setschool?url=a.webuntis.com&school=x&key=$_secret'), isNull);
      expect(UntisQrData.parse('untis://setschool?url=a.webuntis.com&school=x&user=y&key=NOT-BASE32!'), isNull);
      expect(UntisQrData.parse('https://example.com/?key=$_secret'), isNull);
      expect(UntisQrData.parse(''), isNull);
    });
  });

  group('login with the app secret', () {
    test('sends a fresh one-time code and reads the session', () async {
      final requests = <http.Request>[];
      final client = WebUntisClient(httpClient: _server(requests: requests));
      final now = DateTime.utc(2026, 12, 6, 7, 30);
      final session = await client.loginWithSecret(
        server: 'https://mese.webuntis.com/',
        school: 'htl-demo',
        username: 'max.muster',
        secret: _secret,
        now: now,
      );
      final login = requests.first;
      expect(login.url.host, 'mese.webuntis.com');
      expect(login.url.queryParameters, {'m': 'getUserData2017', 'school': 'htl-demo', 'v': 'i2.2'});
      final auth = ((jsonDecode(login.body) as Map)['params'] as List).first['auth'] as Map;
      expect(auth['user'], 'max.muster');
      expect(auth['clientTime'], now.millisecondsSinceEpoch);
      expect(auth['otp'], int.parse(Totp.code(_secret, now)));

      expect(session.sessionId, 'otp-session-1');
      expect(session.personId, 4711);
      expect(session.personType, 5);
      expect(session.jwtToken, 'jwt-1');
    });

    test('maps teacher accounts and reports WebUntis errors', () async {
      final teacher = await WebUntisClient(httpClient: _server(requests: [], elemType: 'TEACHER'))
          .loginWithSecret(server: 'a.webuntis.com', school: 's', username: 'u', secret: _secret);
      expect(teacher.personType, 2);

      final failing = WebUntisClient(httpClient: _server(requests: [], error: {'code': -8504, 'message': 'bad otp'}));
      await expectLater(
        failing.loginWithSecret(server: 'a.webuntis.com', school: 's', username: 'u', secret: _secret),
        throwsA(isA<UntisAuthException>().having((e) => e.message, 'message', 'bad otp')),
      );
      await expectLater(
        WebUntisClient(httpClient: _server(requests: [])).loginWithSecret(server: 'a', school: 's', username: 'u', secret: '!!'),
        throwsA(isA<UntisAuthException>()),
      );
    });

    test('an expired session logs in again with a new code', () async {
      final requests = <http.Request>[];
      final client = WebUntisClient(httpClient: _server(requests: requests));
      await client.loginWithCredentials(const SavedCredentials(
        server: 'mese.webuntis.com',
        school: 'htl-demo',
        username: 'max.muster',
        password: '',
        otpSecret: _secret,
      ));
      final lessons = await client.getTimetable(
        elementId: 4711,
        elementType: 5,
        start: DateTime(2026, 12, 7),
        end: DateTime(2026, 12, 11),
      );
      expect(lessons, isEmpty);
      expect(requests.where((r) => r.url.path == '/WebUntis/jsonrpc_intern.do'), hasLength(2));
      expect(client.session!.sessionId, 'otp-session-2');
      // The password login was never used.
      expect(requests.any((r) => r.body.contains('"authenticate"')), isFalse);
    });

    test('credentials keep the secret and leave it out when unused', () {
      const withSecret = SavedCredentials(server: 's', school: 'x', username: 'u', password: '', otpSecret: _secret);
      final restored = SavedCredentials.fromJson(jsonDecode(jsonEncode(withSecret.toJson())) as Map<String, dynamic>);
      expect(restored.otpSecret, _secret);
      expect(restored.usesSecret, isTrue);
      const plain = SavedCredentials(server: 's', school: 'x', username: 'u', password: 'p');
      expect(plain.toJson().containsKey('otpSecret'), isFalse);
      expect(SavedCredentials.fromJson(plain.toJson()).usesSecret, isFalse);
    });

    test('the controller signs in by QR code and stores the secret, not a password', () async {
      seedStorage();
      final requests = <http.Request>[];
      final controller = controllerWith(
        () => WebUntisClient(httpClient: _server(requests: requests)),
        now: DateTime(2026, 12, 6, 7, 30),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      final ok = await controller.login(
        server: 'mese.webuntis.com',
        school: 'htl-demo',
        username: 'max.muster',
        password: '',
        otpSecret: _secret,
      );
      expect(ok, isTrue);
      // The first sync runs in the background; let it finish before dispose.
      await controller.refreshAll();
      final creds = await LocalCache().loadCredentials(controller.activeProfile!.id);
      expect(creds!.otpSecret, _secret);
      expect(creds.password, isEmpty);
      expect(controller.activeProfile!.username, 'max.muster');

      // Next app start: signs in again with the secret, no login screen.
      final restarted = controllerWith(
        () => WebUntisClient(httpClient: _server(requests: requests)),
        now: DateTime(2026, 12, 6, 7, 45),
      );
      addTearDown(restarted.dispose);
      await restarted.initialize();
      expect(restarted.phase, AppPhase.ready);
      expect(restarted.activeProfile!.username, 'max.muster');
      await restarted.refreshAll();
    });
  });

  testWidgets('the sheet reads a pasted link and shows who signs in', (tester) async {
    final controller = await tester.runAsync(() => demoController(mondayMorning));
    addTearDown(controller!.dispose);
    final ticker = NowTicker(clock: () => mondayMorning);
    addTearDown(ticker.dispose);
    await tester.pumpWidget(screenApp(
      controller,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(onPressed: () => showQrLogin(context, camera: false), child: const Text('open')),
          ),
        ),
      ),
      ticker: ticker,
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Anmelden mit QR-Code'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'hallo');
    await tester.pump();
    expect(find.text('Das ist kein gültiger WebUntis-Zugangscode.'), findsOneWidget);

    await tester.enterText(
      find.byType(TextField),
      'untis://setschool?url=mese.webuntis.com&school=htl-demo&user=max.muster&key=$_secret',
    );
    await tester.pump();
    expect(find.text('max.muster bei htl-demo'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
  });
}
