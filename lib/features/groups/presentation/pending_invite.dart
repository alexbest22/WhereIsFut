import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/distribution_config.dart';
import '../../../core/theme/app_colors.dart';
import '../data/invite_link_platform.dart';
import '../domain/invite_code.dart';
import '../domain/invite_link.dart';

final inviteLinkSourceProvider = Provider<InviteLinkSource>(
  (_) => createInviteLinkSource(),
);

final pendingInviteStoreProvider = Provider<PendingInviteStore>(
  (_) => createPendingInviteStore(),
);

/// Convite recebido por link e ainda não aberto. O [SessionGate] o mantém
/// vivo desde a abertura do app; a tela inicial o abre quando a pessoa já
/// tem conta confirmada e perfil.
final pendingInviteProvider =
    NotifierProvider<PendingInviteNotifier, InviteInput?>(
      PendingInviteNotifier.new,
    );

final class PendingInviteNotifier extends Notifier<InviteInput?> {
  late PendingInviteStore _store;

  /// Um link recebido ou um convite já aberto valem mais que o registro
  /// guardado, que pode terminar de ler depois deles.
  bool _settled = false;

  @override
  InviteInput? build() {
    _store = ref.watch(pendingInviteStoreProvider);
    final subscription = ref
        .watch(inviteLinkSourceProvider)
        .links
        .listen(_received, onError: (Object _) {});
    ref.onDispose(subscription.cancel);
    unawaited(_restore());
    return null;
  }

  Future<void> _restore() async {
    final code = await _store.read();
    if (!ref.mounted || _settled || code == null) return;
    state = InviteInput.parse(code);
  }

  void _received(Uri uri) {
    final invite = inviteFromLink(uri);
    if (invite == null) return;
    _settled = true;
    state = invite;
    unawaited(_store.write(invite.value));
  }

  /// Entrega o convite para abrir a tela e o apaga do aparelho: voltar sem
  /// entrar não o reabre.
  InviteInput? take() {
    final invite = state;
    _settled = true;
    if (invite == null) return null;
    state = null;
    unawaited(_store.clear());
    return invite;
  }
}

/// Aviso de convite guardado, nas telas antes do grupo (boas-vindas e
/// confirmação do e-mail). Some quando não há convite.
class PendingInviteNotice extends ConsumerWidget {
  const PendingInviteNotice({
    super.key,
    required this.message,
    this.margin = const EdgeInsets.only(bottom: 16),
  });
  final String message;

  /// Espaço em volta do aviso, que some junto com ele.
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invite = ref.watch(pendingInviteProvider);
    if (invite == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Card(
      key: const Key('pending-invite'),
      margin: margin,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.group_add_outlined, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    // Hífens não separáveis mantêm o código numa linha só.
                    'Convite ${invite.display.replaceAll('-', '‑')}',
                    key: const Key('pending-invite-code'),
                    style: text.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(message, style: const TextStyle(color: AppColors.muted)),
            if (showsAppDownload) ...[
              const SizedBox(height: 8),
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppDownloadButton(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// O botão de baixar o app só aparece no site aberto num Android: no
/// iPhone o instalador não serve, e no app ele já está instalado.
bool get showsAppDownload =>
    kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android &&
    DistributionConfig.downloadUrl.isNotEmpty;

/// Abre a página da versão mais recente no GitHub, com o APK assinado.
class AppDownloadButton extends StatelessWidget {
  const AppDownloadButton({super.key});

  /// Substitui a abertura do navegador nos testes.
  @visibleForTesting
  static Future<bool> Function(Uri url) launcher = _launchExternal;

  static Future<bool> _launchExternal(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var opened = false;
    try {
      opened = await launcher(Uri.parse(DistributionConfig.downloadUrl));
    } catch (_) {
      opened = false;
    }
    if (opened || messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: const Text(
          'Não foi possível abrir o navegador. Acesse '
          '${DistributionConfig.downloadUrl}',
        ),
        action: SnackBarAction(
          label: 'Copiar',
          onPressed: () => Clipboard.setData(
            const ClipboardData(text: DistributionConfig.downloadUrl),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: const Key('app-download'),
    onPressed: () => _open(context),
    icon: const Icon(Icons.android),
    label: const Text('Baixar o app Android'),
  );
}
