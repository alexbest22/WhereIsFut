import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/core/utils/plural.dart';

void main() {
  test('usa singular somente para 1', () {
    expect(plural(0, 'gol', 'gols'), '0 gols');
    expect(plural(1, 'gol', 'gols'), '1 gol');
    expect(plural(2, 'gol', 'gols'), '2 gols');
  });

  test('aceita formas irregulares e expressões compostas', () {
    expect(
      plural(1, 'alteração pendente', 'alterações pendentes'),
      '1 alteração pendente',
    );
    expect(
      plural(3, 'alteração pendente', 'alterações pendentes'),
      '3 alterações pendentes',
    );
    expect(
      plural(1, 'jogo sem sofrer gol', 'jogos sem sofrer gol'),
      '1 jogo sem sofrer gol',
    );
  });
}
