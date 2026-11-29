import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/presentation/session_cache.dart';
import '../../../core/utils/group_time.dart';
import '../../../core/utils/plural.dart';
import '../domain/season.dart';
import '../domain/season_retrospective.dart';
import 'group_providers.dart';
import 'retrospective_screen.dart';

/// Temporadas encerradas do grupo e seus campeões.
class HallOfFameScreen extends ConsumerWidget {
  const HallOfFameScreen({
    super.key,
    required this.uid,
    required this.groupId,
    required this.groupName,
    this.timeZone = 'America/Bahia',
  });

  final String uid, groupId, groupName, timeZone;

  Widget _highlight(
    BuildContext context,
    String key,
    IconData icon,
    String title,
    SeasonHighlight? h,
    String Function(int) metric,
  ) => ListTile(
    key: Key(key),
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(title),
    subtitle: Text(
      h == null ? 'Sem destaque' : '${h.name} · ${metric(h.value)}',
    ),
  );

  Widget _season(BuildContext context, HallOfFameSeason s) => Card(
    key: Key('hall-season-${s.number}'),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.name, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            '${groupDate(s.startedAt, timeZone)} a ${groupDate(s.endedAt, timeZone)} · ${plural(s.matches, 'partida', 'partidas')}',
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: Key('hall-${s.number}-retrospective'),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => RetrospectiveScreen(
                    uid: uid,
                    groupId: groupId,
                    groupName: groupName,
                    timeZone: timeZone,
                    window: SeasonWindow(
                      number: s.number,
                      name: s.name,
                      start: s.startedAt,
                      end: s.endedAt,
                    ),
                  ),
                ),
              ),
              icon: const Icon(Icons.auto_awesome_outlined),
              label: const Text('Minha retrospectiva'),
            ),
          ),
          const SizedBox(height: 4),
          if (!s.hasHighlights)
            const Text(
              'Temporada encerrada sem gols, assistências, defesas ou vitórias registrados.',
            )
          else ...[
            _highlight(
              context,
              'hall-${s.number}-artilheiro',
              Icons.sports_soccer,
              'Artilheiro',
              s.scorer,
              (v) => plural(v, 'gol', 'gols'),
            ),
            _highlight(
              context,
              'hall-${s.number}-garcom',
              Icons.assistant_direction_outlined,
              'Garçom',
              s.assister,
              (v) => plural(v, 'assistência', 'assistências'),
            ),
            _highlight(
              context,
              'hall-${s.number}-paredao',
              Icons.shield_outlined,
              'Paredão',
              s.keeper,
              (v) => plural(v, 'defesa', 'defesas'),
            ),
            _highlight(
              context,
              'hall-${s.number}-vitorias',
              Icons.emoji_events_outlined,
              'Mais vitórias',
              s.winner,
              (v) => plural(v, 'vitória', 'vitórias'),
            ),
          ],
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (uid, groupId);
    final seasons = ref.watch(hallOfFameProvider(key));
    return FormPage(
      title: 'Hall da Fama',
      actions: [
        IconButton(
          key: const Key('hall-refresh'),
          tooltip: 'Atualizar Hall da Fama',
          onPressed: () => ref.reloadSeasons(key),
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: seasons.whenCached(
        data: (list) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(groupName, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              list.isEmpty
                  ? 'Nenhuma temporada encerrada ainda.'
                  : '${plural(list.length, 'temporada encerrada', 'temporadas encerradas')}.',
              key: const Key('hall-count'),
            ),
            const SizedBox(height: 16),
            if (list.isEmpty)
              const Card(
                key: Key('hall-empty'),
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Quando um responsável encerrar a temporada no ranking, os campeões aparecerão aqui.',
                  ),
                ),
              )
            else
              for (final s in list) ...[
                _season(context, s),
                const SizedBox(height: 12),
              ],
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InlineError(errorMessage(error)),
            FilledButton(
              key: const Key('hall-retry'),
              onPressed: () => ref.reloadSeasons(key),
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }
}
