import 'dart:async';

import 'package:where_is_fut/features/cards/domain/player_career.dart';
import 'package:where_is_fut/features/matches/domain/mvp_vote.dart';

/// Votação em memória com as mesmas restrições aplicadas pelas regras.
class FakeMvp implements MvpRepository {
  FakeMvp({
    required this.uid,
    required this.finishedAt,
    this.durationMs = 1200000,
    this.participants = const {'owner', 'a2', 'b1', 'b2'},
  });

  final String uid;
  DateTime? finishedAt;
  int durationMs;
  final Set<String> participants;
  MvpTally tally = MvpTally.empty;
  final votes = <String, String>{};
  final careers = <String, PlayerCareer>{};
  final awardCalls = <String>[];
  Object? voteError, awardError, watchError;
  final _changes = StreamController<void>.broadcast();

  MvpBallot get ballot => MvpBallot(
    finishedAt: finishedAt,
    durationMs: durationMs,
    tally: tally,
    myVote: votes[uid],
  );

  void emit() => _changes.add(null);

  /// Registra votos de outros participantes sem passar pela tela.
  void castBy(String voter, String target) {
    votes[voter] = target;
    tally = tally.withVote(voter, target);
    emit();
  }

  @override
  Stream<MvpBallot> watch(String groupId, String matchId) async* {
    if (watchError != null) throw watchError!;
    yield ballot;
    await for (final _ in _changes.stream) {
      yield ballot;
    }
  }

  @override
  Future<void> vote(String groupId, String matchId, String target) async {
    if (voteError != null) throw voteError!;
    if (target == uid) throw StateError('Não é possível votar em si mesmo.');
    if (!participants.contains(uid)) {
      throw StateError('Somente quem jogou esta partida pode votar.');
    }
    if (votes.containsKey(uid)) {
      if (votes[uid] == target) return;
      throw StateError('Seu voto já foi registrado.');
    }
    castBy(uid, target);
  }

  /// Apurações de outras partidas, por partida, para a retrospectiva.
  final talliesByMatch = <String, MvpTally>{};
  final tallyRequests = <List<String>>[];

  @override
  Future<Map<String, MvpTally>> tallies(
    String groupId,
    List<String> matchIds,
  ) async {
    if (watchError != null) throw watchError!;
    tallyRequests.add(matchIds);
    return {for (final m in matchIds) m: talliesByMatch[m] ?? MvpTally.empty};
  }

  @override
  Future<void> award(String groupId, String matchId, String winner) async {
    awardCalls.add(winner);
    if (awardError != null) throw awardError!;
    if (tally.awarded.containsKey(winner)) return;
    if (!tally.leaders.contains(winner)) {
      throw StateError('Este jogador não é o craque da partida.');
    }
    careers[winner] = MvpAward.apply(
      careers[winner] ?? const PlayerCareer(),
      durationMs: durationMs,
    );
    tally = MvpTally(
      votes: tally.votes,
      total: tally.total,
      leaders: tally.leaders,
      leaderVotes: tally.leaderVotes,
      awarded: {...tally.awarded, winner: 'premio-$winner'},
      lastVoter: tally.lastVoter,
      lastAwarded: winner,
    );
    emit();
  }

  Future<void> close() => _changes.close();
}
