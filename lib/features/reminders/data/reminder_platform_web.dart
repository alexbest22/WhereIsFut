import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/reminder_service.dart';

bool get remindersPlatformSupported => false;

ReminderService createReminderService(FirebaseFirestore firestore) =>
    throw UnsupportedError('Lembretes locais só existem no app Android.');
