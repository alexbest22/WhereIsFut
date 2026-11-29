import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/presentation/session_cache.dart';
import '../../../core/widgets/player_card_widget.dart';
import '../../auth/presentation/profile_screen.dart';
import '../../../core/utils/group_time.dart';
import '../../../core/utils/plural.dart';
import '../domain/group_ranking.dart';
import 'achievements_screen.dart';
import 'group_labels.dart';
import 'group_providers.dart';
import 'hall_of_fame_screen.dart';
import 'retrospective_screen.dart';

enum RankingTab { overall, scorers, assists, keepers, wins }

class GroupRankingScreen extends ConsumerStatefulWidget {
  const GroupRankingScreen({
    super.key,
    required this.uid,
    required this.groupId,
    required this.groupName,
    this.timeZone = 'America/Bahia',
    this.canManage = false,
  });

  final String uid;
  final String groupId;
  final String groupName;
  final String timeZone;

  /// Proprietário e administradores podem encerrar a temporada.
  final bool canManage;

  @override
  ConsumerState<GroupRankingScreen> createState() => _GroupRankingScreenState();
}

class _GroupRankingScreenState extends ConsumerState<GroupRankingScreen> {
  RankingTab _tab = RankingTab.overall;
  bool _closing = false;

  void _openHall() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => HallOfFameScreen(
        uid: widget.uid,
        groupId: widget.groupId,
        groupName: widget.groupName,
        timeZone: widget.timeZone,
      ),
    ),
  );

  void _openAchievements() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => AchievementsScreen(
        uid: widget.uid,
        groupId: widget.groupId,
        groupName: widget.groupName,
        timeZone: widget.timeZone,
      ),
    ),
  );

  void _openRetrospective(GroupRanking ranking) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => RetrospectiveScreen(
            uid: widget.uid,
            groupId: widget.groupId,
            groupName: widget.groupName,
            timeZone: widget.timeZone,
            window: currentSeasonWindow(ranking),
          ),
        ),
      );

  Future<void> _closeSeason(GroupRanking ranking) async {
    final title = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (_) => _CloseSeasonDialog(number: ranking.seasonNumber),
    );
    if (title == null || !mounted) return;
    setState(() => _closing = true);
    final key = (widget.uid, widget.groupId);
    try {
      final saved = await ref
          .read(groupRepositoryProvider)
          .closeSeason(widget.groupId, name: title);
      ref.reloadRanking(key);
      ref.reloadSeasons(key);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${saved.name} salva no Hall da Fama.')),
      );
      _openHall();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => _closing = false);
    }
  }

  Widget _seasonBar(GroupRanking ranking) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        ranking.seasonStart == null
            ? 'Temporada ${ranking.seasonNumber} · desde a criação do grupo'
            : 'Temporada ${ranking.seasonNumber} · desde ${groupDate(ranking.seasonStart!, widget.timeZone)}',
        key: const Key('ranking-season'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            key: const Key('ranking-hall'),
            onPressed: _openHall,
            icon: const Icon(Icons.military_tech_outlined),
            label: const Text('Hall da Fama'),
          ),
          OutlinedButton.icon(
            key: const Key('ranking-achievements'),
            onPressed: _openAchievements,
            icon: const Icon(Icons.emoji_events_outlined),
            label: const Text('Conquistas'),
          ),
          OutlinedButton.icon(
            key: const Key('ranking-retrospective'),
            onPressed: () => _openRetrospective(ranking),
            icon: const Icon(Icons.auto_awesome_outlined),
            label: const Text('Retrospectiva'),
          ),
          if (widget.canManage)
            FilledButton.tonalIcon(
              key: const Key('ranking-close-season'),
              onPressed: _closing ? null : () => _closeSeason(ranking),
              icon: const Icon(Icons.flag_outlined),
              label: Text(_closing ? 'Encerrando...' : 'Encerrar temporada'),
            ),
        ],
      ),
    ],
  );

  String _matchesSummary(int count) {
    if (count == 0) return 'Nenhuma partida finalizada nesta temporada.';
    return '${plural(count, 'partida finalizada', 'partidas finalizadas')} nesta temporada.';
  }

  Widget _buildTabSelector() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      ChoiceChip(
        key: const Key('ranking-tab-overall'),
        label: const Text('Maior Overall'),
        selected: _tab == RankingTab.overall,
        onSelected: (_) => setState(() => _tab = RankingTab.overall),
      ),
      ChoiceChip(
        key: const Key('ranking-tab-scorers'),
        label: const Text('Artilheiro'),
        selected: _tab == RankingTab.scorers,
        onSelected: (_) => setState(() => _tab = RankingTab.scorers),
      ),
      ChoiceChip(
        key: const Key('ranking-tab-assists'),
        label: const Text('Garçom'),
        selected: _tab == RankingTab.assists,
        onSelected: (_) => setState(() => _tab = RankingTab.assists),
      ),
      ChoiceChip(
        key: const Key('ranking-tab-keepers'),
        label: const Text('Paredão'),
        selected: _tab == RankingTab.keepers,
        onSelected: (_) => setState(() => _tab = RankingTab.keepers),
      ),
      ChoiceChip(
        key: const Key('ranking-tab-wins'),
        label: const Text('Vitórias'),
        selected: _tab == RankingTab.wins,
        onSelected: (_) => setState(() => _tab = RankingTab.wins),
      ),
    ],
  );

  Widget _buildOverallPodium(
    BuildContext context,
    List<GroupMemberPerformance> entries,
  ) {
    if (entries.isEmpty) {
      return const Card(
        key: Key('ranking-empty-overall'),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Nenhum integrante ativo encontrado neste grupo.'),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pódio de Maior Overall',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        const Text(
          'As 3 cartas de maior nível entre os integrantes ativos do grupo.',
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          Card(
            key: Key('ranking-overall-${i + 1}'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        '${i + 1}º lugar • ${entries[i].name}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Overall ${entries[i].overall}',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${positionLabels[entries[i].position] ?? entries[i].position} • ${roleLabel(entries[i].role)} • ${plural(entries[i].matches, 'partida', 'partidas')} no grupo (${plural(entries[i].wins, 'vitória', 'vitórias')})',
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: PlayerCardWidget(
                      uid: entries[i].uid,
                      name: entries[i].name,
                      position: entries[i].position,
                      attributes: entries[i].attributes,
                      width: 112,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildLeaderboardSection(
    BuildContext context, {
    required String title,
    required String subtitle,
    required String emptyKey,
    required String emptyMessage,
    required String itemKeyPrefix,
    required List<GroupMemberPerformance> entries,
    required String Function(GroupMemberPerformance entry) metricLabel,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 6),
      Text(subtitle),
      const SizedBox(height: 16),
      if (entries.isEmpty)
        Card(
          key: Key(emptyKey),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(emptyMessage),
          ),
        )
      else
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Card(
            key: Key('$itemKeyPrefix-${i + 1}'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${i + 1}º • ${entries[i].name}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${positionLabels[entries[i].position] ?? entries[i].position} • ${roleLabel(entries[i].role)}',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    metricLabel(entries[i]),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final key = (widget.uid, widget.groupId);
    final rankingAsync = ref.watch(groupRankingProvider(key));
    return FormPage(
      title: 'Ranking do grupo',
      actions: [
        IconButton(
          key: const Key('ranking-refresh'),
          tooltip: 'Atualizar ranking',
          onPressed: () => ref.reloadRanking(key),
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: rankingAsync.whenCached(
        data: (ranking) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.groupName,
              key: const Key('ranking-group-name'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              _matchesSummary(ranking.completedMatches),
              key: const Key('ranking-matches-count'),
            ),
            const SizedBox(height: 12),
            _seasonBar(ranking),
            const SizedBox(height: 16),
            _buildTabSelector(),
            const SizedBox(height: 20),
            switch (_tab) {
              RankingTab.overall => _buildOverallPodium(
                context,
                ranking.topOverall,
              ),
              RankingTab.scorers => _buildLeaderboardSection(
                context,
                title: 'Top 3 Artilheiros',
                subtitle: 'Maiores marcadores de gols nas partidas finalizadas desta temporada.',
                emptyKey: 'ranking-empty-scorers',
                emptyMessage: 'Nenhum gol registrado nas partidas finalizadas desta temporada.',
                itemKeyPrefix: 'ranking-scorers',
                entries: ranking.topScorers,
                metricLabel: (entry) =>
                    '${plural(entry.goals, 'gol', 'gols')} • ${plural(entry.matches, 'partida', 'partidas')} (${plural(entry.wins, 'vitória', 'vitórias')})',
              ),
              RankingTab.assists => _buildLeaderboardSection(
                context,
                title: 'Top 3 Garçons',
                subtitle: 'Líderes em assistências nas partidas finalizadas desta temporada.',
                emptyKey: 'ranking-empty-assists',
                emptyMessage: 'Nenhuma assistência registrada nas partidas finalizadas desta temporada.',
                itemKeyPrefix: 'ranking-assists',
                entries: ranking.topAssists,
                metricLabel: (entry) =>
                    '${plural(entry.assists, 'assistência', 'assistências')} • ${plural(entry.matches, 'partida', 'partidas')} (${plural(entry.wins, 'vitória', 'vitórias')})',
              ),
              RankingTab.keepers => _buildLeaderboardSection(
                context,
                title: 'Top 3 Paredões',
                subtitle: 'Goleiros com mais defesas e jogos sem sofrer gol nesta temporada.',
                emptyKey: 'ranking-empty-keepers',
                emptyMessage: 'Nenhuma defesa ou jogo sem sofrer gol registrado para goleiros nesta temporada.',
                itemKeyPrefix: 'ranking-keepers',
                entries: ranking.topGoalkeepers,
                metricLabel: (entry) =>
                    '${plural(entry.saves, 'defesa', 'defesas')} • ${plural(entry.cleanSheets, 'jogo sem sofrer gol', 'jogos sem sofrer gol')}',
              ),
              RankingTab.wins => _buildLeaderboardSection(
                context,
                title: 'Top 3 em Vitórias',
                subtitle: 'Quem mais venceu nesta temporada. No rodízio, vence o campeão do dia.',
                emptyKey: 'ranking-empty-wins',
                emptyMessage:
                    'Nenhuma vitória registrada nas partidas desta temporada.',
                itemKeyPrefix: 'ranking-wins',
                entries: ranking.topWinners,
                metricLabel: (entry) =>
                    '${plural(entry.wins, 'vitória', 'vitórias')} • ${plural(entry.matches, 'partida', 'partidas')}',
              ),
            },
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InlineError(errorMessage(error)),
            FilledButton(
              key: const Key('ranking-retry'),
              onPressed: () => ref.reloadRanking(key),
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Diálogo dono do próprio controlador de texto (descartado após a animação).
class _CloseSeasonDialog extends StatefulWidget {
  const _CloseSeasonDialog({required this.number});
  final int number;
  @override
  State<_CloseSeasonDialog> createState() => _CloseSeasonDialogState();
}

class _CloseSeasonDialogState extends State<_CloseSeasonDialog> {
  late final _name = TextEditingController(text: 'Temporada ${widget.number}');
  String? _invalid;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Encerrar a temporada ${widget.number}?'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Os líderes atuais (artilheiro, garçom, paredão e mais vitórias) serão salvos no Hall da Fama, que não pode ser alterado. O ranking recomeça do zero com as próximas partidas. Cartas, XP e o histórico pessoal não mudam.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('season-name-input'),
            controller: _name,
            maxLength: 40,
            decoration: InputDecoration(
              labelText: 'Nome da temporada',
              errorText: _invalid,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        key: const Key('season-close-confirm'),
        onPressed: () {
          final value = _name.text.trim();
          if (value.isEmpty) {
            setState(() => _invalid = 'Informe um nome.');
            return;
          }
          Navigator.pop(context, value);
        },
        child: const Text('Encerrar temporada'),
      ),
    ],
  );
}
