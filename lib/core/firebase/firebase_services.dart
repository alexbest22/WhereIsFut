import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../config/emulator_config.dart';

final class FirebaseServices {
  FirebaseServices._({
    required this.app,
    required this.auth,
    required this.firestore,
    required this.functions,
  });

  final FirebaseApp app;
  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  final FirebaseFunctions functions;

  static Future<FirebaseServices> initialize(EmulatorConfig config) async {
    // Firestore também resolve a instância padrão ao criar seu delegate.
    final app = await Firebase.initializeApp(
      name: '[DEFAULT]',
      demoProjectId: EmulatorConfig.projectId,
    );
    if (app.options.projectId != EmulatorConfig.projectId) {
      throw StateError(
        'Esta base aceita somente o projeto Firebase demonstrativo.',
      );
    }
    final auth = FirebaseAuth.instanceFor(app: app);
    await auth.useAuthEmulator(
      config.host,
      EmulatorConfig.authPort,
      automaticHostMapping: false,
    );
    final firestore = FirebaseFirestore.instanceFor(app: app);
    firestore.settings = const Settings(persistenceEnabled: false);
    firestore.useFirestoreEmulator(
      config.host,
      EmulatorConfig.firestorePort,
      automaticHostMapping: false,
    );
    final functions = FirebaseFunctions.instanceFor(
      app: app,
      region: EmulatorConfig.functionsRegion,
    );
    functions.useFunctionsEmulator(
      config.host,
      EmulatorConfig.functionsPort,
      automaticHostMapping: false,
    );
    return FirebaseServices._(
      app: app,
      auth: auth,
      firestore: firestore,
      functions: functions,
    );
  }
}
