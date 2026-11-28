import 'dart:async';

import 'package:where_is_fut/features/groups/domain/weekly_match.dart';
import 'package:where_is_fut/features/matches/domain/match_repository.dart';

class FakeMatches implements MatchRepository {
  FakeMatches(this.uid);
  final String uid;
  final records = <String, FootballMatch>{};
  final rosters = <String, List<AttendanceEntry>>{};
  final _changes = StreamController<void>.broadcast();
  final confirmationIds = <String>[];
  final cancellationIds = <String>[];
  Future<AttendanceResult> Function()? confirmOverride;
  int creates = 0;
  void publish(FootballMatch match, List<AttendanceEntry> entries) {
    records[match.id] = match;
    rosters[match.id] = entries;
    _changes.add(null);
  }

  @override
  Future<List<FootballMatch>> listMatches(String groupId) async =>
      records.values.where((match) => match.groupId == groupId).toList();
  @override
  Stream<List<FootballMatch>> watchMatches(String groupId) async* {
    yield await listMatches(groupId);
    yield* _changes.stream.asyncMap((_) => listMatches(groupId));
  }

  @override
  Stream<FootballMatch> watchMatch(String groupId, String matchId) async* {
    yield records[matchId]!;
    yield* _changes.stream.map((_) => records[matchId]!);
  }

  @override
  Stream<List<AttendanceEntry>> watchAttendance(
    String groupId,
    String matchId,
  ) async* {
    yield rosters[matchId] ?? [];
    yield* _changes.stream.map((_) => rosters[matchId] ?? []);
  }

  @override
  Future<String> createMatch(
    String groupId,
    MatchDraft draft, {
    required String operationId,
  }) async {
    creates++;
    publish(
      FootballMatch(
        id: operationId,
        groupId: groupId,
        startsAt: draft.startsAt,
        maxPlayers: draft.maxPlayers,
        maxGoalkeepers: draft.maxGoalkeepers,
        status: MatchStatus.aberta,
      ),
      [],
    );
    return operationId;
  }

  /// Ocorrências pedidas; a partida só nasce na primeira vez, como a
  /// transação que marca a semana no grupo.
  final weeklyCalls = <WeeklyOccurrence>[];
  Object? weeklyError;
  int weeklyPlayers = 14, weeklyKeepers = 2;
  @override
  Future<String?> ensureWeeklyMatch(
    String groupId,
    WeeklyOccurrence occurrence,
  ) async {
    weeklyCalls.add(occurrence);
    if (weeklyError case final error?) throw error;
    if (weeklyCalls.where((o) => o.key == occurrence.key).length > 1) {
      return null;
    }
    publish(
      FootballMatch(
        id: occurrence.matchId,
        groupId: groupId,
        startsAt: occurrence.startsAt,
        maxPlayers: weeklyPlayers,
        maxGoalkeepers: weeklyKeepers,
        status: MatchStatus.aberta,
      ),
      [],
    );
    return occurrence.matchId;
  }

  final edits = <String, MatchDraft>{};
  final deletions = <String>[];
  @override
  Future<void> updateMatch(
    String groupId,
    String matchId,
    MatchDraft draft,
  ) async {
    final old = records[matchId]!;
    edits[matchId] = draft;
    publish(
      FootballMatch(
        id: matchId,
        groupId: groupId,
        startsAt: draft.startsAt,
        maxPlayers: draft.maxPlayers,
        maxGoalkeepers: draft.maxGoalkeepers,
        status: old.status,
        confirmedPlayers: old.confirmedPlayers,
        confirmedGoalkeepers: old.confirmedGoalkeepers,
        rosterVersion: old.rosterVersion,
      ),
      rosters[matchId] ?? [],
    );
  }

  @override
  Future<void> deleteMatch(String groupId, String matchId) async {
    deletions.add(matchId);
    records.remove(matchId);
    rosters.remove(matchId);
    _changes.add(null);
  }

  @override
  Future<AttendanceResult> confirm(
    String groupId,
    String matchId, {
    required String operationId,
  }) async {
    confirmationIds.add(operationId);
    if (confirmOverride != null) return confirmOverride!();
    publish(records[matchId]!, [
      AttendanceEntry(
        uid: uid,
        status: AttendanceStatus.confirmado,
        category: SpotCategory.linha,
        order: 1,
      ),
    ]);
    return const AttendanceResult(
      status: AttendanceStatus.confirmado,
      promotedCount: 0,
    );
  }

  @override
  Future<AttendanceResult> cancel(
    String groupId,
    String matchId, {
    required String operationId,
  }) async {
    cancellationIds.add(operationId);
    publish(records[matchId]!, []);
    return const AttendanceResult(
      status: AttendanceStatus.cancelado,
      promotedCount: 0,
    );
  }

  @override
  Future<int> promote(
    String groupId,
    String matchId,
    SpotCategory category, {
    required String operationId,
  }) async => 1;
  Future<void> close() => _changes.close();
}
