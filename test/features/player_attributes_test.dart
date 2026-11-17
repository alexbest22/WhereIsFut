import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/cards/domain/player_attributes.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';

void main() {
  test('cada perfil tem carta inicial bronze com os seis atributos 60', () {
    const p = UserProfile(
      uid: 'cadastro',
      name: 'Nome',
      nickname: 'Apelido',
      position: 'pivo',
    );
    expect(p.attributes.toMap().values, everyElement(60));
    expect(p.attributes.overall(p.position), 60);
    expect(p.attributes.tier(p.position), CardTier.bronze);
  });
  test('normalizar posições do projeto e abreviações da carta', () {
    for (final pair in [
      ['pivo', 'PIV'],
      ['fixo', 'FIX'],
      ['ala', 'ALA'],
      ['goleiro', 'GOL'],
    ]) {
      expect(cardPosition(pair[0]), pair[1]);
      expect(cardPosition(pair[1]), pair[1]);
    }
    expect(() => cardPosition('admin'), throwsArgumentError);
  });
  test('ponderar overall pela posição usando pesos consistentes', () {
    const a = PlayerAttributes(
      rit: 70,
      fin: 90,
      pas: 80,
      dri: 85,
      def: 50,
      fis: 60,
    );
    expect(a.overall('pivo'), 80);
    expect(a.overall('fixo'), 64);
    expect(a.overall('goleiro'), 60);
  });
  test('respeitar exatamente as fronteiras dos quatro tiers', () {
    for (final c in [
      (50, CardTier.bronze),
      (64, CardTier.bronze),
      (65, CardTier.silver),
      (79, CardTier.silver),
      (80, CardTier.gold),
      (89, CardTier.gold),
      (90, CardTier.special),
      (99, CardTier.special),
    ]) {
      expect(tierForOverall(c.$1), c.$2);
    }
  });
  test(
    'rejeitar atributos persistidos inválidos em vez de promover uma carta',
    () {
      expect(PlayerAttributes.fromMap(null).overall('ala'), 60);
      final base = const PlayerAttributes().toMap();
      for (final v in [100, 49, 60.0, '90', null]) {
        expect(
          () => PlayerAttributes.fromMap({...base, 'rit': v}),
          throwsFormatException,
        );
      }
    },
  );
}
