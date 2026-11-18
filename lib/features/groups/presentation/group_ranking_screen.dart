import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/widgets/player_card_widget.dart';
import '../../auth/presentation/profile_screen.dart';
import '../domain/group_ranking.dart';
import 'group_labels.dart';
import 'group_providers.dart';

enum RankingTab { overall, scorers, assists, keepers }

class GroupRankingScreen extends ConsumerStatefulWidget {
  const GroupRankingScreen({
    super.key,
    required this.uid,
    required this.groupId,
    required this.groupName,
  });

  final String uid;
  final String groupId;
  final String groupName;

  @override
  ConsumerState<GroupRankingScreen> createState() => _GroupRankingScreenState();
}

class _GroupRankingScreenState extends ConsumerState<GroupRankingScreen> {
  RankingTab _tab = RankingTab.overall;

  String _plural(int count, String singular, String plural) =>
      count == 1 ? '1 $singular' : '$count $plural';

  String _matchesSummary(int count) {
    if (count == 0) return 'Nenhuma partida finalizada neste grupo.';
    return '${_plural(count, 'partida finalizada', 'partidas finalizadas')} neste grupo.';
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
                    '${positionLabels[entries[i].position] ?? entries[i].position} • ${roleLabel(entries[i].role)} • ${_plural(entries[i].matches, 'partida', 'partidas')} no grupo (${_plural(entries[i].wins, 'vitória', 'vitórias')})',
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
          onPressed: () => ref.invalidate(groupRankingProvider(key)),
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: rankingAsync.when(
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
                subtitle:
                    'Maiores marcadores de gols nas partidas finalizadas deste grupo.',
                emptyKey: 'ranking-empty-scorers',
                emptyMessage:
                    'Nenhum gol registrado nas partidas finalizadas deste grupo.',
                itemKeyPrefix: 'ranking-scorers',
                entries: ranking.topScorers,
                metricLabel: (entry) =>
                    '${_plural(entry.goals, 'gol', 'gols')} • ${_plural(entry.matches, 'partida', 'partidas')} (${_plural(entry.wins, 'vitória', 'vitórias')})',
              ),
              RankingTab.assists => _buildLeaderboardSection(
                context,
                title: 'Top 3 Garçons',
                subtitle:
                    'Líderes em assistências nas partidas finalizadas deste grupo.',
                emptyKey: 'ranking-empty-assists',
                emptyMessage:
                    'Nenhuma assistência registrada nas partidas finalizadas deste grupo.',
                itemKeyPrefix: 'ranking-assists',
                entries: ranking.topAssists,
                metricLabel: (entry) =>
                    '${_plural(entry.assists, 'assistência', 'assistências')} • ${_plural(entry.matches, 'partida', 'partidas')} (${_plural(entry.wins, 'vitória', 'vitórias')})',
              ),
              RankingTab.keepers => _buildLeaderboardSection(
                context,
                title: 'Top 3 Paredões',
                subtitle:
                    'Goleiros com mais defesas e jogos sem sofrer gol neste grupo.',
                emptyKey: 'ranking-empty-keepers',
                emptyMessage:
                    'Nenhuma defesa ou jogo sem sofrer gol registrado para goleiros deste grupo.',
                itemKeyPrefix: 'ranking-keepers',
                entries: ranking.topGoalkeepers,
                metricLabel: (entry) =>
                    '${_plural(entry.saves, 'defesa', 'defesas')} • ${_plural(entry.cleanSheets, 'jogo sem sofrer gol', 'jogos sem sofrer gol')}',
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
              onPressed: () => ref.invalidate(groupRankingProvider(key)),
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }
}
