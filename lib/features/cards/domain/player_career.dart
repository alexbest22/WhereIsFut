import 'player_attributes.dart';

/// XP competitivo; nome, e-mail e foto continuam no perfil privado.
final class PlayerCareer {
  const PlayerCareer({
    this.attributes = const PlayerAttributes(),
    this.progress = const {},
    this.games = 0,
    this.goals = 0,
    this.assists = 0,
    this.saves = 0,
    this.wins = 0,
    this.rounds = 0,
    this.roundWins = 0,
    this.version = 0,
  });
  final PlayerAttributes attributes;
  final Map<String, int> progress;
  final int games, goals, assists, saves, wins, version;

  /// Quedas de rodízio jogadas e vencidas pelo time do jogador. Cartas
  /// gravadas antes desses campos contam zero.
  final int rounds, roundWins;
  static const keys = ['rit', 'fin', 'pas', 'dri', 'def', 'fis'];
  static int cost(int value) => value < 65
      ? 4
      : value < 80
      ? 8
      : value < 90
      ? 16
      : 32;
  static int baseXp(int value) => value < 65
      ? (value - 50) * 4
      : value < 80
      ? 60 + (value - 65) * 8
      : value < 90
      ? 180 + (value - 80) * 16
      : 340 + (value - 90) * 32;
  static int valueFromXp(int xp) => xp < 60
      ? 50 + xp ~/ 4
      : xp < 180
      ? 65 + (xp - 60) ~/ 8
      : xp < 340
      ? 80 + (xp - 180) ~/ 16
      : (90 + (xp - 340) ~/ 32).clamp(50, 99);
  factory PlayerCareer.fromMap(Map<String, dynamic>? data) {
    if (data == null) return const PlayerCareer();
    final xp = Map<String, dynamic>.from(data['xp'] as Map),
        a = <String, int>{},
        p = <String, int>{};
    if (xp.length != 6) {
      throw const FormatException('Progresso de carta inválido.');
    }
    for (final key in keys) {
      final value = xp[key];
      if (value is! int || value < 0 || value > 628) {
        throw const FormatException('Progresso de carta inválido.');
      }
      a[key] = valueFromXp(value);
      p[key] = value - baseXp(a[key]!);
    }
    int read(String key) {
      final v = data[key];
      if (v is! int || v < 0) {
        throw const FormatException('Histórico de carta inválido.');
      }
      return v;
    }

    int readOptional(String key) => data[key] == null ? 0 : read(key);

    return PlayerCareer(
      attributes: PlayerAttributes.fromMap(a),
      progress: Map.unmodifiable(p),
      games: read('partidas'),
      goals: read('gols'),
      assists: read('assistencias'),
      saves: read('defesas'),
      wins: read('vitorias'),
      rounds: readOptional('quedas'),
      roundWins: readOptional('quedasVencidas'),
      version: read('versao'),
    );
  }
  Map<String, dynamic> toMap() => {
    'xp': {
      for (final k in keys)
        k: baseXp(attributes.toMap()[k]!) + (progress[k] ?? 0),
    },
    'partidas': games,
    'gols': goals,
    'assistencias': assists,
    'defesas': saves,
    'vitorias': wins,
    'quedas': rounds,
    'quedasVencidas': roundWins,
    'versao': version,
  };
}
