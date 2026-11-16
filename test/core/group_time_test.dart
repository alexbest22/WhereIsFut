import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/core/utils/group_time.dart';

void main() {
  test('converter o horário do grupo para UTC sem usar o fuso do aparelho', () {
    expect(
      parseGroupStart('21/11/2026', '19:00', 'America/Bahia'),
      DateTime.utc(2026, 11, 21, 22),
    );
  });
  test('apresentar a data no fuso do grupo, inclusive na mudança do dia', () {
    expect(
      groupDateTime(DateTime.utc(2026, 11, 22, 2), 'America/Bahia'),
      '21/11/2026 às 23:00',
    );
  });
  test(
    'rejeitar datas inválidas e horários inexistentes por mudança de fuso',
    () {
      expect(
        () => parseGroupStart('31/02/2026', '19:00', 'America/Bahia'),
        throwsFormatException,
      );
      expect(
        () => parseGroupStart('21/11/2026', '25:00', 'America/Bahia'),
        throwsFormatException,
      );
      expect(
        () => parseGroupStart('08/03/2026', '02:30', 'America/New_York'),
        throwsFormatException,
      );
    },
  );
}
