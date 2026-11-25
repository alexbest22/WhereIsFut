import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../cards/domain/player_career.dart';
import '../../matches/domain/mvp_vote.dart';
import '../../matches/presentation/live_match_screen.dart';
import '../../matches/presentation/mvp_vote_section.dart';
import '../domain/match_history.dart';
import 'statistics_providers.dart';

class StatisticsScreen extends ConsumerStatefulWidget {
  const StatisticsScreen({super.key, required this.uid});
  final String uid;

  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen> {
  final _entries = <MatchHistoryEntry>[];
  final _awards = <String, MvpHistoryAward>{};
  String? _nextResultId, _error;
  bool _loading = false, _loaded = false, _retryRefresh = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) _load();
    });
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(matchHistoryRepositoryProvider(widget.uid))
          .loadPage(afterResultId: refresh ? null : _nextResultId);
      if (!mounted) return;
      setState(() {
        if (refresh) {
          _entries.clear();
          _awards.clear();
        }
        _awards.addAll(page.mvpAwards);
        final known = _entries.map((e) => e.id).toSet();
        _entries.addAll(page.entries.where((e) => known.add(e.id)));
        _nextResultId = page.nextResultId;
        _loaded = true;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = errorMessage(error);
          _retryRefresh = refresh;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final career = ref.watch(careerProvider(widget.uid));
    return FormPage(
      title: 'Estatísticas e histórico',
      actions: [
        IconButton(
          key: const Key('statistics-refresh'),
          tooltip: 'Atualizar estatísticas e histórico',
          onPressed: _loading
              ? null
              : () {
                  ref.invalidate(careerProvider(widget.uid));
                  _load(refresh: true);
                },
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Sua trajetória',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Totais de todos os seus grupos, após a aplicação dos resultados à carta.',
          ),
          const SizedBox(height: 16),
          career.when(
            data: (value) => _CareerSummary(career: value),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Column(
              children: [
                InlineError(errorMessage(error)),
                TextButton(
                  key: const Key('statistics-retry-totals'),
                  onPressed: () => ref.invalidate(careerProvider(widget.uid)),
                  child: const Text('Tentar carregar totais novamente'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Histórico de partidas',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'Resultados mais recentes primeiro. A data indica quando o resultado foi registrado na carta.',
          ),
          const SizedBox(height: 12),
          if (_loaded && _entries.isEmpty && !_loading && _error == null)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Você ainda não tem partidas registradas. Encerre uma partida e aplique o resultado à sua carta.',
                ),
              ),
            ),
          for (final entry in _entries)
            _HistoryCard(
              entry: entry,
              uid: widget.uid,
              award: _awards[entry.matchId],
            ),
          if (_error != null) ...[
            InlineError(_error!),
            TextButton(
              key: const Key('history-retry'),
              onPressed: _loading ? null : () => _load(refresh: _retryRefresh),
              child: const Text('Tentar carregar histórico novamente'),
            ),
          ],
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_nextResultId != null && _error == null)
            OutlinedButton(
              key: const Key('history-load-more'),
              onPressed: _load,
              child: const Text('Carregar mais partidas'),
            ),
        ],
      ),
    );
  }
}

class _CareerSummary extends StatelessWidget {
  const _CareerSummary({required this.career});
  final PlayerCareer career;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final stat in [
            ('Partidas', career.games),
            ('Vitórias', career.wins),
            ('Gols', career.goals),
            ('Assistências', career.assists),
            ('Defesas', career.saves),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(child: Text(stat.$1)),
                  Text(
                    '${stat.$2}',
                    key: ValueKey('stat-${stat.$1}'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ],
              ),
            ),
          const Divider(),
          Text(
            career.games == 0
                ? 'Seus números começam na próxima partida.'
                : '${(100 * career.wins / career.games).toStringAsFixed(0)}% de vitórias',
          ),
        ],
      ),
    ),
  );
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.entry, required this.uid, this.award});
  final MatchHistoryEntry entry;
  final String uid;
  final MvpHistoryAward? award;

  @override
  Widget build(BuildContext context) {
    final date = entry.recordedAt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final xp = entry.earnedXp.entries.where((e) => e.value > 0).toList();
    return Card(
      key: ValueKey('history-${entry.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              entry.won ? 'Vitória' : 'Participação',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (award != null) _MvpBadge(award: award!, id: entry.id),
            Text(
              'Registrado em ${two(date.day)}/${two(date.month)}/${date.year} às ${two(date.hour)}:${two(date.minute)}',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                Text('${entry.goals} ${entry.goals == 1 ? 'gol' : 'gols'}'),
                Text(
                  '${entry.assists} ${entry.assists == 1 ? 'assistência' : 'assistências'}',
                ),
                Text(
                  '${entry.saves} ${entry.saves == 1 ? 'defesa' : 'defesas'}',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              xp.isEmpty
                  ? 'Sem XP acrescentado nesta partida.'
                  : xp
                        .map((e) => '+${e.value} XP ${e.key.toUpperCase()}')
                        .join(' • '),
            ),
            TextButton.icon(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => LiveMatchScreen(
                    uid: uid,
                    groupId: entry.groupId,
                    matchId: entry.matchId,
                  ),
                ),
              ),
              icon: const Icon(Icons.scoreboard_outlined),
              label: const Text('Ver súmula'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MvpBadge extends StatelessWidget {
  const _MvpBadge({required this.award, required this.id});
  final MvpHistoryAward award;
  final String id;

  @override
  Widget build(BuildContext context) {
    final xp = award.earnedXp.entries
        .where((e) => e.value > 0)
        .map((e) => '+${e.value} XP ${e.key.toUpperCase()}')
        .join(' • ');
    final bonus = xp.isEmpty ? 'somente o selo' : xp;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        key: ValueKey('history-mvp-$id'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.emoji_events, color: mvpGold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Craque da partida · ${mvpVotesLabel(award.votes)} · $bonus',
              style: const TextStyle(color: mvpGold),
            ),
          ),
        ],
      ),
    );
  }
}
