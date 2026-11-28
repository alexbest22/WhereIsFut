import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';

/// Endereços universais: no Android abrem o aplicativo instalado e, sem ele,
/// a página no navegador; na web e no Safari do iPhone, a página. O espaço
/// vai como `%20`, aceito pelos dois serviços.
Uri googleMapsUrl(String location) => Uri.parse(
  'https://www.google.com/maps/search/?api=1'
  '&query=${Uri.encodeComponent(location.trim())}',
);

Uri wazeUrl(String location) => Uri.parse(
  'https://waze.com/ul?q=${Uri.encodeComponent(location.trim())}'
  '&navigate=yes',
);

enum _LocationAction { googleMaps, waze, copy }

/// Local da pelada tocável: abre o endereço no Google Maps ou no Waze, ou o
/// copia para a área de transferência.
class GroupLocationTile extends StatelessWidget {
  const GroupLocationTile({super.key, required this.location});
  final String location;

  /// Substitui a abertura do aplicativo externo nos testes.
  @visibleForTesting
  static Future<bool> Function(Uri url) launcher = _launchExternal;

  static Future<bool> _launchExternal(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  Future<void> _copy(ScaffoldMessengerState? messenger) async {
    await Clipboard.setData(ClipboardData(text: location.trim()));
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Endereço copiado.')));
  }

  Future<void> _choose(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final action = await showModalBottomSheet<_LocationAction>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) => SingleChildScrollView(
        key: const Key('group-location-sheet'),
        padding: const EdgeInsets.only(bottom: 16),
        // Ícones das opções alinhados ao endereço, a 24 do canto.
        child: ListTileTheme(
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  location,
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              ListTile(
                key: const Key('group-location-google-maps'),
                leading: const Icon(Icons.map_outlined),
                title: const Text('Abrir no Google Maps'),
                onTap: () =>
                    Navigator.pop(sheetContext, _LocationAction.googleMaps),
              ),
              ListTile(
                key: const Key('group-location-waze'),
                leading: const Icon(Icons.navigation_outlined),
                title: const Text('Abrir no Waze'),
                onTap: () => Navigator.pop(sheetContext, _LocationAction.waze),
              ),
              ListTile(
                key: const Key('group-location-copy'),
                leading: const Icon(Icons.copy_outlined),
                title: const Text('Copiar endereço'),
                onTap: () => Navigator.pop(sheetContext, _LocationAction.copy),
              ),
            ],
          ),
        ),
      ),
    );
    if (action == null) return;
    if (action == _LocationAction.copy) return _copy(messenger);
    final app = action == _LocationAction.waze ? 'o Waze' : 'o Google Maps';
    var opened = false;
    try {
      opened = await launcher(
        action == _LocationAction.waze
            ? wazeUrl(location)
            : googleMapsUrl(location),
      );
    } catch (_) {
      // Sem navegador ou sem o plugin: cai no aviso com a opção de copiar.
      opened = false;
    }
    if (opened || messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Não foi possível abrir $app. Copie o endereço.'),
          action: SnackBarAction(
            label: 'Copiar',
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: location.trim())),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      child: InkWell(
        key: const Key('group-location-open'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _choose(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.place_outlined, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(location, style: text.bodyLarge),
                    const SizedBox(height: 2),
                    Text(
                      'Abrir no mapa',
                      style: text.bodySmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
