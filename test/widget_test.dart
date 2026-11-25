import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/main.dart';
import 'package:units/state/app_controller.dart';

void main() {
  testWidgets('UnitsApp boots to LoginScreen when unauthenticated', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});

    final client = WebUntisClient(
      httpClient: MockClient((_) async => http.Response('Unauthorized', 401)),
    );
    final controller = AppController(client: client, cache: LocalCache());
    addTearDown(controller.dispose);

    await tester.pumpWidget(UnitsApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Units'), findsOneWidget);
    expect(find.text('HTBLA Grieskirchen'), findsOneWidget);
    expect(find.text('Anmelden'), findsOneWidget);
  });
}
