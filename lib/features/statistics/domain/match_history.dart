import '../../cards/domain/player_career.dart';
import '../../matches/domain/mvp_vote.dart';

/// Resultado já aplicado à carta; a data representa o registro da evolução.
final class MatchHistoryEntry {
  const MatchHistoryEntry({
    required this.id,
    required this.uid,
    required this.groupId,
    required this.matchId,
    required this.recordedAt,
    required this.before,
    required this.after,
  });

  final String id, uid, groupId, matchId;
  final DateTime recordedAt;
  final PlayerCareer before, after;

  int get goals => after.goals - before.goals;
  int get assists => after.assists - before.assists;
  int get saves => after.saves - before.saves;
  bool get won => after.wins > before.wins;
  Map<String, int> get earnedXp => {
    for (final key in PlayerCareer.keys)
      key:
          PlayerCareer.baseXp(after.attributes.toMap()[key]!) +
          (after.progress[key] ?? 0) -
          PlayerCareer.baseXp(before.attributes.toMap()[key]!) -
          (before.progress[key] ?? 0),
  };

  factory MatchHistoryEntry.fromMap(
    String id,
    Map<String, dynamic> data, {
    required DateTime recordedAt,
  }) {
    String identifier(String key) {
      final value = data[key];
      if (value is! String || value.isEmpty || value.contains('/')) {
        throw const FormatException('Registro de partida inválido.');
      }
      return value;
    }

    PlayerCareer career(String key) {
      final value = data[key];
      if (value is! Map) {
        throw const FormatException('Registro de partida inválido.');
      }
      return PlayerCareer.fromMap(Map<String, dynamic>.from(value));
    }

    final entry = MatchHistoryEntry(
      id: id,
      uid: identifier('uid'),
      groupId: identifier('groupId'),
      matchId: identifier('matchId'),
      recordedAt: recordedAt,
      before: career('antes'),
      after: career('depois'),
    );
    final wins = entry.after.wins - entry.before.wins;
    if (entry.after.games != entry.before.games + 1 ||
        entry.after.version != entry.before.version + 1 ||
        [entry.goals, entry.assists, entry.saves].any((v) => v < 0) ||
        wins < 0 ||
        wins > 1 ||
        entry.earnedXp.values.any((v) => v < 0)) {
      throw const FormatException('Registro de partida inconsistente.');
    }
    return entry;
  }
}

final class MatchHistoryPage {
  const MatchHistoryPage({
    required this.entries,
    this.nextResultId,
    this.mvpAwards = const {},
  });
  final List<MatchHistoryEntry> entries;
  final String? nextResultId;

  /// Selos de craque das partidas desta página, por partida.
  final Map<String, MvpHistoryAward> mvpAwards;
}

abstract interface class MatchHistoryRepository {
  static const pageSize = 20;
  Future<MatchHistoryPage> loadPage({String? afterResultId});
}
