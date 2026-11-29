import 'dart:math';
import 'dart:typed_data';

import 'live_match_models.dart';
import 'teammate_history.dart';

/// Encontra o ótimo global da diferença de força total para 2 equipes e
/// distribuição balanceada multi-equipes (2 a 10 times), respeitando tamanhos
/// e quantidade de goleiros. Empates usam posição, atributos e uma semente.
///
/// Com um [TeammateHistory], separa as "panelinhas": aceita uma folga de até
/// 1 ponto de força total por jogador de cada time para repetir menos as
/// duplas que já jogaram juntas.
abstract final class BalancedTeamDraw {
  /// Acima disso a busca por duplas fica lenta no celular e é dispensada.
  static const maxPlayersToSeparate = 40;

  /// Folga de força total aceita para separar duplas: 1 ponto por jogador de
  /// um time.
  static int separationTolerance(int playerCount, int teamCount) =>
      max(1, playerCount ~/ teamCount);

  static const List<String> teamLabels = [
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'H',
    'I',
    'J',
  ];

  static int resolveTeamCount(
    int playerCount, {
    int teamCount = 2,
    int? playersPerTeam,
  }) {
    if (playersPerTeam != null) {
      if (playersPerTeam < 1 || playersPerTeam > 50) {
        throw ArgumentError('Escolha entre 1 e 50 jogadores por time.');
      }
      final maxTeams = min(teamLabels.length, max(2, playerCount));
      return ((playerCount + playersPerTeam - 1) ~/ playersPerTeam).clamp(
        2,
        maxTeams,
      );
    }
    if (teamCount < 2 || teamCount > teamLabels.length) {
      throw ArgumentError(
        'Escolha entre 2 e ${teamLabels.length} equipes para o sorteio.',
      );
    }
    return teamCount;
  }

  static List<TeamPlayer> split(
    List<TeamPlayer> input, {
    required int seed,
    int teamCount = 2,
    int? playersPerTeam,
    TeammateHistory history = TeammateHistory.empty,
  }) {
    final effectiveTeams = resolveTeamCount(
      input.length,
      teamCount: teamCount,
      playersPerTeam: playersPerTeam,
    );
    if (input.length < 2 ||
        input.length > 100 ||
        input.length < effectiveTeams ||
        input.map((p) => p.uid).toSet().length != input.length ||
        input.any((p) => p.strength < 50 || p.strength > 99)) {
      throw ArgumentError(
        effectiveTeams > 2
            ? 'Confirme pelo menos $effectiveTeams jogadores distintos (até 100).'
            : 'Confirme entre 2 e 100 jogadores distintos.',
      );
    }
    if (effectiveTeams > 2) {
      return _splitMulti(
        input,
        seed: seed,
        teamCount: effectiveTeams,
        history: history,
      );
    }
    final random = Random(seed),
        players = List<TeamPlayer>.of(input)
          ..sort((a, b) => a.uid.compareTo(b.uid));
    players.shuffle(random);
    final keepers = players.where((p) => p.keeper).toList(),
        line = players.where((p) => !p.keeper).toList();
    final size = players.length ~/ 2,
        total = players.fold<int>(0, (s, p) => s + p.strength),
        target = total / 2;
    List<TeamPlayer>? best;
    List<int>? bestScore;
    for (final keeperCount in {
      keepers.length ~/ 2,
      (keepers.length + 1) ~/ 2,
    }) {
      final lineCount = size - keeperCount;
      if (lineCount < 0 ||
          lineCount > line.length ||
          (2 * lineCount - line.length).abs() > 1) {
        continue;
      }
      final kd = _Subset(keepers, keeperCount),
          ld = _Subset(line, lineCount),
          sums = ld.sums;
      for (final ks in kd.sums) {
        final wanted = target - ks;
        var lo = 0, hi = sums.length;
        while (lo < hi) {
          final mid = (lo + hi) ~/ 2;
          if (sums[mid] < wanted) {
            lo = mid + 1;
          } else {
            hi = mid;
          }
        }
        for (final at in {lo - 1, lo}) {
          if (at < 0 || at >= sums.length) continue;
          final ls = sums[at], primary = (2 * (ks + ls) - total).abs();
          if (bestScore != null && primary > bestScore[0]) continue;
          final ids = {
            ...kd.choose(ks).map((p) => p.uid),
            ...ld.choose(ls).map((p) => p.uid),
          };
          final candidate = players
                  .map((p) => p.assigned(ids.contains(p.uid) ? 'A' : 'B'))
                  .toList(),
              score = _score(candidate);
          if (bestScore == null || _less(score, bestScore)) {
            best = candidate;
            bestScore = score;
          }
        }
      }
    }
    if (best == null) {
      throw StateError('Não foi possível distribuir os jogadores.');
    }
    // Melhora posições e atributos sem sacrificar o ótimo de força encontrado.
    for (var pass = 0; pass < 50; pass++) {
      List<TeamPlayer>? improved;
      var score = bestScore!;
      for (var i = 0; i < best!.length; i++) {
        for (var j = i + 1; j < best.length; j++) {
          final a = best[i], b = best[j];
          if (a.team == b.team ||
              a.keeper != b.keeper ||
              a.strength != b.strength) {
            continue;
          }
          final proposal = List<TeamPlayer>.of(best);
          proposal[i] = a.assigned(b.team);
          proposal[j] = b.assigned(a.team);
          final value = _score(proposal);
          if (_less(value, score)) {
            improved = proposal;
            score = value;
          }
        }
      }
      if (improved == null) break;
      best = improved;
      bestScore = score;
    }
    best = _separate(
      best!,
      history,
      balance: _score,
      tolerance: separationTolerance(players.length, 2),
    );
    if (random.nextBool()) {
      best = best.map((p) => p.assigned(p.team == 'A' ? 'B' : 'A')).toList();
    }
    best.sort(_compareAssigned);
    return List.unmodifiable(best);
  }

  static List<TeamPlayer> _splitMulti(
    List<TeamPlayer> input, {
    required int seed,
    required int teamCount,
    required TeammateHistory history,
  }) {
    final random = Random(seed);
    final players = List<TeamPlayer>.of(input)
      ..sort((a, b) => a.uid.compareTo(b.uid));
    players.shuffle(random);

    final keepers = players.where((p) => p.keeper).toList()
      ..sort((a, b) => b.strength.compareTo(a.strength));
    final line = players.where((p) => !p.keeper).toList()
      ..sort((a, b) => b.strength.compareTo(a.strength));

    final gBase = keepers.length ~/ teamCount,
        gRem = keepers.length % teamCount,
        lBase = line.length ~/ teamCount,
        lRem = line.length % teamCount;

    final keeperCap = List<int>.generate(
      teamCount,
      (t) => gBase + (t < gRem ? 1 : 0),
    );
    final lineCap = List<int>.generate(
      teamCount,
      (t) => lBase + (t >= teamCount - lRem ? 1 : 0),
    );

    final teamKeepers = List<int>.filled(teamCount, 0);
    final teamLine = List<int>.filled(teamCount, 0);
    final teamStrength = List<int>.filled(teamCount, 0);
    final labels = teamLabels.sublist(0, teamCount);
    final assigned = <TeamPlayer>[];

    for (final k in keepers) {
      var bestTeam = -1;
      for (var t = 0; t < teamCount; t++) {
        if (teamKeepers[t] >= keeperCap[t]) continue;
        if (bestTeam == -1 ||
            teamStrength[t] < teamStrength[bestTeam] ||
            (teamStrength[t] == teamStrength[bestTeam] &&
                teamKeepers[t] < teamKeepers[bestTeam])) {
          bestTeam = t;
        }
      }
      teamKeepers[bestTeam]++;
      teamStrength[bestTeam] += k.strength;
      assigned.add(k.assigned(labels[bestTeam]));
    }

    for (final l in line) {
      var bestTeam = -1;
      for (var t = 0; t < teamCount; t++) {
        if (teamLine[t] >= lineCap[t]) continue;
        final sizeT = teamKeepers[t] + teamLine[t];
        final sizeBest =
            bestTeam == -1 ? 0 : teamKeepers[bestTeam] + teamLine[bestTeam];
        if (bestTeam == -1 ||
            teamStrength[t] < teamStrength[bestTeam] ||
            (teamStrength[t] == teamStrength[bestTeam] && sizeT < sizeBest)) {
          bestTeam = t;
        }
      }
      teamLine[bestTeam]++;
      teamStrength[bestTeam] += l.strength;
      assigned.add(l.assigned(labels[bestTeam]));
    }

    var best = assigned;
    var bestScore = _scoreMulti(best, labels);

    for (var pass = 0; pass < 80; pass++) {
      List<TeamPlayer>? improved;
      var score = bestScore;

      // 1-for-1 swaps between players of the same category (keeper vs line)
      for (var i = 0; i < best.length; i++) {
        for (var j = i + 1; j < best.length; j++) {
          final a = best[i], b = best[j];
          if (a.team == b.team || a.keeper != b.keeper) continue;
          final proposal = List<TeamPlayer>.of(best);
          proposal[i] = a.assigned(b.team);
          proposal[j] = b.assigned(a.team);
          final value = _scoreMulti(proposal, labels);
          if (_less(value, score)) {
            improved = proposal;
            score = value;
          }
        }
      }

      // Single-player transfers between teams with 1-player capacity difference
      if (improved == null) {
        final counts = {
          for (final id in labels)
            id: (
              total: best.where((p) => p.team == id).length,
              keepers: best.where((p) => p.team == id && p.keeper).length,
              line: best.where((p) => p.team == id && !p.keeper).length,
            ),
        };
        for (var i = 0; i < best.length; i++) {
          final p = best[i];
          final from = counts[p.team]!;
          for (final targetTeam in labels) {
            if (targetTeam == p.team) continue;
            final to = counts[targetTeam]!;
            final canMove = p.keeper
                ? (from.keepers > to.keepers && from.total > to.total)
                : (from.line > to.line && from.total > to.total);
            if (!canMove) continue;
            final proposal = List<TeamPlayer>.of(best);
            proposal[i] = p.assigned(targetTeam);
            final value = _scoreMulti(proposal, labels);
            if (_less(value, score)) {
              improved = proposal;
              score = value;
            }
          }
        }
      }

      if (improved == null) break;
      best = improved;
      bestScore = score;
    }

    best = _separate(
      best,
      history,
      balance: (p) => _scoreMulti(p, labels),
      tolerance: separationTolerance(players.length, teamCount),
    );

    final shuffledLabels = List<String>.of(labels)..shuffle(random);
    final labelMap = {
      for (var i = 0; i < labels.length; i++) labels[i]: shuffledLabels[i],
    };
    best = best.map((p) => p.assigned(labelMap[p.team]!)).toList()
      ..sort(_compareAssigned);
    return List.unmodifiable(best);
  }

  /// Troca jogadores da mesma categoria entre times para repetir menos
  /// duplas, enquanto a diferença de força couber em [tolerance]. Dentro da
  /// folga, desempata pelos critérios do equilíbrio ([balance]), cujo
  /// primeiro item é a diferença de força.
  static List<TeamPlayer> _separate(
    List<TeamPlayer> start,
    TeammateHistory history, {
    required List<int> Function(List<TeamPlayer>) balance,
    required int tolerance,
  }) {
    if (history.isEmpty || start.length > maxPlayersToSeparate) return start;
    final n = start.length;
    final weight = [
      for (var i = 0; i < n; i++)
        [
          for (var j = 0; j < n; j++)
            history.together(start[i].uid, start[j].uid),
        ],
    ];
    if (weight.every((row) => row.every((w) => w == 0))) return start;
    List<int> score(List<TeamPlayer> p) {
      var repeats = 0;
      for (var i = 0; i < n; i++) {
        for (var j = i + 1; j < n; j++) {
          if (p[i].team == p[j].team) repeats += weight[i][j];
        }
      }
      final b = balance(p);
      return [max(0, b.first - tolerance), repeats, ...b];
    }

    var best = start;
    var bestScore = score(best);
    for (var pass = 0; pass < 60; pass++) {
      List<TeamPlayer>? improved;
      var value = bestScore;
      for (var i = 0; i < n; i++) {
        for (var j = i + 1; j < n; j++) {
          final a = best[i], b = best[j];
          if (a.team == b.team || a.keeper != b.keeper) continue;
          final proposal = List<TeamPlayer>.of(best);
          proposal[i] = a.assigned(b.team);
          proposal[j] = b.assigned(a.team);
          final candidate = score(proposal);
          if (_less(candidate, value)) {
            improved = proposal;
            value = candidate;
          }
        }
      }
      if (improved == null) break;
      best = improved;
      bestScore = value;
    }
    return best;
  }

  static int _compareAssigned(TeamPlayer a, TeamPlayer b) {
    final team = a.team.compareTo(b.team);
    if (team != 0) return team;
    final role = ['goleiro', 'fixo', 'ala', 'pivo']
        .indexOf(a.position)
        .compareTo(['goleiro', 'fixo', 'ala', 'pivo'].indexOf(b.position));
    return role != 0 ? role : b.strength.compareTo(a.strength);
  }

  static bool _less(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return a[i] < b[i];
    }
    return false;
  }

  static List<int> _scoreMulti(List<TeamPlayer> players, List<String> labels) {
    final byTeam = {
      for (final id in labels)
        id: players.where((p) => p.team == id).toList(growable: false),
    };
    final strengths = [
      for (final id in labels)
        byTeam[id]!.fold<int>(0, (s, p) => s + p.strength),
    ];
    final maxS = strengths.reduce(max), minS = strengths.reduce(min);
    final spread = maxS - minS;
    var pairDiffSum = 0;
    for (var i = 0; i < strengths.length; i++) {
      for (var j = i + 1; j < strengths.length; j++) {
        final d = (strengths[i] - strengths[j]).abs();
        pairDiffSum += d * d;
      }
    }
    var positions = 0;
    for (final pos in ['fixo', 'ala', 'pivo']) {
      final counts = [
        for (final id in labels)
          byTeam[id]!.where((p) => p.position == pos).length,
      ];
      positions += counts.reduce(max) - counts.reduce(min);
    }
    var attrs = 0;
    for (final key in ['rit', 'fin', 'pas', 'dri', 'def', 'fis']) {
      final sums = [
        for (final id in labels)
          byTeam[id]!.fold<int>(0, (s, p) => s + p.attributes.toMap()[key]!),
      ];
      attrs += sums.reduce(max) - sums.reduce(min);
    }
    return [spread, pairDiffSum, positions, attrs];
  }

  static List<int> _score(List<TeamPlayer> players) {
    final a = players.where((p) => p.team == 'A').toList(),
        b = players.where((p) => p.team == 'B').toList();
    int sum(List<TeamPlayer> t) => t.fold<int>(0, (s, p) => s + p.strength);
    final ka = a.where((p) => p.keeper).toList(),
        kb = b.where((p) => p.keeper).toList();
    final positions = ['fixo', 'ala', 'pivo'].fold<int>(
      0,
      (s, p) =>
          s +
          (a.where((v) => v.position == p).length -
                  b.where((v) => v.position == p).length)
              .abs(),
    );
    var attrs = 0;
    for (final key in ['rit', 'fin', 'pas', 'dri', 'def', 'fis']) {
      final sa = a.fold<int>(0, (s, p) => s + p.attributes.toMap()[key]!),
          sb = b.fold<int>(0, (s, p) => s + p.attributes.toMap()[key]!);
      attrs += (sa * b.length - sb * a.length).abs();
    }
    return [
      (sum(a) - sum(b)).abs(),
      ka.isEmpty || kb.isEmpty
          ? 0
          : (sum(ka) * kb.length - sum(kb) * ka.length).abs(),
      positions,
      attrs,
    ];
  }
}

final class _Subset {
  _Subset(this.players, this.count) {
    maxSum = count * 49;
    stride = maxSum + 1;
    parents = Int16List((count + 1) * stride);
    parents[0] = -1;
    for (var i = 0; i < players.length; i++) {
      final weight = players[i].strength - 50;
      for (var k = min(count, i + 1); k >= 1; k--) {
        for (var sum = min(maxSum, k * 49); sum >= weight; sum--) {
          final at = k * stride + sum;
          if (parents[at] == 0 &&
              parents[(k - 1) * stride + sum - weight] != 0) {
            parents[at] = i + 1;
          }
        }
      }
    }
    sums = [
      for (var s = 0; s <= maxSum; s++)
        if (parents[count * stride + s] != 0) s + count * 50,
    ];
  }
  final List<TeamPlayer> players;
  final int count;
  late final int maxSum, stride;
  late final Int16List parents;
  late final List<int> sums;
  List<TeamPlayer> choose(int total) {
    var s = total - count * 50;
    final result = <TeamPlayer>[];
    for (var k = count; k > 0; k--) {
      final i = parents[k * stride + s] - 1;
      if (i < 0) throw StateError('Subconjunto inválido.');
      result.add(players[i]);
      s -= players[i].strength - 50;
    }
    return result;
  }
}
