enum CardTier { bronze, silver, gold, special }

String cardPosition(String position) => switch (position.trim().toLowerCase()) {
  'pivo' || 'pivô' || 'piv' => 'PIV',
  'fixo' || 'fix' => 'FIX',
  'goleiro' || 'gol' => 'GOL',
  'ala' => 'ALA',
  _ => throw ArgumentError.value(position, 'position', 'Posição inválida'),
};
String tierLabel(CardTier tier) => switch (tier) {
  CardTier.bronze => 'Bronze',
  CardTier.silver => 'Prata',
  CardTier.gold => 'Gold',
  CardTier.special => 'Especial',
};
CardTier tierForOverall(int overall) => overall >= 90
    ? CardTier.special
    : overall >= 80
    ? CardTier.gold
    : overall >= 65
    ? CardTier.silver
    : CardTier.bronze;

final class PlayerAttributes {
  const PlayerAttributes({
    this.rit = 60,
    this.fin = 60,
    this.pas = 60,
    this.dri = 60,
    this.def = 60,
    this.fis = 60,
  });
  final int rit, fin, pas, dri, def, fis;
  int overall(String position) {
    final weights = switch (cardPosition(position)) {
      'PIV' => [20, 30, 15, 25, 5, 5],
      'ALA' => [25, 15, 25, 25, 5, 5],
      'FIX' => [10, 5, 20, 5, 35, 25],
      _ => [10, 2, 15, 3, 50, 20],
    };
    final values = [rit, fin, pas, dri, def, fis];
    var sum = 0;
    for (var i = 0; i < 6; i++) {
      sum += values[i] * weights[i];
    }
    return (sum / 100).round().clamp(50, 99);
  }

  CardTier tier(String position) => tierForOverall(overall(position));
  Map<String, int> get stats => {
    'RIT': rit,
    'FIN': fin,
    'PAS': pas,
    'DRI': dri,
    'DEF': def,
    'FIS': fis,
  };
  Map<String, int> toMap() => {
    'rit': rit,
    'fin': fin,
    'pas': pas,
    'dri': dri,
    'def': def,
    'fis': fis,
  };
  factory PlayerAttributes.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const PlayerAttributes();
    int read(String key) {
      final v = map[key];
      if (v is! int || v < 50 || v > 99) {
        throw const FormatException('Atributos de carta inválidos.');
      }
      return v;
    }

    return PlayerAttributes(
      rit: read('rit'),
      fin: read('fin'),
      pas: read('pas'),
      dri: read('dri'),
      def: read('def'),
      fis: read('fis'),
    );
  }
}
