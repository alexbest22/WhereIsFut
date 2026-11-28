import '../../../core/utils/group_time.dart';

/// Lembrete de presença: um dia antes da partida, para quem não se inscreveu.
const attendanceReminderLead = Duration(hours: 24);

/// Lembrete do craque: meia hora antes de a votação (2 h) fechar.
const mvpReminderLead = Duration(minutes: 30);

/// Janela de votação do craque, contada do encerramento da súmula.
const mvpReminderWindow = Duration(hours: 2);

enum ReminderKind { attendance, mvp }

/// Preferências do aparelho. Começam desligadas: a permissão de notificação
/// só é pedida quando a pessoa ativa os lembretes.
final class ReminderSettings {
  const ReminderSettings({
    this.attendance = false,
    this.mvp = false,
    this.invited = false,
  });

  factory ReminderSettings.fromJson(Map<String, dynamic> json) =>
      ReminderSettings(
        attendance: json['presenca'] == true,
        mvp: json['craque'] == true,
        invited: json['convidado'] == true,
      );

  final bool attendance;
  final bool mvp;

  /// O convite da tela inicial já foi respondido ("Ativar" ou "Agora não").
  final bool invited;

  bool get any => attendance || mvp;

  ReminderSettings copyWith({bool? attendance, bool? mvp, bool? invited}) =>
      ReminderSettings(
        attendance: attendance ?? this.attendance,
        mvp: mvp ?? this.mvp,
        invited: invited ?? this.invited,
      );

  Map<String, dynamic> toJson() => {
    'presenca': attendance,
    'craque': mvp,
    'convidado': invited,
  };
}

/// Grupo de que a pessoa participa, com o fuso usado nos textos.
final class ReminderGroup {
  const ReminderGroup({
    required this.id,
    required this.name,
    required this.timeZone,
  });
  final String id;
  final String name;
  final String timeZone;
}

/// O que os lembretes precisam saber de uma partida, do ponto de vista de
/// quem está no aparelho.
final class ReminderMatch {
  const ReminderMatch({
    required this.groupId,
    required this.matchId,
    required this.startsAt,
    required this.open,
    required this.enrolled,
    this.finishedAt,
    this.participant = false,
    this.voted = false,
  });
  final String groupId;
  final String matchId;
  final DateTime startsAt;

  /// Lista de presença aberta (partida ainda não iniciada).
  final bool open;

  /// Já confirmou presença ou está na fila de espera.
  final bool enrolled;

  /// Horário do servidor em que a súmula foi encerrada.
  final DateTime? finishedAt;

  /// Estava entre os confirmados, que formam o sorteio e votam no craque.
  final bool participant;
  final bool voted;
}

/// Notificação a agendar no aparelho.
final class MatchReminder {
  const MatchReminder({
    required this.id,
    required this.kind,
    required this.at,
    required this.title,
    required this.body,
  });
  final int id;
  final ReminderKind kind;
  final DateTime at;
  final String title;
  final String body;
}

/// ID estável por tipo e partida (FNV-1a de 31 bits): reagendar substitui o
/// mesmo lembrete em vez de duplicá-lo.
int reminderId(ReminderKind kind, String groupId, String matchId) {
  var hash = 0x811c9dc5;
  for (final unit in '${kind.name}:$groupId:$matchId'.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

/// Lembretes que devem existir agora. Só entram horários futuros: um
/// lembrete que já passou não é disparado com atraso.
List<MatchReminder> planReminders({
  required DateTime now,
  required ReminderSettings settings,
  required Map<String, ReminderGroup> groups,
  required List<ReminderMatch> matches,
}) {
  final reminders = <MatchReminder>[];
  for (final match in matches) {
    final group = groups[match.groupId];
    if (group == null) continue;
    if (settings.attendance && match.open && !match.enrolled) {
      final at = match.startsAt.subtract(attendanceReminderLead);
      if (at.isAfter(now)) {
        reminders.add(
          MatchReminder(
            id: reminderId(ReminderKind.attendance, group.id, match.matchId),
            kind: ReminderKind.attendance,
            at: at,
            title:
                'Pelada amanhã às ${groupTime(match.startsAt, group.timeZone)}',
            body: '${group.name}: confirme sua presença na lista.',
          ),
        );
      }
    }
    final finishedAt = match.finishedAt;
    if (settings.mvp &&
        finishedAt != null &&
        match.participant &&
        !match.voted) {
      final closes = finishedAt.add(mvpReminderWindow);
      final at = closes.subtract(mvpReminderLead);
      if (at.isAfter(now)) {
        reminders.add(
          MatchReminder(
            id: reminderId(ReminderKind.mvp, group.id, match.matchId),
            kind: ReminderKind.mvp,
            at: at,
            title:
                'Votação do craque fecha às '
                '${groupTime(closes, group.timeZone)}',
            body: '${group.name}: vote no craque da partida.',
          ),
        );
      }
    }
  }
  reminders.sort((a, b) => a.at.compareTo(b.at));
  return reminders;
}
