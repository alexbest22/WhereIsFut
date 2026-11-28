import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../groups/domain/group_repository.dart';
import '../data/reminder_platform.dart';
import '../domain/match_reminder.dart';
import '../domain/reminder_service.dart';

/// Lembretes locais só no app Android; na web e nos testes ficam ocultos.
final remindersSupportedProvider = Provider<bool>(
  (_) => remindersPlatformSupported,
);

/// `null` onde não há lembretes: quem chama não precisa saber a plataforma.
final reminderServiceProvider = Provider<ReminderService?>((ref) {
  if (!ref.watch(remindersSupportedProvider)) return null;
  return createReminderService(ref.watch(firebaseServicesProvider).firestore);
});

final reminderSettingsProvider = FutureProvider<ReminderSettings>(
  (ref) async =>
      await ref.watch(reminderServiceProvider)?.settings() ??
      const ReminderSettings(),
);

extension ReminderGroups on List<PeladaGroup> {
  List<ReminderGroup> get forReminders => [
    for (final group in this)
      ReminderGroup(id: group.id, name: group.name, timeZone: group.timeZone),
  ];
}

extension ReminderRefresh on WidgetRef {
  /// Refaz os lembretes depois de a pessoa mudar a inscrição ou votar.
  void resyncReminders() => read(reminderServiceProvider)?.resync();
}
