import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:where_is_fut/features/cards/domain/player_career.dart';
import 'package:where_is_fut/features/matches/data/live_match_store.dart';
import 'package:where_is_fut/features/matches/domain/balanced_team_draw.dart';
import 'package:where_is_fut/features/matches/domain/live_match_models.dart';
import 'package:where_is_fut/features/matches/domain/match_evolution_engine.dart';

class MemoryLiveStore implements LiveMatchStore {
  Map<String, dynamic>? data;
  @override
  Future<Map<String, dynamic>?> load() async => data == null
      ? null
      : jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
  @override
  Future<void> save(Map<String, dynamic> value) async {
    data = jsonDecode(jsonEncode(value)) as Map<String, dynamic>;
  }
}

class FakeLiveMatches implements LiveMatchRepository {
  FakeLiveMatches(this.now) {
    state = LiveMatchState(
      status: 'em_andamento',
      drawId: 'draw',
      rosterVersion: 4,
      controllerUid: 'owner',
      startedAt: now().subtract(const Duration(minutes: 20)),
      clockAt: now(),
      running: true,
    );
  }
  final DateTime Function() now;
  late LiveMatchState state;
  bool delayEventSnapshots = false;
  bool offline = false, loseRecordReply = false, loseFinishReply = false;
  Completer<void>? recordGate;
  final _stateChanges = StreamController<LiveMatchState>.broadcast(),
      _eventChanges = StreamController<List<LiveAction>>.broadcast();
  final List<LiveAction> journal = [];
  final clockOps = <String>{}, finishOps = <String>{};
  final careers = <String, PlayerCareer>{},
      results = <String, EvolutionReceipt>{};
  final List<TeamPlayer> roster = [
    const TeamPlayer(uid: 'owner', name: 'Dono', position: 'ala', team: 'A'),
    const TeamPlayer(uid: 'a2', name: 'Parceiro', position: 'fixo', team: 'A'),
    const TeamPlayer(uid: 'b1', name: 'Rival', position: 'pivo', team: 'B'),
    const TeamPlayer(
      uid: 'b2',
      name: 'Goleiro',
      position: 'goleiro',
      team: 'B',
    ),
  ];
  void network() {
    if (offline) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'offline',
      );
    }
  }

  void update({
    String? status,
    bool? running,
    int? elapsedMs,
    List<String>? applied,
  }) {
    state = LiveMatchState(
      status: status ?? state.status,
      drawId: state.drawId,
      rosterVersion: state.rosterVersion,
      controllerUid: state.controllerUid,
      startedAt: state.startedAt,
      clockAt: now(),
      running: running ?? state.running,
      elapsedMs: elapsedMs ?? state.elapsedAt(now()),
      version: state.version + 1,
      scoreA: journal
          .where(
            (e) =>
                e.type == LiveActionType.gol && e.team == 'A' && !e.cancelled,
          )
          .length,
      scoreB: journal
          .where(
            (e) =>
                e.type == LiveActionType.gol && e.team == 'B' && !e.cancelled,
          )
          .length,
      activeEvents: journal
          .where(
            (e) =>
                [
                  LiveActionType.gol,
                  LiveActionType.assistencia,
                  LiveActionType.defesa,
                ].contains(e.type) &&
                !e.cancelled,
          )
          .map((e) => e.id)
          .toList(),
      eventCount: journal.length,
      applied: applied ?? state.applied,
    );
    _stateChanges.add(state);
    if (!delayEventSnapshots) _eventChanges.add(List.of(journal));
  }

  @override
  Stream<LiveMatchState> watch(String g, String m) async* {
    yield state;
    yield* _stateChanges.stream;
  }

  @override
  Stream<List<LiveAction>> watchEvents(String g, String m) async* {
    yield List.of(journal);
    yield* _eventChanges.stream;
  }

  @override
  Stream<List<TeamPlayer>> watchPlayers(String g, String m, String d) =>
      Stream.value(roster);
  @override
  Future<LiveMatchState> read(String g, String m) async {
    network();
    return state;
  }

  @override
  Future<void> syncClock(
    String g,
    String m, {
    required String operationId,
    required int elapsedMs,
    required bool running,
  }) async {
    network();
    if (!clockOps.add(operationId)) return;
    update(running: running, elapsedMs: elapsedMs);
  }

  @override
  Future<void> record(String g, String m, LiveAction a) async {
    network();
    if (recordGate != null) await recordGate!.future;
    network();
    if (journal.any((e) => e.id == a.id)) return;
    if (state.status != 'em_andamento') throw StateError('Partida encerrada.');
    journal.add(a);
    if (a.type == LiveActionType.assistencia) {
      final i = journal.indexWhere((e) => e.id == a.goalId), e = journal[i];
      journal[i] = LiveAction(
        id: e.id,
        type: e.type,
        elapsedMs: e.elapsedMs,
        playerId: e.playerId,
        team: e.team,
        assistId: a.id,
      );
    }
    if (a.type == LiveActionType.anular) {
      final i = journal.indexWhere((e) => e.id == a.targetId), e = journal[i];
      journal[i] = LiveAction(
        id: e.id,
        type: e.type,
        elapsedMs: e.elapsedMs,
        playerId: e.playerId,
        team: e.team,
        goalId: e.goalId,
        cancelled: true,
        assistId: e.assistId,
      );
      if (e.type == LiveActionType.assistencia) {
        final j = journal.indexWhere((a) => a.id == e.goalId),
            goal = journal[j];
        journal[j] = LiveAction(
          id: goal.id,
          type: goal.type,
          elapsedMs: goal.elapsedMs,
          playerId: goal.playerId,
          team: goal.team,
        );
      }
    }
    update();
    if (loseRecordReply) {
      loseRecordReply = false;
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    }
  }

  @override
  Future<void> finish(
    String g,
    String m, {
    required String operationId,
    required int elapsedMs,
  }) async {
    network();
    if (!finishOps.add(operationId)) return;
    update(status: 'finalizada', running: false, elapsedMs: elapsedMs);
    if (loseFinishReply) {
      loseFinishReply = false;
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    }
  }

  @override
  Future<EvolutionReceipt> applyResult(String g, String m, String uid) async {
    network();
    if (results.containsKey(uid)) return results[uid]!;
    final p = roster.singleWhere((p) => p.uid == uid),
        e = journal.where((e) => e.playerId == uid && !e.cancelled),
        before = careers[uid] ?? const PlayerCareer(),
        won = p.team == 'A'
            ? state.scoreA > state.scoreB
            : state.scoreB > state.scoreA;
    final after = MatchEvolutionEngine.apply(
      before,
      position: p.position,
      goals: e.where((e) => e.type == LiveActionType.gol).length,
      assists: e.where((e) => e.type == LiveActionType.assistencia).length,
      saves: e.where((e) => e.type == LiveActionType.defesa).length,
      won: won,
      conceded: p.team == 'A' ? state.scoreB : state.scoreA,
      durationMs: state.elapsedMs,
    );
    final r = EvolutionReceipt(before, after);
    results[uid] = r;
    careers[uid] = after;
    update(applied: [...state.applied, uid]);
    return r;
  }

  @override
  Future<EvolutionReceipt?> receipt(String g, String m, String uid) async {
    network();
    return results[uid];
  }

  int lastTeamCount = 2;
  int? lastPlayersPerTeam;

  @override
  Future<TeamDraw?> draw(String g, String m) async => TeamDraw(
    id: 'draw',
    rosterVersion: state.rosterVersion,
    players: roster,
    published: true,
    teamCount: lastTeamCount,
    playersPerTeam: lastPlayersPerTeam,
  );
  @override
  Future<TeamDraw> prepareTeams(
    String g,
    String m, {
    required String operationId,
    int teamCount = 2,
    int? playersPerTeam,
  }) async {
    final effective = BalancedTeamDraw.resolveTeamCount(
      roster.length,
      teamCount: teamCount,
      playersPerTeam: playersPerTeam,
    );
    final split = BalancedTeamDraw.split(
      roster,
      seed: 7,
      teamCount: effective,
      playersPerTeam: playersPerTeam,
    );
    roster
      ..clear()
      ..addAll(split);
    lastTeamCount = effective;
    lastPlayersPerTeam = playersPerTeam;
    return (await draw(g, m))!;
  }
  @override
  Future<void> setStrength(String g, String uid, int? strength) async {}
  @override
  Future<void> start(String g, String m, {required String operationId}) async {
    state = LiveMatchState(
      status: 'em_andamento',
      drawId: 'draw',
      rosterVersion: 4,
      controllerUid: 'owner',
      startedAt: now(),
      clockAt: now(),
      running: true,
    );
    update(elapsedMs: 0);
  }

  Future<void> close() async {
    await _stateChanges.close();
    await _eventChanges.close();
  }
}
