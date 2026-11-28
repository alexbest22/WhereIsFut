import '../../../core/utils/group_time.dart';

/// A lista da partida semanal abre 3 dias antes do horário do grupo.
const weeklyMatchLeadTime = Duration(days: 3);

/// Vagas sugeridas quando o grupo ainda não definiu as da partida semanal.
const defaultWeeklyPlayers = 14, defaultWeeklyGoalkeepers = 2;

/// Partida que se repete toda semana, no dia e horário do grupo.
///
/// Sem Cloud Functions, nada roda sozinho no servidor: a partida é criada
/// quando um responsável abre o grupo, a partir de [weeklyMatchLeadTime]
/// antes do horário. [lastCreated] guarda a última semana tratada
/// (`AAAAMMDD`), para a partida cancelada não ser criada de novo.
final class WeeklyMatchSettings {
  const WeeklyMatchSettings({
    required this.enabled,
    this.maxPlayers = defaultWeeklyPlayers,
    this.maxGoalkeepers = defaultWeeklyGoalkeepers,
    this.lastCreated,
  });
  final bool enabled;
  final int maxPlayers;
  final int maxGoalkeepers;
  final String? lastCreated;
}

/// Uma ocorrência do horário semanal no fuso do grupo.
final class WeeklyOccurrence {
  const WeeklyOccurrence({
    required this.startsAt,
    required this.day,
    required this.nextDay,
    required this.key,
  });

  /// A próxima ocorrência estritamente depois de [now].
  factory WeeklyOccurrence.next(
    DateTime now, {
    required int weekday,
    required String startTime,
    required String timeZone,
  }) {
    final next = nextWeeklyStart(now, weekday, startTime, timeZone);
    return WeeklyOccurrence(
      startsAt: next.startsAt,
      day: next.day,
      nextDay: next.nextDay,
      key: next.key,
    );
  }

  final DateTime startsAt;

  /// Início do dia da ocorrência e do dia seguinte, no fuso do grupo.
  final DateTime day, nextDay;

  /// Identifica a semana (`AAAAMMDD`) e compõe o ID `semanal_AAAAMMDD`.
  final String key;

  String get matchId => 'semanal_$key';

  bool isDue(DateTime now) =>
      !now.isBefore(startsAt.subtract(weeklyMatchLeadTime));
}
