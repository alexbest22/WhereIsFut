import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:where_is_fut/core/config/cloud_config.dart';
import 'package:where_is_fut/core/config/emulator_config.dart';

Future<void> verifyEmailInEmulator(
  FirebaseAuth auth, {
  bool send = true,
  bool refresh = true,
}) async {
  if (CloudConfig.enabled ||
      auth.app.options.projectId != EmulatorConfig.projectId) {
    throw StateError('Este helper aceita somente o Authentication Emulator.');
  }
  final user = auth.currentUser!;
  if (send) await user.sendEmailVerification();
  final config = EmulatorConfig.fromEnvironment();
  final client = HttpClient();
  try {
    final request = await client.getUrl(
      Uri.http(
        '${config.host}:${EmulatorConfig.authPort}',
        '/emulator/v1/projects/${EmulatorConfig.projectId}/oobCodes',
      ),
    );
    final response = await request.close();
    if (response.statusCode != 200) {
      throw StateError('Não foi possível ler o e-mail fictício.');
    }
    final data = jsonDecode(
      await utf8.decoder.bind(response).join(),
    ) as Map<String, dynamic>;
    final codes = (data['oobCodes'] as List).cast<Map<String, dynamic>>();
    final code = codes.lastWhere(
      (c) => c['email'] == user.email && c['requestType'] == 'VERIFY_EMAIL',
    );
    await auth.applyActionCode(code['oobCode'] as String);
    if (refresh) {
      await user.reload();
      await auth.currentUser!.getIdToken(true);
    }
  } finally {
    client.close(force: true);
  }
}

Future<void> resetPasswordInEmulator(
  FirebaseAuth auth, {
  required String email,
  required String newPassword,
}) async {
  if (CloudConfig.enabled ||
      auth.app.options.projectId != EmulatorConfig.projectId) {
    throw StateError('Este helper aceita somente o Authentication Emulator.');
  }
  final config = EmulatorConfig.fromEnvironment();
  final client = HttpClient();
  try {
    final request = await client.getUrl(
      Uri.http(
        '${config.host}:${EmulatorConfig.authPort}',
        '/emulator/v1/projects/${EmulatorConfig.projectId}/oobCodes',
      ),
    );
    final response = await request.close();
    if (response.statusCode != 200) {
      throw StateError('Não foi possível ler o código de redefinição fictício.');
    }
    final data = jsonDecode(
      await utf8.decoder.bind(response).join(),
    ) as Map<String, dynamic>;
    final codes = (data['oobCodes'] as List).cast<Map<String, dynamic>>();
    final normalized = email.trim().toLowerCase();
    final code = codes.lastWhere(
      (c) =>
          (c['email'] as String?)?.toLowerCase() == normalized &&
          c['requestType'] == 'PASSWORD_RESET',
    );
    await auth.confirmPasswordReset(
      code: code['oobCode'] as String,
      newPassword: newPassword,
    );
  } finally {
    client.close(force: true);
  }
}
