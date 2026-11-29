import 'group_ranking.dart';

/// Como uma conquista é medida.
enum AchievementScope {
  /// Soma de todas as partidas no grupo (gols, vitórias, partidas).
  total,

  /// Marca numa mesma partida; pode acontecer várias vezes.
  perMatch,

  /// Partidas seguidas.
  streak,
}

/// Conquistas de cada integrante, calculadas no aparelho a partir das súmulas
/// encerradas do grupo (as mesmas do ranking, de todas as temporadas). Não há
/// escrita nova: nada pode ser forjado além do que as regras já protegem.
enum AchievementKind {
  firstGoal(
    title: 'Primeiro gol',
    description: 'Marque o seu primeiro gol no grupo.',
    target: 1,
    scope: AchievementScope.total,
    unit: ('gol', 'gols'),
  ),
  firstWin(
    title: 'Primeira vitória',
    description: 'Vença a sua primeira partida no grupo.',
    target: 1,
    scope: AchievementScope.total,
    unit: ('vitória', 'vitórias'),
  ),
  allRounder(
    title: 'Faz tudo',
    description: 'Faça gol e dê assistência numa mesma partida.',
    target: 2,
    scope: AchievementScope.perMatch,
    unit: ('participação', 'participações'),
  ),
  hatTrick(
    title: 'Hat-trick',
    description: 'Marque 3 gols ou mais numa mesma partida.',
    target: 3,
    scope: AchievementScope.perMatch,
    unit: ('gol', 'gols'),
  ),
  poker(
    title: 'Poker',
    description: 'Marque 4 gols ou mais numa mesma partida.',
    target: 4,
    scope: AchievementScope.perMatch,
    unit: ('gol', 'gols'),
  ),
  playmaker(
    title: 'Garçom',
    description: 'Dê 3 assistências ou mais numa mesma partida.',
    target: 3,
    scope: AchievementScope.perMatch,
    unit: ('assistência', 'assistências'),
  ),
  wall(
    title: 'Muralha',
    description: 'Faça 10 defesas ou mais numa mesma partida.',
    target: 10,
    scope: AchievementScope.perMatch,
    unit: ('defesa', 'defesas'),
  ),
  cleanSheet(
    title: 'Paredão',
    description: 'Termine uma partida no gol sem sofrer nenhum gol.',
    target: 1,
    scope: AchievementScope.perMatch,
    unit: ('jogo sem sofrer gol', 'jogos sem sofrer gol'),
  ),
  rotationChampion(
    title: 'Rei da quadra',
    description: 'Seja campeão do dia num rodízio "quem ganha fica".',
    target: 1,
    scope: AchievementScope.perMatch,
    unit: ('título', 'títulos'),
  ),
  fiveInARow(
    title: '5 jogos seguidos',
    description: 'Jogue 5 partidas seguidas do grupo, sem faltar a nenhuma.',
    target: 5,
    scope: AchievementScope.streak,
    unit: ('partida', 'partidas'),
  ),
  tenInARow(
    title: '10 jogos seguidos',
    description: 'Jogue 10 partidas seguidas do grupo, sem faltar a nenhuma.',
    target: 10,
    scope: AchievementScope.streak,
    unit: ('partida', 'partidas'),
  ),
  winStreak(
    title: 'Embalado',
    description: 'Vença 5 partidas seguidas das que você jogou.',
    target: 5,
    scope: AchievementScope.streak,
    unit: ('vitória', 'vitórias'),
  ),
  goals25(
    title: 'Goleador',
    description: 'Chegue a 25 gols no grupo.',
    target: 25,
    scope: AchievementScope.total,
    unit: ('gol', 'gols'),
  ),
  games25(
    title: 'Veterano',
    description: 'Chegue a 25 partidas jogadas no grupo.',
    target: 25,
    scope: AchievementScope.total,
    unit: ('partida', 'partidas'),
  );

  const AchievementKind({
    required this.title,
    required this.description,
    required this.target,
    required this.scope,
    required this.unit,
  });
  final String title, description;

  /// Marca que desbloqueia: gols, vitórias, partidas seguidas etc.
  final int target;
  final AchievementScope scope;

  /// Singular e plural do que é medido, para o progresso.
  final (String, String) unit;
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

  /// Partidas em que a marca aconteceu (só nas medidas por partida).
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

/// Contadores de uma pessoa enquanto as partidas são percorridas.
final class _Tally {
  int goals = 0, wins = 0, games = 0, presence = 0, winRun = 0;
  final best = <AchievementKind, int>{};
  final times = <AchievementKind, int>{};
  final unlocked = <AchievementKind, GroupMatchRecord>{};
}

abstract final class Achievements {
  /// Conquistas por integrante. As partidas são ordenadas pelo encerramento.
  /// A sequência de presença zera quando a pessoa falta; a de vitórias,
  /// quando ela perde ou empata (faltar não interrompe).
  static Map<String, MemberAchievements> calculate(
    Iterable<GroupMatchRecord> matches,
  ) {
    final ordered = GroupMatchRecord.byFinish(matches);
    final tallies = <String, _Tally>{};

    for (final match in ordered) {
      final present = <String>{};
      final outcome = match.outcome;
      for (final p in match.players) {
        if (!present.add(p.uid)) continue;
        final t = tallies.putIfAbsent(p.uid, _Tally.new);
        final won = outcome.won(p.team);
        t.goals += p.goals;
        t.games++;
        t.presence++;
        if (won) {
          t.wins++;
          t.winRun++;
        } else {
          t.winRun = 0;
        }
        final values = <AchievementKind, int>{
          AchievementKind.firstGoal: t.goals,
          AchievementKind.firstWin: t.wins,
          AchievementKind.allRounder:
              (p.goals > 0 ? 1 : 0) + (p.assists > 0 ? 1 : 0),
          AchievementKind.hatTrick: p.goals,
          AchievementKind.poker: p.goals,
          AchievementKind.playmaker: p.assists,
          AchievementKind.wall: p.saves,
          // No rodízio, o time que não jogou nenhuma queda não conta.
          AchievementKind.cleanSheet:
              p.position == 'goleiro' && outcome.cleanSheet(p.team) ? 1 : 0,
          AchievementKind.rotationChampion: match.rotation != null && won
              ? 1
              : 0,
          AchievementKind.fiveInARow: t.presence,
          AchievementKind.tenInARow: t.presence,
          AchievementKind.winStreak: t.winRun,
          AchievementKind.goals25: t.goals,
          AchievementKind.games25: t.games,
        };
        for (final MapEntry(key: kind, :value) in values.entries) {
          if (value > (t.best[kind] ?? 0)) t.best[kind] = value;
          if (value < kind.target) continue;
          t.unlocked.putIfAbsent(kind, () => match);
          if (kind.scope == AchievementScope.perMatch) {
            t.times[kind] = (t.times[kind] ?? 0) + 1;
          }
        }
      }
      for (final MapEntry(key: uid, value: t) in tallies.entries) {
        if (!present.contains(uid)) t.presence = 0;
      }
    }

    return {
      for (final MapEntry(key: uid, value: t) in tallies.entries)
        uid: MemberAchievements(
          uid: uid,
          currentStreak: t.presence,
          items: {
            for (final kind in AchievementKind.values)
              kind: AchievementProgress(
                kind: kind,
                unlockedAt: t.unlocked[kind]?.finishedAt,
                unlockedInMatch: t.unlocked[kind]?.matchId,
                times: t.times[kind] ?? 0,
                best: (t.best[kind] ?? 0).clamp(0, kind.target),
              ),
          },
        ),
    };
  }
}
