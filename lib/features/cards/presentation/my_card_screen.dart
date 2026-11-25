import '../domain/player_career.dart';

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/widgets/player_card_hero.dart';
import '../../../core/widgets/player_card_widget.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/profile_screen.dart';
import '../../statistics/presentation/statistics_screen.dart';
import '../data/card_exporter.dart';
import '../domain/player_attributes.dart';

class MyCardScreen extends ConsumerStatefulWidget {
  const MyCardScreen({super.key, required this.uid});
  final String uid;
  @override
  ConsumerState<MyCardScreen> createState() => _MyCardScreenState();
}

class _MyCardScreenState extends ConsumerState<MyCardScreen> {
  final _capture = GlobalKey();
  bool _sharing = false;
  String? _error;
  Future<void> _share(BuildContext anchor) {
    final box = anchor.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    return _export(
      (png) => ref.read(cardExporterProvider).share(png, origin),
      origin,
    );
  }

  Future<void> _download() =>
      _export((png) => ref.read(cardExporterProvider).download(png));

  Future<void> _export(
    Future<CardExportResult> Function(Uint8List png) action, [
    Rect? origin,
  ]) async {
    if (_sharing) return;
    setState(() {
      _sharing = true;
      _error = null;
    });
    try {
      final photo = ref.read(avatarProvider(widget.uid)).asData?.value;
      if (photo != null) {
        await precacheImage(
          ResizeImage(MemoryImage(photo), width: 512, height: 512),
          context,
        );
      }
      final bytes = await capturePlayerCard(_capture);
      if (!mounted) return;
      var result = await action(bytes);
      if (result == CardExportResult.needsTap && mounted && origin != null) {
        result = await _confirmShare(bytes, origin);
      }
      if (result == CardExportResult.downloaded && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Carta baixada. Confira a pasta de downloads.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  /// O navegador recusa o compartilhamento quando a imagem demora a ficar
  /// pronta; um novo toque, com a imagem já preparada, abre a folha.
  Future<CardExportResult> _confirmShare(Uint8List png, Rect origin) async {
    final exporter = ref.read(cardExporterProvider);
    final result = await showDialog<CardExportResult>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Sua carta está pronta'),
        content: const Text('Toque em compartilhar para enviar a imagem.'),
        actions: [
          if (exporter.canDownload)
            TextButton(
              onPressed: () async {
                final value = await exporter.download(png);
                if (dialog.mounted) Navigator.pop(dialog, value);
              },
              child: const Text('Baixar'),
            ),
          FilledButton(
            key: const Key('card-share-confirm'),
            onPressed: () async {
              final value = await exporter.share(png, origin);
              if (dialog.mounted) Navigator.pop(dialog, value);
            },
            child: const Text('Compartilhar'),
          ),
        ],
      ),
    );
    return result ?? CardExportResult.dismissed;
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider(widget.uid));
    final career = ref.watch(careerProvider(widget.uid)).asData?.value;
    final avatar = ref.watch(avatarProvider(widget.uid));
    final exporter = ref.watch(cardExporterProvider);
    return FormPage(
      title: 'Minha carta',
      child: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => InlineError(errorMessage(error)),
        data: (person) => person == null
            ? const Text('Complete seu perfil para personalizar sua carta.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${tierLabel((career?.attributes ?? person.attributes).tier(person.position))} • OVR ${(career?.attributes ?? person.attributes).overall(person.position)}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, constraints) => Center(
                      child: RepaintBoundary(
                        key: _capture,
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: PlayerCardHero(
                            uid: person.uid,
                            child: PlayerCardWidget(
                              key: const Key('my-player-card'),
                              uid: person.uid,
                              name: person.displayName,
                              position: person.position,
                              attributes:
                                  career?.attributes ?? person.attributes,
                              photo: avatar.asData?.value,
                              width: math.min(264, constraints.maxWidth - 48),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Text(
                    'Sua identidade dentro de campo.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (avatar.hasError) ...[
                    InlineError('Não foi possível carregar sua foto.'),
                    TextButton(
                      onPressed: () =>
                          ref.invalidate(avatarProvider(widget.uid)),
                      child: const Text('Tentar novamente'),
                    ),
                  ],
                  if (exporter.canShare)
                    Builder(
                      builder: (anchor) => FilledButton.icon(
                        key: const Key('card-share'),
                        onPressed: _sharing || !avatar.hasValue
                            ? null
                            : () => _share(anchor),
                        icon: const Icon(Icons.ios_share_rounded),
                        label: Text(
                          _sharing
                              ? 'Preparando imagem...'
                              : 'Compartilhar carta',
                        ),
                      ),
                    ),
                  if (exporter.canShare && exporter.canDownload)
                    const SizedBox(height: 12),
                  if (exporter.canDownload && exporter.canShare)
                    OutlinedButton.icon(
                      key: const Key('card-download'),
                      onPressed: _sharing || !avatar.hasValue
                          ? null
                          : _download,
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('Baixar carta'),
                    ),
                  // Sem a Web Share API com arquivos, baixar é a ação principal.
                  if (exporter.canDownload && !exporter.canShare)
                    FilledButton.icon(
                      key: const Key('card-download'),
                      onPressed: _sharing || !avatar.hasValue
                          ? null
                          : _download,
                      icon: const Icon(Icons.download_rounded),
                      label: Text(
                        _sharing ? 'Preparando imagem...' : 'Baixar carta',
                      ),
                    ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('card-edit-profile'),
                    onPressed: _sharing
                        ? null
                        : () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => ProfileScreen(
                                uid: widget.uid,
                                profile: person,
                              ),
                            ),
                          ),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar foto e perfil'),
                  ),
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    key: const Key('card-statistics'),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => StatisticsScreen(uid: widget.uid),
                      ),
                    ),
                    icon: const Icon(Icons.bar_chart),
                    label: const Text('Estatísticas e histórico'),
                  ),
                  const SizedBox(height: 12),
                  ExpansionTile(
                    title: const Text('Progresso dos atributos'),
                    subtitle: const Text('O XP acumula até o próximo ponto.'),
                    children: [
                      for (final key in PlayerCareer.keys)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          child: Builder(
                            builder: (context) {
                              final value =
                                      (career?.attributes ?? person.attributes)
                                          .toMap()[key]!,
                                  xp = career?.progress[key] ?? 0,
                                  cost = PlayerCareer.cost(value);
                              return Column(
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(key.toUpperCase()),
                                      Text(
                                        value == 99 ? 'Máximo' : '$xp/$cost XP',
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  LinearProgressIndicator(
                                    value: value == 99 ? 1 : xp / cost,
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                  if (_error != null) InlineError(_error!),
                ],
              ),
      ),
    );
  }
}
