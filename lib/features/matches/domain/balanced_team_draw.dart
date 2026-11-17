import 'dart:math';
import 'dart:typed_data';

import 'live_match_models.dart';

/// Encontra o ótimo global da diferença de força total, respeitando tamanhos
/// e quantidade de goleiros. Empates usam posição, atributos e uma semente.
abstract final class BalancedTeamDraw {
  static List<TeamPlayer> split(List<TeamPlayer> input, {required int seed}) {
    if (input.length < 2 ||
        input.length > 100 ||
        input.map((p) => p.uid).toSet().length != input.length ||
        input.any((p) => p.strength < 50 || p.strength > 99)) {
      throw ArgumentError('Confirme entre 2 e 100 jogadores distintos.');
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
    if (random.nextBool()) {
      best = best!.map((p) => p.assigned(p.team == 'A' ? 'B' : 'A')).toList();
    }
    best!.sort((a, b) {
      final team = a.team.compareTo(b.team);
      if (team != 0) return team;
      final role = ['goleiro', 'fixo', 'ala', 'pivo']
          .indexOf(a.position)
          .compareTo(['goleiro', 'fixo', 'ala', 'pivo'].indexOf(b.position));
      return role != 0 ? role : b.strength.compareTo(a.strength);
    });
    return List.unmodifiable(best);
  }

  static bool _less(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return a[i] < b[i];
    }
    return false;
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
