/// Critério aplicado quando uma queda termina empatada.
enum TieRule {
  saemAmbos(
    'saem_ambos',
    'Saem os dois',
    'Os dois times vão para o fim da fila e entram os próximos.',
  ),
  menosTempo(
    'menos_tempo',
    'Fica quem entrou depois',
    'Permanece o time que está há menos tempo em quadra. Não conta como vitória.',
  ),
  penaltis(
    'penaltis',
    'Disputa de pênaltis',
    'O mesário informa quem venceu nos pênaltis; conta como vitória da queda.',
  );

  const TieRule(this.id, this.label, this.description);
  final String id, label, description;

  static TieRule fromId(String id) => values.firstWhere(
    (r) => r.id == id,
    orElse: () => throw FormatException('Critério de empate inválido: $id'),
  );
}

const rotationTeamIds = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J'];

/// Rodízio "quem ganha fica" com 3 a 10 equipes, espelhando `firestore.rules`.
///
/// `court` guarda os dois times em quadra (o mais antigo primeiro) e `since`
/// a queda em que cada um entrou. `base` é a quantidade de lances ativos no
/// início da queda: lances anteriores não podem mais ser desfeitos.
final class TeamRotation {
  const TeamRotation({
    required this.tieRule,
    required this.court,
    required this.since,
    required this.queue,
    this.round = 1,
    this.score = const [0, 0],
    this.roundStartMs = 0,
    this.base = 0,
    this.wins = const {},
    this.played = const {},
    this.conceded = const {},
    this.champion,
  });

  factory TeamRotation.initial(int teamCount, TieRule rule) {
    if (teamCount < 3 || teamCount > rotationTeamIds.length) {
      throw ArgumentError('O rodízio exige de 3 a 10 equipes.');
    }
    return TeamRotation(
      tieRule: rule,
      court: const ['A', 'B'],
      since: const [1, 1],
      queue: rotationTeamIds.sublist(2, teamCount),
    );
  }

  factory TeamRotation.fromMap(Map<String, dynamic> d) {
    List<T> list<T>(Object? v) => List<T>.from(v as List);
    Map<String, int> counts(Object? v) =>
        Map<String, dynamic>.from(v as Map? ?? {})
            .map((k, v) => MapEntry(k, v as int));
    return TeamRotation(
      tieRule: TieRule.fromId(d['criterio'] as String),
      court: list<String>(d['quadra']),
      since: list<int>(d['desde']),
      queue: list<String>(d['fila']),
      round: d['queda'] as int,
      score: list<int>(d['placar']),
      roundStartMs: d['inicioMs'] as int,
      base: d['base'] as int,
      wins: counts(d['vitorias']),
      played: counts(d['jogos']),
      conceded: counts(d['sofridos']),
      champion: d['campeao'] as String?,
    );
  }

  final TieRule tieRule;
  final List<String> court, queue;
  final List<int> since, score;
  final int round, roundStartMs, base;
  final Map<String, int> wins, played, conceded;
  final String? champion;

  List<String> get teams => [...court, ...queue];
  bool get tied => score[0] == score[1];
  bool get needsPenaltyWinner => tied && tieRule == TieRule.penaltis;
  bool onCourt(String team) => court.contains(team);
  int scoreOf(String team) {
    final i = court.indexOf(team);
    return i < 0 ? 0 : score[i];
  }

  Map<String, dynamic> toMap() => {
    'criterio': tieRule.id,
    'quadra': court,
    'desde': since,
    'fila': queue,
    'queda': round,
    'placar': score,
    'inicioMs': roundStartMs,
    'base': base,
    'vitorias': wins,
    'jogos': played,
    'sofridos': conceded,
    'campeao': champion,
  };

  /// Índice em `court` do time que permanece, ou -1 quando saem os dois.
  int stayingIndex({String? penaltyWinner}) {
    if (score[0] > score[1]) return 0;
    if (score[1] > score[0]) return 1;
    return switch (tieRule) {
      TieRule.penaltis => court.indexOf(penaltyWinner ?? ''),
      TieRule.menosTempo when since[0] != since[1] =>
        since[0] > since[1] ? 0 : 1,
      _ => -1,
    };
  }

  /// Time que permanece em quadra (o valor gravado na operação `queda`).
  String? stayingTeam({String? penaltyWinner}) {
    final i = stayingIndex(penaltyWinner: penaltyWinner);
    return i < 0 ? null : court[i];
  }

  TeamRotation withGoal(String team, int sign) {
    final i = court.indexOf(team);
    if (i < 0) throw StateError('O Time $team não está em quadra.');
    final next = [...score]..[i] += sign;
    if (next[i] < 0) throw StateError('Placar da queda inválido.');
    return _copy(score: next);
  }

  /// Encerra a queda atual e coloca o próximo time da fila em quadra.
  TeamRotation next({
    String? penaltyWinner,
    required int elapsedMs,
    required int activeEvents,
  }) {
    if (needsPenaltyWinner && !court.contains(penaltyWinner)) {
      throw StateError('Informe quem venceu nos pênaltis.');
    }
    if (elapsedMs < roundStartMs) {
      throw StateError('O cronômetro voltou antes do início da queda.');
    }
    if (round >= 500) throw StateError('Limite de quedas atingido.');
    final w = stayingIndex(penaltyWinner: penaltyWinner);
    final decisive = !tied || tieRule == TieRule.penaltis;
    final List<String> nextCourt, nextQueue;
    final List<int> nextSince;
    final nextWins = Map<String, int>.of(wins);
    if (w >= 0) {
      nextCourt = [court[w], queue.first];
      nextSince = [since[w], round + 1];
      nextQueue = [...queue.skip(1), court[1 - w]];
      if (decisive) nextWins[court[w]] = (wins[court[w]] ?? 0) + 1;
    } else {
      final line = [...queue, ...court];
      nextCourt = line.sublist(0, 2);
      nextSince = [round + 1, round + 1];
      nextQueue = line.sublist(2);
    }
    return TeamRotation(
      tieRule: tieRule,
      court: nextCourt,
      since: nextSince,
      queue: nextQueue,
      round: round + 1,
      score: const [0, 0],
      roundStartMs: elapsedMs,
      base: activeEvents,
      wins: nextWins,
      played: {
        ...played,
        court[0]: (played[court[0]] ?? 0) + 1,
        court[1]: (played[court[1]] ?? 0) + 1,
      },
      conceded: {
        ...conceded,
        court[0]: (conceded[court[0]] ?? 0) + score[1],
        court[1]: (conceded[court[1]] ?? 0) + score[0],
      },
    );
  }

  /// Único time com mais quedas vencidas; empate no topo não tem campeão.
  String? get leader {
    final best = wins.values.fold<int>(0, (a, b) => a > b ? a : b);
    if (best == 0) return null;
    final top = wins.entries.where((e) => e.value == best).toList();
    return top.length == 1 ? top.single.key : null;
  }

  TeamRotation finished() =>
      _copy(champion: leader, clearChampion: leader == null);

  /// Gols sofridos no dia, incluindo a queda em andamento.
  int concededBy(String team) {
    final i = court.indexOf(team);
    return (conceded[team] ?? 0) + (i < 0 ? 0 : score[1 - i]);
  }

  bool won(String team) => champion == team;

  /// Zero gols sofridos exige ao menos uma queda encerrada.
  bool cleanSheet(String team) =>
      (played[team] ?? 0) > 0 && concededBy(team) == 0;

  TeamRotation _copy({
    List<int>? score,
    String? champion,
    bool clearChampion = false,
  }) => TeamRotation(
    tieRule: tieRule,
    court: court,
    since: since,
    queue: queue,
    round: round,
    score: score ?? this.score,
    roundStartMs: roundStartMs,
    base: base,
    wins: wins,
    played: played,
    conceded: conceded,
    champion: clearChampion ? null : champion ?? this.champion,
  );
}
