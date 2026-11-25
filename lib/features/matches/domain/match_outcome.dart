import 'team_rotation.dart';

/// Resultado de uma partida encerrada para vitória e gols sofridos por time.
///
/// Partidas sem rodízio comparam o placar A × B (outros times não vencem e
/// não sofrem gols, como nas regras). Com rodízio, vence o campeão do dia.
final class MatchOutcome {
  const MatchOutcome({
    required this.scoreA,
    required this.scoreB,
    this.rotation,
  });

  factory MatchOutcome.fromGame(Map<String, dynamic> game) {
    final rotation = game['rodizio'];
    return MatchOutcome(
      scoreA: game['placarA'] as int? ?? 0,
      scoreB: game['placarB'] as int? ?? 0,
      rotation: rotation is Map
          ? TeamRotation.fromMap(Map<String, dynamic>.from(rotation))
          : null,
    );
  }

  final int scoreA, scoreB;
  final TeamRotation? rotation;

  bool won(String team) =>
      rotation?.won(team) ??
      (team == 'A' ? scoreA > scoreB : (team == 'B' ? scoreB > scoreA : false));

  int conceded(String team) =>
      rotation?.concededBy(team) ??
      (team == 'A' ? scoreB : (team == 'B' ? scoreA : 0));

  bool cleanSheet(String team) =>
      rotation?.cleanSheet(team) ?? conceded(team) == 0;

  /// Quedas encerradas que o time jogou; `null` sem rodízio.
  int? roundsPlayed(String team) =>
      rotation == null ? null : rotation!.played[team] ?? 0;

  /// Quedas que o time venceu; `null` sem rodízio.
  int? roundsWon(String team) =>
      rotation == null ? null : rotation!.wins[team] ?? 0;
}
