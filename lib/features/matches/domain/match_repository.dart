enum MatchStatus { aberta, emAndamento, finalizada }

final class FootballMatch {
  const FootballMatch({
    required this.id,
    required this.groupId,
    required this.startsAt,
    required this.maxPlayers,
    required this.maxGoalkeepers,
    required this.status,
  });

  final String id;
  final String groupId;
  final DateTime startsAt;
  final int maxPlayers;
  final int maxGoalkeepers;
  final MatchStatus status;
}

abstract interface class MatchRepository {
  Future<List<FootballMatch>> listMatches(String groupId);
}
