// Entry point for the store and README screenshots only: the app filled
// with generated sample data. It is never shipped; Schulpult itself has no demo
// mode.
//
//   flutter build web -t tool/screenshots/main.dart -o build/screenshots
//
// Open the build with `?welcome` to show the first-start screen instead.
import 'package:material_ui/material_ui.dart';
import 'package:units/main.dart';
import 'package:units/state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = AppController();
  await controller.initialize();
  if (!Uri.base.queryParameters.containsKey('welcome')) {
    // ignore: invalid_use_of_visible_for_testing_member
    await controller.startDemo();
  }
  runApp(UnitsApp(controller: controller, autoInitialize: false));
}
