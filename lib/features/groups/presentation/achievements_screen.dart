import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/presentation/form_page.dart';
import '../../../core/presentation/session_cache.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/group_time.dart';
import '../../../core/utils/plural.dart';
import '../domain/achievements.dart';
import '../domain/group_repository.dart';
import 'group_providers.dart';

IconData achievementIcon(AchievementKind kind) => switch (kind) {
  AchievementKind.firstGoal => Icons.sports_soccer,
  AchievementKind.hatTrick => Icons.local_fire_department_outlined,
  AchievementKind.tenInARow => Icons.event_repeat_outlined,
  AchievementKind.cleanSheet => Icons.shield_outlined,
};

Color achievementColor(AchievementKind kind) => switch (kind) {
  AchievementKind.firstGoal => AppColors.primary,
  AchievementKind.hatTrick => AppColors.magenta,
  AchievementKind.tenInARow => AppColors.cyan,
  AchievementKind.cleanSheet => AppColors.keeper,
};

/// Marca já feita para uma conquista ainda bloqueada.
String achievementProgressLabel(AchievementProgress a) => switch (a.kind) {
  AchievementKind.firstGoal => 'Nenhum gol ainda',
  AchievementKind.hatTrick =>
    'Melhor partida: ${plural(a.best, 'gol', 'gols')} de 3',
  AchievementKind.tenInARow =>
    'Maior sequência: ${plural(a.best, 'partida', 'partidas')} de 10',
  AchievementKind.cleanSheet => 'Nenhum jogo no gol sem sofrer gol',
};

class AchievementsScreen extends ConsumerWidget {
  const AchievementsScreen({
    super.key,
    required this.uid,
    required this.groupId,
    required this.groupName,
    this.timeZone = 'America/Bahia',
  });
  final String uid, groupId, groupName, timeZone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (uid, groupId);
    final members =
        ref.watch(groupMembersProvider(key)).asData?.value ??
        const <GroupMember>[];
    return FormPage(
      title: 'Conquistas',
      actions: [
        IconButton(
          key: const Key('achievements-refresh'),
          tooltip: 'Atualizar conquistas',
          onPressed: () => ref.reloadMatchRecords(key),
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: ref
          .watch(groupMatchRecordsProvider(key))
          .whenCached(
            loading: () => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InlineError(errorMessage(error)),
                FilledButton(
                  key: const Key('achievements-retry'),
                  onPressed: () => ref.reloadMatchRecords(key),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
            data: (records) {
              final all = Achievements.calculate(records);
              final mine = all[uid] ?? MemberAchievements.none(uid);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    groupName,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    records.isEmpty
                        ? 'As conquistas aparecem depois da primeira partida encerrada.'
                        : '${plural(mine.unlockedCount, 'conquista desbloqueada', 'conquistas desbloqueadas')} de ${AchievementKind.values.length} · ${plural(records.length, 'partida encerrada', 'partidas encerradas')} no grupo.',
                    key: const Key('achievements-summary'),
                  ),
                  if (mine.currentStreak > 1) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Você está há ${plural(mine.currentStreak, 'partida', 'partidas')} sem faltar.',
                      key: const Key('achievements-streak'),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text(
                    'Suas conquistas',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  for (final kind in AchievementKind.values) ...[
                    _AchievementTile(progress: mine[kind], timeZone: timeZone),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    'Conquistas da turma',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Integrantes ativos que já desbloquearam cada conquista, na ordem em que conseguiram.',
                  ),
                  const SizedBox(height: 12),
                  for (final kind in AchievementKind.values)
                    _TeamRow(kind: kind, names: _holders(kind, all, members)),
                ],
              );
            },
          ),
    );
  }

  List<String> _holders(
    AchievementKind kind,
    Map<String, MemberAchievements> all,
    List<GroupMember> members,
  ) {
    final holders =
        [
          for (final m in members)
            if (all[m.uid]?[kind].unlocked ?? false) (m, all[m.uid]![kind]),
        ]..sort((a, b) {
          final at = a.$2.unlockedAt, bt = b.$2.unlockedAt;
          if (at == null || bt == null) return a.$1.name.compareTo(b.$1.name);
          final byTime = at.compareTo(bt);
          return byTime != 0 ? byTime : a.$1.name.compareTo(b.$1.name);
        });
    return [
      for (final (m, _) in holders) m.uid == uid ? '${m.name} (você)' : m.name,
    ];
  }
}

class _AchievementTile extends StatelessWidget {
  const _AchievementTile({required this.progress, required this.timeZone});
  final AchievementProgress progress;
  final String timeZone;

  @override
  Widget build(BuildContext context) {
    final kind = progress.kind;
    final color = progress.unlocked
        ? achievementColor(kind)
        : AppColors.muted.withValues(alpha: .6);
    final detail = progress.unlocked
        ? [
            if (progress.unlockedAt != null)
              'Desde ${groupDate(progress.unlockedAt!, timeZone)}',
            if (progress.times > 1) plural(progress.times, 'vez', 'vezes'),
          ].join(' · ')
        : achievementProgressLabel(progress);
    return Semantics(
      label:
          '${kind.title}: ${progress.unlocked ? 'desbloqueada' : 'bloqueada'}',
      child: Card(
        key: Key('achievement-${kind.name}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: progress.unlocked ? .16 : .08),
                  border: Border.all(color: color.withValues(alpha: .7)),
                ),
                child: Icon(
                  progress.unlocked
                      ? achievementIcon(kind)
                      : Icons.lock_outline,
                  color: color,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      kind.description,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: AppColors.muted),
                    ),
                    const SizedBox(height: 8),
                    if (!progress.unlocked && kind.target > 1) ...[
                      // A marca já vem por extenso logo abaixo; a barra não
                      // repete a porcentagem no leitor de tela.
                      ExcludeSemantics(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: progress.fraction,
                            minHeight: 6,
                            color: achievementColor(kind),
                            backgroundColor: AppColors.border,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      detail,
                      key: Key('achievement-${kind.name}-detail'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: progress.unlocked ? color : AppColors.muted,
                        fontWeight: progress.unlocked ? FontWeight.w600 : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TeamRow extends StatelessWidget {
  const _TeamRow({required this.kind, required this.names});
  final AchievementKind kind;
  final List<String> names;

  @override
  Widget build(BuildContext context) => Padding(
    key: Key('achievement-team-${kind.name}'),
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              achievementIcon(kind),
              size: 18,
              color: achievementColor(kind),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${kind.title} · ${names.isEmpty ? 'ninguém ainda' : plural(names.length, 'pessoa', 'pessoas')}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ],
        ),
        if (names.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final name in names)
                Chip(label: Text(name), visualDensity: VisualDensity.compact),
            ],
          ),
        ],
      ],
    ),
  );
}
