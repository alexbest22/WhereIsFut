import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/cards/domain/player_attributes.dart';
import 'package:where_is_fut/features/cards/domain/tier_progress.dart';

void main() {
  test('apontar o próximo nível e os pontos que faltam', () {
    expect(nextTier(60), (tier: CardTier.silver, missing: 5));
    expect(nextTier(64), (tier: CardTier.silver, missing: 1));
    expect(nextTier(65), (tier: CardTier.gold, missing: 15));
    expect(nextTier(89), (tier: CardTier.special, missing: 1));
    expect(nextTier(90), isNull);
  });

  test('resumir nível com concordância', () {
    expect(tierSummary(72), 'Prata · OVR 72 · faltam 8 pontos para Gold');
    expect(tierSummary(64), 'Bronze · OVR 64 · falta 1 ponto para Prata');
    expect(tierSummary(95), 'Especial · OVR 95 · nível máximo');
  });
}
