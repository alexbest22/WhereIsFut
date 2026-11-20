import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

final class CloudConfig {
  static const enabled = !bool.fromEnvironment(
    'FIREBASE_USE_EMULATORS',
    defaultValue: true,
  );
  static const projectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: 'where-is-fut',
  );
  // Chave pública do reCAPTCHA v3 usada pelo App Check somente na web.
  // É opcional enquanto o enforcement do App Check estiver desligado; antes
  // de exigi-lo no Firestore/Authentication, a web precisa desta chave.
  static const webAppCheckSiteKey = String.fromEnvironment(
    'FIREBASE_APPCHECK_WEB_SITE_KEY',
  );
  static bool get webAppCheckEnabled => webAppCheckSiteKey.isNotEmpty;
  static String get _file =>
      kIsWeb ? 'config/firebase.web.json' : 'config/firebase.online.json';

  // O Firebase gera um appId por plataforma; o da web contém ":web:".
  static bool appIdMatchesPlatform(String appId, {required bool web}) =>
      appId.contains(':web:') == web;

  static FirebaseOptions get options {
    const key = String.fromEnvironment('FIREBASE_API_KEY'),
        appId = String.fromEnvironment('FIREBASE_APP_ID'),
        sender = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
    if (projectId != 'where-is-fut' ||
        key.isEmpty ||
        appId.isEmpty ||
        sender.isEmpty ||
        !appIdMatchesPlatform(appId, web: kIsWeb)) {
      throw StateError('Configure $_file antes de usar o Firebase online.');
    }
    return const FirebaseOptions(
      apiKey: key,
      appId: appId,
      messagingSenderId: sender,
      projectId: projectId,
      authDomain: kIsWeb ? '$projectId.firebaseapp.com' : null,
    );
  }
}
