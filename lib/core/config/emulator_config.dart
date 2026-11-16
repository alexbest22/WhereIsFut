final class EmulatorConfig {
  EmulatorConfig({required this.host}) {
    if (!const {'10.0.2.2', '127.0.0.1', 'localhost'}.contains(host)) {
      throw ArgumentError.value(host, 'host', 'Use um host de emulador local.');
    }
  }

  factory EmulatorConfig.fromEnvironment() => EmulatorConfig(
    host: const String.fromEnvironment(
      'FIREBASE_EMULATOR_HOST',
      defaultValue: '10.0.2.2',
    ),
  );

  static const projectId = 'demo-whereisfut';
  static const functionsRegion = 'us-central1';
  static const authPort = 9099;
  static const firestorePort = 8080;
  static const functionsPort = 5001;

  final String host;
}
