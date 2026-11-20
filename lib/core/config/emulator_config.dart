import 'package:flutter/foundation.dart';

final class EmulatorConfig {
  EmulatorConfig({required this.host}) {
    if (!const {'10.0.2.2', '127.0.0.1', 'localhost'}.contains(host)) {
      throw ArgumentError.value(host, 'host', 'Use um host de emulador local.');
    }
    if (!projectId.startsWith('demo-') ||
        authPort < 1 ||
        authPort > 65535 ||
        firestorePort < 1 ||
        firestorePort > 65535 ||
        authPort == firestorePort) {
      throw ArgumentError('Use um projeto demo e portas locais distintas.');
    }
  }

  factory EmulatorConfig.fromEnvironment() {
    const host = String.fromEnvironment('FIREBASE_EMULATOR_HOST');
    return EmulatorConfig(host: host.isEmpty ? defaultHost(web: kIsWeb) : host);
  }

  // O AVD acessa o computador por 10.0.2.2; o navegador roda no próprio host.
  static String defaultHost({required bool web}) =>
      web ? '127.0.0.1' : '10.0.2.2';

  static const projectId = String.fromEnvironment(
    'FIREBASE_EMULATOR_PROJECT_ID',
    defaultValue: 'demo-whereisfut',
  );
  static const authPort = int.fromEnvironment(
    'FIREBASE_AUTH_EMULATOR_PORT',
    defaultValue: 9099,
  );
  static const firestorePort = int.fromEnvironment(
    'FIREBASE_FIRESTORE_EMULATOR_PORT',
    defaultValue: 8080,
  );

  final String host;
}
