import '../domain/player_career.dart';

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/plural.dart';
import '../../../core/widgets/grouped_section.dart';
import '../../../core/widgets/player_card_hero.dart';
import '../../../core/widgets/player_card_widget.dart';
import '../../auth/domain/profile_repository.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/profile_screen.dart';
import '../../statistics/presentation/statistics_screen.dart';
import '../data/card_exporter.dart';
import '../domain/player_attributes.dart';
import '../domain/tier_progress.dart';
import 'card_share_poster.dart';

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

  void _open(Widget page) =>
      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider(widget.uid));
    final career = ref.watch(careerProvider(widget.uid)).asData?.value;
    final avatar = ref.watch(avatarProvider(widget.uid));
    final exporter = ref.watch(cardExporterProvider);
    final person = profile.asData?.value;
    return Stack(
      children: [
        // Arte compartilhada: montada atrás da tela (o fundo opaco da página
        // a cobre) para o botão compartilhar direto, sem uma etapa de prévia.
        if (person != null)
          // Tamanho exato da arte, mesmo em telas menores que ela.
          Positioned(
            left: 0,
            top: 0,
            width: CardSharePoster.size.width,
            height: CardSharePoster.size.height,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  key: _capture,
                  child: CardSharePoster(
                    uid: person.uid,
                    name: person.displayName,
                    position: person.position,
                    positionLabel:
                        positionLabels[person.position] ??
                        cardPosition(person.position),
                    attributes: career?.attributes ?? person.attributes,
                    photo: avatar.asData?.value,
                    career: career,
                  ),
                ),
              ),
            ),
          ),
        _page(context, profile, career, avatar, exporter),
      ],
    );
  }

  Widget _page(
    BuildContext context,
    AsyncValue<UserProfile?> profile,
    PlayerCareer? career,
    AsyncValue<Uint8List?> avatar,
    CardExporter exporter,
  ) {
    return FormPage(
      title: 'Minha carta',
      child: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => InlineError(errorMessage(error)),
        data: (person) {
          if (person == null) {
            return const Text(
              'Complete seu perfil para personalizar sua carta.',
            );
          }
          final attributes = career?.attributes ?? person.attributes;
          final overall = attributes.overall(person.position);
          final tier = CardThemeConfig.fromOverall(overall);
          final glow = tier.special ? tier.border : tier.background.first;
          final ready = !_sharing && avatar.hasValue;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                person.displayName,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                positionLabels[person.position] ??
                    cardPosition(person.position),
                style: const TextStyle(color: AppColors.muted),
              ),
              LayoutBuilder(
                builder: (context, constraints) => Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: [
                          glow.withValues(alpha: .28),
                          glow.withValues(alpha: .08),
                          glow.withValues(alpha: 0),
                        ],
                        stops: const [0, .45, .72],
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: PlayerCardHero(
                        uid: person.uid,
                        child: PlayerCardWidget(
                          key: const Key('my-player-card'),
                          uid: person.uid,
                          name: person.displayName,
                          position: person.position,
                          attributes: attributes,
                          photo: avatar.asData?.value,
                          width: math.min(240, constraints.maxWidth - 48),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Text(
                tierSummary(overall),
                key: const Key('card-tier-summary'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (exporter.canShare)
                    Builder(
                      builder: (anchor) => FilledButton.tonalIcon(
                        key: const Key('card-share'),
                        style: _pill,
                        onPressed: ready ? () => _share(anchor) : null,
                        icon: const Icon(Icons.ios_share_rounded, size: 18),
                        label: Text(
                          _sharing
                              ? 'Preparando imagem...'
                              : 'Compartilhar carta',
                        ),
                      ),
                    ),
                  if (exporter.canDownload && exporter.canShare)
                    OutlinedButton.icon(
                      key: const Key('card-download'),
                      style: _pill,
                      onPressed: ready ? _download : null,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Baixar carta'),
                    ),
                  // Sem a Web Share API com arquivos, baixar é a ação principal.
                  if (exporter.canDownload && !exporter.canShare)
                    FilledButton.tonalIcon(
                      key: const Key('card-download'),
                      style: _pill,
                      onPressed: ready ? _download : null,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: Text(
                        _sharing ? 'Preparando imagem...' : 'Baixar carta',
                      ),
                    ),
                ],
              ),
              if (avatar.hasError) ...[
                const SizedBox(height: 8),
                const InlineError('Não foi possível carregar sua foto.'),
                TextButton(
                  onPressed: () => ref.invalidate(avatarProvider(widget.uid)),
                  child: const Text('Tentar novamente'),
                ),
              ],
              if (_error != null) InlineError(_error!),
              const SizedBox(height: 24),
              if (career != null) ...[
                _StatsTile(career: career),
                const SizedBox(height: 12),
              ],
              _ProgressTile(attributes: attributes, career: career),
              const SizedBox(height: 12),
              GroupedSection(
                children: [
                  GroupedRow(
                    key: const Key('card-edit-profile'),
                    icon: Icons.edit_outlined,
                    label: 'Editar foto e perfil',
                    onTap: _sharing
                        ? null
                        : () => _open(
                            ProfileScreen(uid: widget.uid, profile: person),
                          ),
                  ),
                  GroupedRow(
                    key: const Key('card-statistics'),
                    icon: Icons.bar_chart,
                    label: 'Estatísticas e histórico',
                    onTap: () => _open(StatisticsScreen(uid: widget.uid)),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

const _pill = ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size(0, 44)),
  shape: WidgetStatePropertyAll(StadiumBorder()),
  padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18)),
);

/// Bloco com os totais da carreira: partidas, gols, assistências e defesas.
class _StatsTile extends StatelessWidget {
  const _StatsTile({required this.career});
  final PlayerCareer career;

  @override
  Widget build(BuildContext context) => _Tile(
    title: 'Estatísticas',
    trailing: plural(career.games, 'partida', 'partidas'),
    subtitle: career.rounds == 0
        ? null
        : '${plural(career.rounds, 'queda', 'quedas')} no rodízio · '
              '${plural(career.roundWins, 'vencida', 'vencidas')}',
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StatItem(
          icon: Icons.sports_soccer,
          color: AppColors.primary,
          label: 'Gols',
          value: career.goals,
        ),
        _StatItem(
          icon: Icons.assistant_direction_outlined,
          color: AppColors.cyan,
          label: 'Assist.',
          value: career.assists,
        ),
        _StatItem(
          icon: Icons.shield_outlined,
          color: AppColors.keeper,
          label: 'Defesas',
          value: career.saves,
        ),
      ],
    ),
  );
}

class _StatItem extends StatelessWidget {
  const _StatItem({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final Color color;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Column(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: .14),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(height: 6),
          Text(
            '$value',
            style: const TextStyle(
              fontFamily: 'Oswald',
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    ),
  );
}

/// XP de cada atributo até o próximo ponto, sempre visível.
class _ProgressTile extends StatelessWidget {
  const _ProgressTile({required this.attributes, required this.career});
  final PlayerAttributes attributes;
  final PlayerCareer? career;

  @override
  Widget build(BuildContext context) {
    final values = attributes.toMap();
    return _Tile(
      title: 'Progresso dos atributos',
      subtitle: 'O XP acumula até o próximo ponto.',
      child: Column(
        children: [
          for (final key in PlayerCareer.keys)
            _ProgressRow(
              label: key.toUpperCase(),
              value: values[key]!,
              xp: career?.progress[key] ?? 0,
            ),
        ],
      ),
    );
  }
}

class _ProgressRow extends StatelessWidget {
  const _ProgressRow({
    required this.label,
    required this.value,
    required this.xp,
  });
  final String label;
  final int value, xp;

  @override
  Widget build(BuildContext context) {
    final cost = PlayerCareer.cost(value);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: .8,
                color: AppColors.muted,
              ),
            ),
          ),
          SizedBox(
            width: 32,
            child: Text(
              '$value',
              style: const TextStyle(
                fontFamily: 'Oswald',
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: value == 99 ? 1 : xp / cost,
                minHeight: 6,
                backgroundColor: AppColors.border,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            value == 99 ? 'Máximo' : '$xp/$cost XP',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.muted,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
  });
  final String title;
  final String? subtitle, trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailing != null)
                Text(trailing!, style: const TextStyle(color: AppColors.muted)),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    ),
  );
}
