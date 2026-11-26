import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/player_card_widget.dart';
import '../../cards/domain/player_attributes.dart';

/// Escolha feita na prévia da foto na carta.
enum CardPhotoChoice { use, pickAnother }

/// Mostra como a foto recém-recortada ficará na carta, antes de salvar o
/// perfil. Fechar a folha mantém a foto anterior.
class CardPhotoPreviewSheet extends StatelessWidget {
  const CardPhotoPreviewSheet({
    super.key,
    required this.uid,
    required this.name,
    required this.position,
    required this.attributes,
    required this.photo,
  });
  final String uid, name, position;
  final PlayerAttributes attributes;
  final Uint8List photo;

  static Future<CardPhotoChoice?> show(
    BuildContext context, {
    required String uid,
    required String name,
    required String position,
    required PlayerAttributes attributes,
    required Uint8List photo,
  }) => showModalBottomSheet<CardPhotoChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => CardPhotoPreviewSheet(
      uid: uid,
      name: name,
      position: position,
      attributes: attributes,
      photo: photo,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final size = MediaQuery.sizeOf(context);
    // A carta ocupa até 40% da altura disponível, para os botões
    // continuarem visíveis com texto ampliado.
    final cardWidth = math.min(200.0, size.height * .4 / 1.48);
    return SingleChildScrollView(
      key: const Key('card-photo-preview'),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Assim ficará sua carta',
            textAlign: TextAlign.center,
            style: text.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            'Confira o enquadramento da foto antes de salvar o perfil.',
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: PlayerCardWidget(
              uid: uid,
              name: name,
              position: position,
              attributes: attributes,
              photo: photo,
              width: cardWidth,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('card-photo-use'),
            onPressed: () => Navigator.pop(context, CardPhotoChoice.use),
            child: const Text('Usar esta foto'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const Key('card-photo-another'),
            onPressed: () =>
                Navigator.pop(context, CardPhotoChoice.pickAnother),
            child: const Text('Escolher outra'),
          ),
          TextButton(
            key: const Key('card-photo-cancel'),
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }
}
