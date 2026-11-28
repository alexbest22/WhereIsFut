import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/match_reminder.dart';
import '../domain/reminder_service.dart';

/// Preferências dos lembretes num arquivo do próprio aparelho; não vão para
/// o Firestore nem para outra conta.
final class FileReminderSettingsStore implements ReminderSettingsStore {
  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/lembretes.json');

  @override
  Future<ReminderSettings> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return const ReminderSettings();
      return ReminderSettings.fromJson(
        jsonDecode(await file.readAsString()) as Map<String, dynamic>,
      );
    } catch (_) {
      // Arquivo ilegível: volta ao padrão (desligado), sem travar o app.
      return const ReminderSettings();
    }
  }

  @override
  Future<void> write(ReminderSettings settings) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(settings.toJson()), flush: true);
  }
}
