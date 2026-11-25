import 'group_ranking.dart';

/// Destaque registrado no Hall da Fama ao encerrar uma temporada.
final class SeasonHighlight {
  const SeasonHighlight({
    required this.uid,
    required this.name,
    required this.value,
  });

  factory SeasonHighlight.fromMap(Map<String, dynamic> d) => SeasonHighlight(
    uid: d['uid'] as String,
    name: d['nome'] as String,
    value: d['valor'] as int,
  );

  final String uid, name;
  final int value;

  Map<String, dynamic> toMap() => {'uid': uid, 'nome': name, 'valor': value};
}

/// Temporada encerrada, imutável no Firestore.
final class HallOfFameSeason {
  const HallOfFameSeason({
    required this.number,
    required this.name,
    required this.startedAt,
    required this.endedAt,
    required this.matches,
    this.scorer,
    this.assister,
    this.keeper,
    this.winner,
  });

  factory HallOfFameSeason.fromMap(
    Map<String, dynamic> d, {
    required DateTime startedAt,
    required DateTime endedAt,
  }) {
    final h = Map<String, dynamic>.from(d['destaques'] as Map);
    SeasonHighlight? read(String key) => h[key] is Map
        ? SeasonHighlight.fromMap(Map<String, dynamic>.from(h[key] as Map))
        : null;
    return HallOfFameSeason(
      number: d['numero'] as int,
      name: d['nome'] as String,
      startedAt: startedAt,
      endedAt: endedAt,
      matches: d['partidas'] as int,
      scorer: read('artilheiro'),
      assister: read('garcom'),
      keeper: read('paredao'),
      winner: read('vitorias'),
    );
  }

  final int number, matches;
  final String name;
  final DateTime startedAt, endedAt;
  final SeasonHighlight? scorer, assister, keeper, winner;

  bool get hasHighlights =>
      scorer != null || assister != null || keeper != null || winner != null;

  /// Campeões da temporada a partir do ranking calculado para ela.
  static Map<String, dynamic> highlightsFrom(GroupRanking ranking) {
    SeasonHighlight? first(
      List<GroupMemberPerformance> list,
      int Function(GroupMemberPerformance) value,
    ) {
      if (list.isEmpty || value(list.first) <= 0) return null;
      final p = list.first;
      return SeasonHighlight(uid: p.uid, name: p.name, value: value(p));
    }

    return {
      'artilheiro': first(ranking.topScorers, (p) => p.goals)?.toMap(),
      'garcom': first(ranking.topAssists, (p) => p.assists)?.toMap(),
      // Paredão registra defesas; sem defesas não há destaque gravado.
      'paredao': first(ranking.topGoalkeepers, (p) => p.saves)?.toMap(),
      'vitorias': first(ranking.topWinners, (p) => p.wins)?.toMap(),
    };
  }
}
