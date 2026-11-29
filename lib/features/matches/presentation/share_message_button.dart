import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../groups/presentation/invite_share.dart';

/// Botão que oferece enviar um texto pronto (WhatsApp ou outro app) ou
/// copiá-lo. O texto é montado só no toque, com os dados mais recentes.
class ShareMessageButton extends ConsumerWidget {
  const ShareMessageButton({
    super.key,
    required this.label,
    required this.subject,
    required this.message,
    this.icon = Icons.share_outlined,
  });
  final String label, subject;
  final String Function() message;
  final IconData icon;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final text = message();
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('share-message-send'),
              leading: const Icon(Icons.send_outlined),
              title: const Text('Enviar pelo WhatsApp ou outro app'),
              onTap: () => Navigator.pop(sheet, 'send'),
            ),
            ListTile(
              key: const Key('share-message-copy'),
              leading: const Icon(Icons.copy_outlined),
              title: const Text('Copiar texto'),
              subtitle: const Text('Para colar no grupo da pelada.'),
              onTap: () => Navigator.pop(sheet, 'copy'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (action == 'copy') {
        await Clipboard.setData(ClipboardData(text: text));
        messenger.showSnackBar(
          const SnackBar(content: Text('Texto copiado. É só colar no grupo.')),
        );
      } else {
        await ref.read(inviteSharerProvider).share(text, subject: subject);
      }
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(error))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton.icon(
    onPressed: () => _open(context, ref),
    icon: Icon(icon),
    label: Text(label),
  );
}
