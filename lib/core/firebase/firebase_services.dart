import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

import '../config/cloud_config.dart';
import '../config/emulator_config.dart';

final class FirebaseServices {
  FirebaseServices._({
    required this.app,
    required this.auth,
    required this.firestore,
  });
  final FirebaseApp app;
  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  static Future<FirebaseServices> initialize(EmulatorConfig config) async {
    // Os SDKs compartilham a aplicação padrão; o ambiente é explícito no build.
    final app = CloudConfig.enabled
        ? await Firebase.initializeApp(options: CloudConfig.options)
        : await Firebase.initializeApp(
            name: '[DEFAULT]',
            demoProjectId: EmulatorConfig.projectId,
          );
    final expected = CloudConfig.enabled
        ? CloudConfig.projectId
        : EmulatorConfig.projectId;
    if (app.options.projectId != expected) {
      throw StateError('Projeto Firebase divergente do ambiente selecionado.');
    }
    final auth = FirebaseAuth.instanceFor(app: app);
    final firestore = FirebaseFirestore.instanceFor(app: app);
    firestore.settings = const Settings(persistenceEnabled: false);
    // Na web, o App Check só é ativado com a chave do reCAPTCHA configurada.
    if (CloudConfig.enabled && (!kIsWeb || CloudConfig.webAppCheckEnabled)) {
      await FirebaseAppCheck.instanceFor(app: app).activate(
        // O token de depuração da web aparece no console do navegador e
        // precisa ser cadastrado no Firebase antes de o enforcement valer.
        providerWeb: kIsWeb
            ? (kDebugMode
                  ? WebDebugProvider()
                  : ReCaptchaV3Provider(CloudConfig.webAppCheckSiteKey))
            : null,
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
      );
    }
    if (!CloudConfig.enabled) {
      await auth.useAuthEmulator(
        config.host,
        EmulatorConfig.authPort,
        automaticHostMapping: false,
      );
      firestore.useFirestoreEmulator(
        config.host,
        EmulatorConfig.firestorePort,
        automaticHostMapping: false,
      );
    }
    return FirebaseServices._(app: app, auth: auth, firestore: firestore);
  }
}
