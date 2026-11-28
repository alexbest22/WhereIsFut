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

  group('próxima ocorrência do horário semanal (America/Bahia, UTC-3)', () {
    // 26/11/2026 é quinta-feira; 28/11/2026, sábado.
    const zone = 'America/Bahia';
    test('achar o próximo sábado às 19:00 e o dia no fuso do grupo', () {
      final next = nextWeeklyStart(
        DateTime.utc(2026, 11, 26, 12),
        6,
        '19:00',
        zone,
      );
      expect(next.startsAt, DateTime.utc(2026, 11, 28, 22));
      expect(next.key, '20261128');
      expect(next.day, DateTime.utc(2026, 11, 28, 3));
      expect(next.nextDay, DateTime.utc(2026, 11, 29, 3));
    });
    test('usar o mesmo dia antes do horário e a semana seguinte depois', () {
      expect(
        nextWeeklyStart(
          DateTime.utc(2026, 11, 28, 21, 59),
          6,
          '19:00',
          zone,
        ).startsAt,
        DateTime.utc(2026, 11, 28, 22),
      );
      final after = nextWeeklyStart(
        DateTime.utc(2026, 11, 28, 22),
        6,
        '19:00',
        zone,
      );
      expect(after.startsAt, DateTime.utc(2026, 12, 5, 22));
      expect(after.key, '20261205');
    });
    test('contar o dia no fuso do grupo, não em UTC', () {
      // 02:00 UTC de domingo ainda é sábado, 23:00, em Salvador.
      final next = nextWeeklyStart(
        DateTime.utc(2026, 11, 29, 2),
        0,
        '08:00',
        zone,
      );
      expect(next.startsAt, DateTime.utc(2026, 11, 29, 11));
      expect(next.key, '20261129');
    });
    test('virar o mês e o ano', () {
      final next = nextWeeklyStart(
        DateTime.utc(2026, 12, 30, 12),
        5,
        '20:00',
        zone,
      );
      expect(next.startsAt, DateTime.utc(2027, 1, 1, 23));
      expect(next.key, '20270101');
    });
    test('recusar horário ou dia inválidos', () {
      expect(
        () => nextWeeklyStart(DateTime.utc(2026, 11, 26), 6, '24:00', zone),
        throwsFormatException,
      );
      expect(
        () => nextWeeklyStart(DateTime.utc(2026, 11, 26), 7, '19:00', zone),
        throwsFormatException,
      );
    });
  });
}
