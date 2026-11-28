import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/reminder_service.dart';
import 'file_reminder_settings_store.dart';
import 'firebase_reminder_source.dart';
import 'local_reminder_scheduler.dart';

/// Falso também nos testes (rodam no Windows), que não têm o plugin nativo.
bool get remindersPlatformSupported => Platform.isAndroid;

ReminderService createReminderService(FirebaseFirestore firestore) =>
    ReminderService(
      scheduler: LocalReminderScheduler(),
      store: FileReminderSettingsStore(),
      source: FirebaseReminderSource(firestore),
    );
