import 'player_attributes.dart';

/// Próximo nível da carta e quantos pontos de Overall faltam para chegar
/// nele. `null` quando a carta já é Especial.
({CardTier tier, int missing})? nextTier(int overall) =>
    switch (tierForOverall(overall)) {
      CardTier.bronze => (tier: CardTier.silver, missing: 65 - overall),
      CardTier.silver => (tier: CardTier.gold, missing: 80 - overall),
      CardTier.gold => (tier: CardTier.special, missing: 90 - overall),
      CardTier.special => null,
    };

/// Frase curta do nível atual e do que falta: "Prata · OVR 72 · faltam 8
/// pontos para Gold".
String tierSummary(int overall) {
  final current = tierLabel(tierForOverall(overall));
  final next = nextTier(overall);
  if (next == null) return '$current · OVR $overall · nível máximo';
  final points = next.missing == 1 ? '1 ponto' : '${next.missing} pontos';
  final verb = next.missing == 1 ? 'falta' : 'faltam';
  return '$current · OVR $overall · $verb $points para ${tierLabel(next.tier)}';
}
