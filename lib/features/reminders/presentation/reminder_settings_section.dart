import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/match_reminder.dart';
import 'reminder_providers.dart';

const _deniedMessage =
    'Sem permissão para notificações. Libere em Configurações do Android > '
    'Apps > WhereIsFut > Notificações.';

/// Ativa os lembretes e avisa quando a permissão for negada.
Future<void> applyReminderSettings(
  BuildContext context,
  WidgetRef ref,
  ReminderSettings next,
) async {
  final service = ref.read(reminderServiceProvider);
  if (service == null) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final granted = await service.update(next);
  ref.invalidate(reminderSettingsProvider);
  if (!granted) {
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(_deniedMessage)));
  }
}

/// Convite na tela inicial, até a pessoa ativar ou dispensar.
class ReminderInviteCard extends ConsumerWidget {
  const ReminderInviteCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(reminderSettingsProvider).asData?.value;
    if (!ref.watch(remindersSupportedProvider) ||
        settings == null ||
        settings.invited ||
        settings.any) {
      return const SizedBox.shrink();
    }
    final text = Theme.of(context).textTheme;
    return Card(
      key: const Key('reminders-invite'),
      // Mesma largura dos cartões de grupo, com o espaço deles abaixo.
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.notifications_active_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Lembretes das peladas', style: text.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Um aviso no dia anterior, se você ainda não confirmou '
              'presença, e meia hora antes de fechar a votação do craque.',
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  key: const Key('reminders-invite-dismiss'),
                  onPressed: () => applyReminderSettings(
                    context,
                    ref,
                    settings.copyWith(invited: true),
                  ),
                  child: const Text('Agora não'),
                ),
                FilledButton.tonal(
                  key: const Key('reminders-invite-enable'),
                  onPressed: () => applyReminderSettings(
                    context,
                    ref,
                    settings.copyWith(attendance: true, mvp: true),
                  ),
                  child: const Text('Ativar lembretes'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Liga e desliga cada tipo de lembrete em "Meu perfil".
class ReminderSettingsSection extends ConsumerWidget {
  const ReminderSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(remindersSupportedProvider)) return const SizedBox.shrink();
    final settings = ref.watch(reminderSettingsProvider).asData?.value;
    return Column(
      key: const Key('reminders-settings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Lembretes no celular',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text(
          'Ficam só neste aparelho e não precisam de internet para tocar.',
        ),
        SwitchListTile(
          key: const Key('reminders-attendance'),
          contentPadding: EdgeInsets.zero,
          value: settings?.attendance ?? false,
          onChanged: settings == null
              ? null
              : (value) => applyReminderSettings(
                  context,
                  ref,
                  settings.copyWith(attendance: value),
                ),
          title: const Text('Confirmar presença'),
          subtitle: const Text(
            'Um dia antes da pelada, se você ainda não está na lista.',
          ),
        ),
        SwitchListTile(
          key: const Key('reminders-mvp'),
          contentPadding: EdgeInsets.zero,
          value: settings?.mvp ?? false,
          onChanged: settings == null
              ? null
              : (value) => applyReminderSettings(
                  context,
                  ref,
                  settings.copyWith(mvp: value),
                ),
          title: const Text('Votação do craque'),
          subtitle: const Text(
            'Meia hora antes de a votação fechar, se você ainda não votou.',
          ),
        ),
      ],
    );
  }
}
