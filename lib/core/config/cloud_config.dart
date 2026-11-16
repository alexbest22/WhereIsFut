import 'package:firebase_core/firebase_core.dart';

final class CloudConfig {
  static const enabled = !bool.fromEnvironment(
    'FIREBASE_USE_EMULATORS',
    defaultValue: true,
  );
  static const projectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: 'where-is-fut',
  );
  static FirebaseOptions get options {
    const key = String.fromEnvironment('FIREBASE_API_KEY'),
        appId = String.fromEnvironment('FIREBASE_APP_ID'),
        sender = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
    if (projectId != 'where-is-fut' ||
        key.isEmpty ||
        appId.isEmpty ||
        sender.isEmpty) {
      throw StateError(
        'Configure config/firebase.online.json antes de usar o Firebase online.',
      );
    }
    return const FirebaseOptions(
      apiKey: key,
      appId: appId,
      messagingSenderId: sender,
      projectId: projectId,
    );
  }
}
