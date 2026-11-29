/// Quantas vezes cada dupla jogou no mesmo time nas últimas partidas do grupo.
///
/// O sorteio usa essa contagem para separar as "panelinhas": entre divisões
/// de força praticamente igual, prefere a que repete menos duplas.
final class TeammateHistory {
  const TeammateHistory._(this._counts, this.matches);

  /// Sem partidas anteriores: o sorteio fica igual ao de sempre.
  static const empty = TeammateHistory._({}, 0);

  /// Partidas recentes consideradas pelo sorteio.
  static const recentMatches = 5;

  /// Cada partida é um mapa `uid → time`. Jogadores sem time são ignorados.
  factory TeammateHistory.fromLineups(Iterable<Map<String, String>> lineups) {
    final counts = <String, int>{};
    var matches = 0;
    for (final lineup in lineups) {
      matches++;
      final byTeam = <String, List<String>>{};
      for (final entry in lineup.entries) {
        if (entry.value.isEmpty) continue;
        (byTeam[entry.value] ??= []).add(entry.key);
      }
      for (final team in byTeam.values) {
        team.sort();
        for (var i = 0; i < team.length; i++) {
          for (var j = i + 1; j < team.length; j++) {
            final key = pairKey(team[i], team[j]);
            counts[key] = (counts[key] ?? 0) + 1;
          }
        }
      }
    }
    return TeammateHistory._(Map.unmodifiable(counts), matches);
  }

  final Map<String, int> _counts;
  final int matches;

  bool get isEmpty => _counts.isEmpty;

  static String pairKey(String a, String b) =>
      a.compareTo(b) < 0 ? '$a|$b' : '$b|$a';

  /// Vezes em que `a` e `b` jogaram juntos.
  int together(String a, String b) => a == b ? 0 : _counts[pairKey(a, b)] ?? 0;

  /// Repetições de dupla numa divisão: soma, para cada dupla do mesmo time,
  /// as vezes em que ela já jogou junta.
  int repeatsIn(Iterable<({String uid, String team})> players) {
    final byTeam = <String, List<String>>{};
    for (final p in players) {
      if (p.team.isEmpty) continue;
      (byTeam[p.team] ??= []).add(p.uid);
    }
    var total = 0;
    for (final team in byTeam.values) {
      for (var i = 0; i < team.length; i++) {
        for (var j = i + 1; j < team.length; j++) {
          total += together(team[i], team[j]);
        }
      }
    }
    return total;
  }

  /// Mapa enviado ao isolate do sorteio.
  Map<String, int> toMap() => _counts;
  factory TeammateHistory.fromMap(Map<String, int> counts, {int matches = 0}) =>
      TeammateHistory._(Map.unmodifiable(counts), matches);
}
