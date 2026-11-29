import 'group_ranking.dart';

/// Conquistas de cada integrante, calculadas no aparelho a partir das súmulas
/// encerradas do grupo (as mesmas do ranking, de todas as temporadas). Não há
/// escrita nova: nada pode ser forjado além do que as regras já protegem.
enum AchievementKind {
  firstGoal(
    title: 'Primeiro gol',
    description: 'Marque o seu primeiro gol no grupo.',
    target: 1,
  ),
  hatTrick(
    title: 'Hat-trick',
    description: 'Marque 3 gols ou mais numa mesma partida.',
    target: 3,
  ),
  tenInARow(
    title: '10 jogos seguidos',
    description: 'Jogue 10 partidas seguidas do grupo, sem faltar a nenhuma.',
    target: 10,
  ),
  cleanSheet(
    title: 'Paredão',
    description: 'Termine uma partida no gol sem sofrer nenhum gol.',
    target: 1,
  );

  const AchievementKind({
    required this.title,
    required this.description,
    required this.target,
  });
  final String title, description;

  /// Quanto falta medir para desbloquear: gols, gols numa partida, partidas
  /// seguidas ou jogos sem sofrer gol.
  final int target;
}

final class AchievementProgress {
  const AchievementProgress({
    required this.kind,
    this.unlockedAt,
    this.unlockedInMatch,
    this.times = 0,
    this.best = 0,
  });
  final AchievementKind kind;

  /// Partida (e horário de encerramento) em que a conquista saiu.
  final DateTime? unlockedAt;
  final String? unlockedInMatch;

  /// Quantas vezes aconteceu: partidas com hat-trick, jogos sem sofrer gol.
  final int times;

  /// Melhor marca até agora, limitada ao alvo, para a barra de progresso.
  final int best;

  bool get unlocked => unlockedInMatch != null;
  double get fraction => unlocked ? 1 : best / kind.target;
}

final class MemberAchievements {
  const MemberAchievements({
    required this.uid,
    required this.items,
    this.currentStreak = 0,
  });
  final String uid;
  final Map<AchievementKind, AchievementProgress> items;

  /// Partidas seguidas até a última encerrada do grupo.
  final int currentStreak;

  static MemberAchievements none(String uid) => MemberAchievements(
    uid: uid,
    items: {
      for (final k in AchievementKind.values) k: AchievementProgress(kind: k),
    },
  );

  AchievementProgress operator [](AchievementKind kind) => items[kind]!;
  int get unlockedCount => items.values.where((a) => a.unlocked).length;
}

abstract final class Achievements {
  /// Conquistas por integrante. As partidas são ordenadas pelo encerramento;
  /// a sequência de jogos conta só as partidas desde a primeira da pessoa.
  static Map<String, MemberAchievements> calculate(
    Iterable<GroupMatchRecord> matches,
  ) {
    final ordered = GroupMatchRecord.byFinish(matches);
    final goals = <String, int>{},
        bestGoals = <String, int>{},
        hatTricks = <String, int>{},
        cleanSheets = <String, int>{},
        streak = <String, int>{},
        bestStreak = <String, int>{};
    final unlocked = <String, Map<AchievementKind, GroupMatchRecord>>{};
    void unlock(String uid, AchievementKind kind, GroupMatchRecord match) =>
        (unlocked[uid] ??= {}).putIfAbsent(kind, () => match);

    for (final match in ordered) {
      final present = <String>{};
      final outcome = match.outcome;
      for (final p in match.players) {
        if (!present.add(p.uid)) continue;
        final uid = p.uid;
        goals[uid] = (goals[uid] ?? 0) + p.goals;
        if (p.goals > (bestGoals[uid] ?? 0)) bestGoals[uid] = p.goals;
        if (p.goals >= 1) unlock(uid, AchievementKind.firstGoal, match);
        if (p.goals >= AchievementKind.hatTrick.target) {
          hatTricks[uid] = (hatTricks[uid] ?? 0) + 1;
          unlock(uid, AchievementKind.hatTrick, match);
        }
        // No rodízio, o time que não jogou nenhuma queda não conta.
        if (p.position == 'goleiro' && outcome.cleanSheet(p.team)) {
          cleanSheets[uid] = (cleanSheets[uid] ?? 0) + 1;
          unlock(uid, AchievementKind.cleanSheet, match);
        }
        final run = (streak[uid] ?? 0) + 1;
        streak[uid] = run;
        if (run > (bestStreak[uid] ?? 0)) bestStreak[uid] = run;
        if (run >= AchievementKind.tenInARow.target) {
          unlock(uid, AchievementKind.tenInARow, match);
        }
      }
      for (final uid in streak.keys) {
        if (!present.contains(uid)) streak[uid] = 0;
      }
    }

    final result = <String, MemberAchievements>{};
    for (final uid in streak.keys) {
      AchievementProgress item(
        AchievementKind kind,
        int best, [
        int times = 0,
      ]) {
        final match = unlocked[uid]?[kind];
        return AchievementProgress(
          kind: kind,
          unlockedAt: match?.finishedAt,
          unlockedInMatch: match?.matchId,
          times: times,
          best: best.clamp(0, kind.target),
        );
      }

      result[uid] = MemberAchievements(
        uid: uid,
        currentStreak: streak[uid] ?? 0,
        items: {
          AchievementKind.firstGoal: item(
            AchievementKind.firstGoal,
            goals[uid] ?? 0,
          ),
          AchievementKind.hatTrick: item(
            AchievementKind.hatTrick,
            bestGoals[uid] ?? 0,
            hatTricks[uid] ?? 0,
          ),
          AchievementKind.tenInARow: item(
            AchievementKind.tenInARow,
            bestStreak[uid] ?? 0,
          ),
          AchievementKind.cleanSheet: item(
            AchievementKind.cleanSheet,
            cleanSheets[uid] ?? 0,
            cleanSheets[uid] ?? 0,
          ),
        },
      );
    }
    return result;
  }
}
