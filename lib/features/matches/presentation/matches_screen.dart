import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/utils/group_time.dart';
import '../domain/match_repository.dart';
import 'create_match_screen.dart';
import 'match_details_screen.dart';
import 'match_providers.dart';

import 'match_labels.dart';

class MatchesScreen extends ConsumerWidget {
  const MatchesScreen({
    super.key,
    required this.uid,
    required this.groupId,
    required this.timeZone,
    required this.canManage,
    this.suggestion,
  });
  final String uid;
  final String groupId;
  final String timeZone;
  final bool canManage;

  /// Valores iniciais de "Criar partida" (próxima data do horário semanal).
  final MatchDraft? suggestion;
  Future<void> _create(BuildContext context) async {
    final matchId = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CreateMatchScreen(
          groupId: groupId,
          timeZone: timeZone,
          suggestion: suggestion,
        ),
      ),
    );
    if (matchId != null && context.mounted) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => MatchDetailsScreen(
            uid: uid,
            groupId: groupId,
            matchId: matchId,
            timeZone: timeZone,
            canManage: canManage,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => FormPage(
    title: 'Partidas do grupo',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canManage) ...[
          FilledButton.icon(
            key: const Key('matches-create'),
            onPressed: () => _create(context),
            icon: const Icon(Icons.add),
            label: const Text('Criar partida'),
          ),
          const SizedBox(height: 24),
        ],
        ref
            .watch(matchesProvider((uid, groupId)))
            .when(
              data: (matches) => matches.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Nenhuma partida criada. Um responsável pode abrir a próxima pelada.',
                      ),
                    )
                  : Column(
                      children: matches
                          .map(
                            (match) => Card(
                              child: ListTile(
                                key: ValueKey('match-${match.id}'),
                                leading: const Icon(Icons.sports_soccer),
                                title: Text(
                                  groupDateTime(match.startsAt, timeZone),
                                ),
                                subtitle: Text(
                                  '${matchStatusLabel(match.status)}\n${match.confirmedPlayers + match.confirmedGoalkeepers} de ${match.maxPlayers} vagas confirmadas',
                                ),
                                isThreeLine: true,
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) => MatchDetailsScreen(
                                      uid: uid,
                                      groupId: groupId,
                                      matchId: match.id,
                                      timeZone: timeZone,
                                      canManage: canManage,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Column(
                children: [
                  InlineError(errorMessage(error)),
                  TextButton(
                    onPressed: () =>
                        ref.invalidate(matchesProvider((uid, groupId))),
                    child: const Text('Tentar novamente'),
                  ),
                ],
              ),
            ),
      ],
    ),
  );
}
