import '../../cards/domain/player_career.dart';

/// A votação abre no encerramento da súmula e fica disponível por 2 horas.
const mvpVotingWindow = Duration(hours: 2);

/// Duração mínima para o bônus em XP, igual à da evolução pela súmula.
const mvpXpMinimumMs = 600000;

/// Apuração pública: contagens por jogador, sem identificar eleitores.
///
/// Os líderes são mantidos a cada voto, como nas Security Rules: maioria
/// estrita substitui o líder; empate no topo soma ao grupo de líderes, que
/// dividem o título.
final class MvpTally {
  const MvpTally({
    this.votes = const {},
    this.total = 0,
    this.leaders = const [],
    this.leaderVotes = 0,
    this.awarded = const {},
    this.lastVoter,
    this.lastAwarded,
  });

  static const empty = MvpTally();

  final Map<String, int> votes;
  final int total, leaderVotes;
  final List<String> leaders;

  /// Jogador premiado → identificador do recibo do bônus.
  final Map<String, String> awarded;
  final String? lastVoter, lastAwarded;

  bool get hasWinner => total > 0 && leaders.isNotEmpty;
  List<String> get pendingAwards => hasWinner
      ? leaders.where((uid) => !awarded.containsKey(uid)).toList()
      : const [];

  MvpTally withVote(String voter, String target) {
    final count = (votes[target] ?? 0) + 1;
    final List<String> nextLeaders;
    final int nextLeaderVotes;
    if (count > leaderVotes) {
      nextLeaders = [target];
      nextLeaderVotes = count;
    } else if (count == leaderVotes) {
      nextLeaders = [...leaders, target];
      nextLeaderVotes = leaderVotes;
    } else {
      nextLeaders = leaders;
      nextLeaderVotes = leaderVotes;
    }
    return MvpTally(
      votes: {...votes, target: count},
      total: total + 1,
      leaders: nextLeaders,
      leaderVotes: nextLeaderVotes,
      awarded: awarded,
      lastVoter: voter,
      lastAwarded: lastAwarded,
    );
  }

  Map<String, dynamic> toMap() => {
    'votos': votes,
    'total': total,
    'lideres': leaders,
    'liderVotos': leaderVotes,
    'premiados': awarded,
    'ultimoEleitor': lastVoter,
    'ultimoPremiado': lastAwarded,
  };

  factory MvpTally.fromMap(Map<String, dynamic>? data) {
    if (data == null) return empty;
    int count(Object? value) {
      if (value is! int || value < 0) {
        throw const FormatException('Apuração do craque inválida.');
      }
      return value;
    }

    final votes = <String, int>{
      for (final e in Map<String, dynamic>.from(
        data['votos'] as Map? ?? {},
      ).entries)
        e.key: count(e.value),
    };
    return MvpTally(
      votes: votes,
      total: count(data['total']),
      leaders: List<String>.from(data['lideres'] as List? ?? const []),
      leaderVotes: count(data['liderVotos']),
      awarded: Map<String, String>.from(data['premiados'] as Map? ?? {}),
      lastVoter: data['ultimoEleitor'] as String?,
      lastAwarded: data['ultimoPremiado'] as String?,
    );
  }
}

/// Estado da votação visto por um integrante.
final class MvpBallot {
  const MvpBallot({
    required this.finishedAt,
    required this.durationMs,
    this.tally = MvpTally.empty,
    this.myVote,
  });

  /// Horário do servidor em que a súmula foi encerrada.
  final DateTime? finishedAt;
  final int durationMs;
  final MvpTally tally;
  final String? myVote;

  DateTime? get closesAt => finishedAt?.add(mvpVotingWindow);
  bool isOpen(DateTime now) => closesAt != null && now.isBefore(closesAt!);
  bool get grantsXp => durationMs >= mvpXpMinimumMs;
}

/// Bônus do craque: +2 XP DRI e +1 XP RIT, fora do teto de 4 XP da súmula.
abstract final class MvpAward {
  static const bonus = {'dri': 2, 'rit': 1};

  static Map<String, int> earnedXp({required int durationMs}) => {
    for (final key in PlayerCareer.keys)
      key: durationMs >= mvpXpMinimumMs ? bonus[key] ?? 0 : 0,
  };

  static PlayerCareer apply(PlayerCareer before, {required int durationMs}) {
    final data = before.toMap(),
        xp = Map<String, int>.from(data['xp'] as Map),
        earned = earnedXp(durationMs: durationMs);
    for (final key in PlayerCareer.keys) {
      xp[key] = (xp[key]! + earned[key]!).clamp(0, 628);
    }
    return PlayerCareer.fromMap({
      ...data,
      'xp': xp,
      'versao': before.version + 1,
    });
  }
}

/// Prêmio de craque registrado na carta do titular.
final class MvpHistoryAward {
  const MvpHistoryAward({required this.votes, required this.earnedXp});
  final int votes;
  final Map<String, int> earnedXp;
}

abstract interface class MvpRepository {
  Stream<MvpBallot> watch(String groupId, String matchId);
  Future<void> vote(String groupId, String matchId, String targetUid);

  /// Registra o selo e o bônus de um líder; repetir não concede outra vez.
  Future<void> award(String groupId, String matchId, String winnerUid);

  /// Apurações públicas das partidas pedidas (sem votação: apuração vazia),
  /// para contar os títulos de craque na retrospectiva da temporada.
  Future<Map<String, MvpTally>> tallies(String groupId, List<String> matchIds);
}
