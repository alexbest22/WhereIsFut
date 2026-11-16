import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/config/emulator_config.dart';
import 'core/firebase/firebase_providers.dart';
import 'core/firebase/firebase_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await FirebaseServices.initialize(
    EmulatorConfig.fromEnvironment(),
  );
  runApp(
    ProviderScope(
      overrides: [firebaseServicesProvider.overrideWithValue(services)],
      child: const WhereIsFutApp(),
    ),
  );
}
