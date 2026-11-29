import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/distribution_config.dart';
import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/session_cache.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/group_time.dart';
import '../../../core/utils/plural.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../../core/widgets/player_card_widget.dart';
import '../../cards/data/card_exporter.dart';
import '../../matches/domain/mvp_vote.dart';
import '../../matches/presentation/mvp_providers.dart';
import '../domain/group_ranking.dart';
import '../domain/group_repository.dart';
import '../domain/season_retrospective.dart';
import 'achievements_screen.dart';
import 'group_providers.dart';
import 'retrospective_poster.dart';

const retrospectiveImage = ShareImage(
  fileName: 'retrospectiva-whereisfut.png',
  title: 'Minha retrospectiva WhereIsFut',
  text:
      'Minha temporada no WhereIsFut. Organize sua pelada e acompanhe a sua: '
      '${DistributionConfig.siteUrl}',
);

/// Apurações do craque das partidas em que a pessoa jogou na temporada. A
/// chave leva os identificadores, para reler quando as partidas mudam.
final retrospectiveTalliesProvider = FutureProvider.autoDispose
    .family<Map<String, MvpTally>, (String, String, String)>((ref, key) {
      final ids = key.$3.isEmpty ? <String>[] : key.$3.split(',');
      if (ids.isEmpty) return Future.value(const {});
      return ref.watch(mvpRepositoryProvider(key.$1)).tallies(key.$2, ids);
    });

/// Período da temporada como aparece na retrospectiva.
String seasonPeriod(SeasonWindow w, String timeZone) {
  if (w.end == null) {
    return w.start == null
        ? 'Desde a criação do grupo · em andamento'
        : 'Desde ${groupDate(w.start!, timeZone)} · em andamento';
  }
  return w.start == null
      ? 'Até ${groupDate(w.end!, timeZone)}'
      : '${groupDate(w.start!, timeZone)} a ${groupDate(w.end!, timeZone)}';
}

/// Retrospectiva da temporada no estilo "stories": uma página por destaque,
/// com a arte para compartilhar no fim.
class RetrospectiveScreen extends ConsumerStatefulWidget {
  const RetrospectiveScreen({
    super.key,
    required this.uid,
    required this.groupId,
    required this.groupName,
    required this.window,
    this.timeZone = 'America/Bahia',
  });
  final String uid, groupId, groupName, timeZone;
  final SeasonWindow window;

  @override
  ConsumerState<RetrospectiveScreen> createState() =>
      _RetrospectiveScreenState();
}

class _RetrospectiveScreenState extends ConsumerState<RetrospectiveScreen> {
  final _pages = PageController();
  final _capture = GlobalKey();
  int _page = 0;
  bool _sharing = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int page, int count) {
    if (page < 0 || page >= count) return;
    _pages.animateToPage(
      page,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  /// Compartilha a arte ou, com [download] (navegador), baixa o PNG.
  Future<void> _share(BuildContext anchor, {bool download = false}) async {
    if (_sharing) return;
    final box = anchor.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _sharing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final exporter = ref.read(cardExporterProvider);
      // A foto da carta precisa estar decodificada antes da captura.
      final photo = ref.read(avatarProvider(widget.uid)).asData?.value;
      if (photo != null) {
        await precacheImage(
          ResizeImage(MemoryImage(photo), width: 512, height: 512),
          context,
        );
      }
      final png = await capturePlayerCard(_capture);
      var result = exporter.canShare && !download
          ? await exporter.share(png, origin, image: retrospectiveImage)
          : await exporter.download(png, image: retrospectiveImage);
      if (result == CardExportResult.needsTap && mounted) {
        result = await _confirmShare(png, origin);
      }
      if (result == CardExportResult.downloaded) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Imagem baixada. Confira a pasta de downloads.'),
          ),
        );
      }
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(error))));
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
        title: const Text('Sua retrospectiva está pronta'),
        content: const Text('Toque em compartilhar para enviar a imagem.'),
        actions: [
          TextButton(
            onPressed: () async {
              final value = await exporter.download(
                png,
                image: retrospectiveImage,
              );
              if (dialog.mounted) Navigator.pop(dialog, value);
            },
            child: const Text('Baixar'),
          ),
          FilledButton(
            key: const Key('retro-share-confirm'),
            onPressed: () async {
              final value = await exporter.share(
                png,
                origin,
                image: retrospectiveImage,
              );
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
    final key = (widget.uid, widget.groupId);
    final records = ref.watch(groupMatchRecordsProvider(key));
    final members =
        ref.watch(groupMembersProvider(key)).asData?.value ??
        const <GroupMember>[];
    final career = ref.watch(careerProvider(widget.uid)).asData?.value;
    final profile = ref.watch(profileProvider(widget.uid)).asData?.value;
    final photo = ref.watch(avatarProvider(widget.uid)).asData?.value;
    // Carta atual, com a foto do perfil, na página da evolução e na arte.
    Widget? cardOf(double width) => profile == null
        ? null
        : PlayerCardWidget(
            uid: widget.uid,
            name: profile.displayName,
            position: profile.position,
            attributes: career?.attributes ?? profile.attributes,
            photo: photo,
            width: width,
          );
    Widget retry(Object error, VoidCallback again) => _Message(
      icon: Icons.wifi_off_rounded,
      title: 'Não foi possível montar a retrospectiva',
      text: errorMessage(error),
      action: FilledButton(
        key: const Key('retro-retry'),
        onPressed: again,
        child: const Text('Tentar novamente'),
      ),
    );
    final body = records.whenCached(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => retry(e, () => ref.reloadMatchRecords(key)),
      data: (list) {
        final mine = [
          for (final m in list)
            if (widget.window.contains(m.finishedAt) &&
                m.players.any((p) => p.uid == widget.uid))
              m.matchId,
        ];
        final talliesKey = (widget.uid, widget.groupId, mine.join(','));
        return ref
            .watch(retrospectiveTalliesProvider(talliesKey))
            .when(
              skipLoadingOnReload: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => retry(
                e,
                () => ref.invalidate(retrospectiveTalliesProvider(talliesKey)),
              ),
              data: (tallies) => _story(
                SeasonRetrospective.calculate(
                  uid: widget.uid,
                  window: widget.window,
                  allMatches: list,
                  names: {for (final m in members) m.uid: m.name},
                  tallies: tallies,
                  currentAttributes: career?.attributes,
                  now: DateTime.now(),
                ),
                members,
                cardOf,
              ),
            );
      },
    );
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Retrospectiva'),
      ),
      body: SafeArea(child: body),
    );
  }

  Widget _story(
    SeasonRetrospective r,
    List<GroupMember> members,
    Widget? Function(double width) cardOf,
  ) {
    final me = members.where((m) => m.uid == widget.uid).firstOrNull;
    final period = seasonPeriod(r.window, widget.timeZone);
    if (!r.played) {
      return _Message(
        icon: Icons.event_busy_outlined,
        title: 'Você não jogou em ${r.window.name}',
        text: r.seasonMatches == 0
            ? 'Nenhuma partida foi encerrada nesta temporada ainda.'
            : 'O grupo encerrou ${plural(r.seasonMatches, 'partida', 'partidas')} nesta temporada, sem você em quadra. A retrospectiva aparece quando você jogar.',
      );
    }
    final slides = <Widget>[
      _Slide(
        key: const Key('retro-slide-intro'),
        accent: AppColors.primary,
        kicker: 'SUA RETROSPECTIVA',
        title: r.window.name,
        lines: [widget.groupName, period],
      ),
      _Slide(
        key: const Key('retro-slide-games'),
        accent: AppColors.cyan,
        kicker: 'PRESENÇA',
        number: r.games,
        unit: r.games == 1 ? 'partida jogada' : 'partidas jogadas',
        lines: [
          'De ${plural(r.seasonMatches, 'partida encerrada', 'partidas encerradas')} do grupo.',
          r.wins == 0
              ? 'Nenhuma vitória ainda. A próxima vem!'
              : '${plural(r.wins, 'vitória', 'vitórias')} · ${r.winRate}% de aproveitamento.',
        ],
      ),
      _Slide(
        key: const Key('retro-slide-goals'),
        accent: AppColors.magenta,
        kicker: r.position == 'goleiro' ? 'DEBAIXO DAS TRAVES' : 'NA REDE',
        number: r.position == 'goleiro' ? r.saves : r.goals,
        unit: r.position == 'goleiro'
            ? (r.saves == 1 ? 'defesa' : 'defesas')
            : (r.goals == 1 ? 'gol' : 'gols'),
        lines: [
          if (r.position == 'goleiro') ...[
            plural(
              r.cleanSheets,
              'jogo sem sofrer gol',
              'jogos sem sofrer gol',
            ),
            if (r.goals > 0) plural(r.goals, 'gol', 'gols'),
          ] else
            '${plural(r.assists, 'assistência', 'assistências')} · ${plural(r.saves, 'defesa', 'defesas')}',
          if (r.scorerRank == 1)
            r.scorerShared
                ? 'Você dividiu a liderança da artilharia do grupo na temporada!'
                : 'Você liderou a artilharia do grupo na temporada!'
          else if (r.scorerRank != null)
            '${r.scorerRank}º lugar entre os artilheiros do grupo.',
          if (r.bestMatch != null)
            'Melhor partida: ${_bestMatch(r.bestMatch!)}.',
        ],
      ),
      _Slide(
        key: const Key('retro-slide-mvp'),
        accent: AppColors.keeper,
        kicker: 'CRAQUE E PARCEIRO',
        number: r.mvps,
        unit: r.mvps == 1 ? 'vez craque da partida' : 'vezes craque da partida',
        lines: [
          if (r.mvps == 0) 'O título de craque ainda vai chegar.',
          if (r.partner == null)
            'Sem parceiro de time nesta temporada.'
          else
            'Sua dupla: ${r.partner!.name}, com ${plural(r.partner!.wins, 'vitória', 'vitórias')} juntos em ${plural(r.partner!.games, 'partida', 'partidas')}.',
        ],
      ),
      _Slide(
        key: const Key('retro-slide-card'),
        accent: AppColors.primary,
        kicker: 'EVOLUÇÃO DA CARTA',
        title: r.overallStart == null || r.overallEnd == null
            ? 'Carta em evolução'
            : '${r.overallStart} → ${r.overallEnd}',
        lines: [
          if (r.overallGain != null)
            r.overallGain! > 0
                ? 'Overall +${r.overallGain} na temporada.'
                : 'Overall estável na temporada.',
          r.achievements.isEmpty
              ? 'Nenhuma conquista nova nesta temporada.'
              : 'Conquistas da temporada:',
        ],
        footer: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (r.achievements.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final kind in r.achievements)
                    Chip(
                      avatar: Icon(
                        achievementIcon(kind),
                        size: 18,
                        color: achievementColor(kind),
                      ),
                      label: Text(kind.title),
                    ),
                ],
              ),
          ],
        ),
        aside: switch (cardOf(96)) {
          final card? => Column(
            children: [
              card,
              const SizedBox(height: 6),
              Text(
                'Sua carta hoje',
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
          null => null,
        },
      ),
      _SummarySlide(
        key: const Key('retro-slide-summary'),
        poster: RetrospectivePoster(
          retrospective: r,
          playerName: me?.name ?? 'Você',
          groupName: widget.groupName,
          period: period,
          card: cardOf(96),
        ),
      ),
    ];
    final count = slides.length;
    final last = _page == count - 1;
    final exporter = ref.watch(cardExporterProvider);
    return Stack(
      children: [
        // Arte montada atrás da página (o fundo opaco a cobre), no tamanho
        // exato, para capturar direto no toque de compartilhar.
        Positioned(
          left: 0,
          top: 0,
          width: RetrospectivePoster.size.width,
          height: RetrospectivePoster.size.height,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                key: _capture,
                child: RetrospectivePoster(
                  retrospective: r,
                  playerName: me?.name ?? 'Você',
                  groupName: widget.groupName,
                  period: period,
                  card: cardOf(96),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: ColoredBox(
            color: AppColors.background,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Row(
                    children: [
                      for (var i = 0; i < count; i++)
                        Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            height: 4,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(99),
                              color: i <= _page
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView(
                    key: const Key('retro-pages'),
                    controller: _pages,
                    onPageChanged: (i) => setState(() => _page = i),
                    children: slides,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Row(
                    children: [
                      if (_page > 0)
                        IconButton(
                          key: const Key('retro-back'),
                          tooltip: 'Voltar',
                          onPressed: () => _go(_page - 1, count),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                      const Spacer(),
                      // No navegador, baixar o PNG fica ao lado de
                      // compartilhar, como na carta.
                      if (last && exporter.canDownload && exporter.canShare)
                        Builder(
                          builder: (anchor) => IconButton.outlined(
                            key: const Key('retro-download'),
                            tooltip: 'Baixar imagem',
                            onPressed: _sharing
                                ? null
                                : () => _share(anchor, download: true),
                            icon: const Icon(Icons.download_rounded),
                          ),
                        ),
                      if (last) const SizedBox(width: 8),
                      if (last)
                        Builder(
                          builder: (anchor) => FilledButton.icon(
                            key: const Key('retro-share'),
                            onPressed: _sharing ? null : () => _share(anchor),
                            icon: Icon(
                              exporter.canShare
                                  ? Icons.ios_share_rounded
                                  : Icons.download_rounded,
                              size: 18,
                            ),
                            label: Text(
                              _sharing
                                  ? 'Preparando...'
                                  : exporter.canShare
                                  ? 'Compartilhar'
                                  : 'Baixar imagem',
                            ),
                          ),
                        )
                      else
                        FilledButton.icon(
                          key: const Key('retro-next'),
                          onPressed: () => _go(_page + 1, count),
                          icon: const Icon(Icons.chevron_right_rounded),
                          label: const Text('Próximo'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _bestMatch(RetrospectiveBestMatch b) {
    final parts = [
      if (b.goals > 0) plural(b.goals, 'gol', 'gols'),
      if (b.assists > 0) plural(b.assists, 'assistência', 'assistências'),
    ].join(' e ');
    return b.finishedAt == null
        ? parts
        : '$parts em ${groupDate(b.finishedAt!, widget.timeZone)}';
  }
}

class _Slide extends StatelessWidget {
  const _Slide({
    super.key,
    required this.accent,
    required this.kicker,
    this.title,
    this.number,
    this.unit,
    this.lines = const [],
    this.footer,
    this.aside,
  });
  final Color accent;
  final String kicker;
  final String? title, unit;
  final int? number;
  final List<String> lines;
  final Widget? footer;

  /// Fica à direita do título (a carta atual, na página da evolução).
  final Widget? aside;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-.6, -.7),
          radius: 1.2,
          colors: [accent.withValues(alpha: .18), AppColors.background],
        ),
      ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _head(theme),
                const SizedBox(height: 16),
                for (final line in lines) ...[
                  Text(
                    line,
                    style: theme.titleMedium?.copyWith(color: AppColors.text),
                  ),
                  const SizedBox(height: 8),
                ],
                if (footer != null) ...[const SizedBox(height: 4), footer!],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _head(TextTheme theme) {
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          kicker,
          style: theme.labelLarge?.copyWith(
            color: accent,
            letterSpacing: 2,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        if (number != null)
          Text(
            '$number',
            style: TextStyle(
              fontFamily: 'Oswald',
              fontSize: 96,
              height: 1,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        if (unit != null) Text(unit!, style: theme.headlineSmall),
        if (title != null)
          Text(
            title!,
            style: theme.displaySmall?.copyWith(
              fontFamily: 'Oswald',
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
    if (aside == null) return head;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: head),
        const SizedBox(width: 12),
        aside!,
      ],
    );
  }
}

class _SummarySlide extends StatelessWidget {
  const _SummarySlide({super.key, required this.poster});
  final Widget poster;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
    child: Column(
      children: [
        Text(
          'Pronto para os stories',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio:
                  RetrospectivePoster.size.width /
                  RetrospectivePoster.size.height,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: FittedBox(child: ExcludeSemantics(child: poster)),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });
  final IconData icon;
  final String title, text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: AppColors.muted),
          const SizedBox(height: 16),
          Text(
            title,
            key: const Key('retro-message'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}

/// Temporada em andamento a partir do ranking.
SeasonWindow currentSeasonWindow(GroupRanking ranking) => SeasonWindow(
  number: ranking.seasonNumber,
  name: 'Temporada ${ranking.seasonNumber}',
  start: ranking.seasonStart,
);
