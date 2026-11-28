import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Página pública da política, servida pelo Firebase Hosting a partir de
/// `web/privacidade.html`.
const privacyPolicyUrl = 'https://where-is-fut.web.app/privacidade.html';

/// Abre a política de privacidade no navegador. Se nenhum navegador abrir,
/// mostra o endereço para a pessoa copiar.
class PrivacyPolicyLink extends StatelessWidget {
  const PrivacyPolicyLink({super.key, this.label = 'Política de privacidade'});
  final String label;

  /// Substitui a abertura do navegador nos testes.
  @visibleForTesting
  static Future<bool> Function(Uri url) launcher = _launchExternal;

  static Future<bool> _launchExternal(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var opened = false;
    try {
      opened = await launcher(Uri.parse(privacyPolicyUrl));
    } catch (_) {
      // Sem navegador ou sem o plugin: cai no aviso com o endereço.
      opened = false;
    }
    if (opened || messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: const Text(
          'Não foi possível abrir o navegador. Acesse $privacyPolicyUrl',
        ),
        action: SnackBarAction(
          label: 'Copiar',
          onPressed: () =>
              Clipboard.setData(const ClipboardData(text: privacyPolicyUrl)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      key: const Key('privacy-policy-link'),
      onPressed: () => _open(context),
      icon: const Icon(Icons.privacy_tip_outlined),
      label: Text(label),
    );
  }
}
