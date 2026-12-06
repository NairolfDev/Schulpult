import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'src/payload_store.dart';
import 'src/theme.dart';
import 'src/wear_home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final store = PayloadStore();
  runApp(UnitsWearApp(store: store));
  await store.start();
}

class UnitsWearApp extends StatelessWidget {
  const UnitsWearApp({super.key, required this.store});

  final PayloadStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Schulpult',
      debugShowCheckedModeBanner: false,
      theme: wearTheme(),
      home: WearHome(store: store),
    );
  }
}
