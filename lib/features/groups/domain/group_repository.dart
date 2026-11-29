import 'group_ranking.dart';
import 'invite_code.dart';
import 'season.dart';
import 'weekly_match.dart';

export 'invite_code.dart' show JoinCodeKind;
export 'weekly_match.dart';

enum GroupRole { proprietario, administrador, jogador }

final class PeladaGroup {
  const PeladaGroup({
    required this.id,
    required this.name,
    required this.location,
    this.weekday = 6,
    this.startTime = '19:00',
    this.timeZone = 'America/Bahia',
    this.role = GroupRole.jogador,
    this.weeklyMatch,
  });
  final String id;
  final String name;
  final String location;
  final int weekday;
  final String startTime;
  final String timeZone;
  final GroupRole role;

  /// Ausente nos grupos que nunca configuraram a partida semanal.
  final WeeklyMatchSettings? weeklyMatch;
  bool get canManageInvites => role != GroupRole.jogador;

  /// Próxima ocorrência do horário semanal, estritamente depois de [now].
  WeeklyOccurrence nextOccurrence(DateTime now) => WeeklyOccurrence.next(
    now,
    weekday: weekday,
    startTime: startTime,
    timeZone: timeZone,
  );

  /// Ocorrência que um responsável deve criar agora, ou `null`: a partida
  /// semanal está desligada, ainda faltam mais de 3 dias ou a semana já foi
  /// tratada (criada, cancelada ou com partida feita à mão no mesmo dia).
  WeeklyOccurrence? dueWeeklyMatch(DateTime now) {
    final settings = weeklyMatch;
    if (!canEdit || settings == null || !settings.enabled) return null;
    final next = nextOccurrence(now);
    if (!next.isDue(now) || settings.lastCreated == next.key) return null;
    return next;
  }

  /// Proprietário e administradores editam nome, local, dia e horário.
  bool get canEdit => role != GroupRole.jogador;
  bool get isOwner => role == GroupRole.proprietario;

  /// Somente o proprietário passa o grupo a outro integrante ativo.
  bool canTransferTo(GroupMember member, {required String actorUid}) =>
      isOwner &&
      member.uid != actorUid &&
      member.role != GroupRole.proprietario;
  bool canChangeRoleOf(GroupMember member, {required String actorUid}) =>
      isOwner &&
      member.uid != actorUid &&
      member.role != GroupRole.proprietario;
  bool canRemoveMember(GroupMember member, {required String actorUid}) =>
      member.uid != actorUid &&
      member.role != GroupRole.proprietario &&
      (isOwner ||
          (role == GroupRole.administrador &&
              member.role == GroupRole.jogador));
}

final class GroupDraft {
  const GroupDraft({
    required this.name,
    required this.location,
    required this.weekday,
    required this.startTime,
    this.timeZone = 'America/Bahia',
    this.weeklyMatch,
  });
  final String name;
  final String location;
  final int weekday;
  final String startTime;
  final String timeZone;

  /// `null` mantém a configuração atual; o repositório preserva a última
  /// semana criada ao gravar uma configuração nova.
  final WeeklyMatchSettings? weeklyMatch;
}

/// Código de convite vigente (`FUT-XXXX-XXXX`). Não expira: vale até que um
/// responsável gere outro ou o revogue.
final class GroupJoinCode {
  const GroupJoinCode({
    required this.code,
    required this.kind,
    required this.uses,
  });

  /// Somente os 8 símbolos; use `formatInviteCode` para exibir.
  final String code;
  final JoinCodeKind kind;
  final int uses;

  /// O convite individual vale para uma única entrada.
  bool get isUsed => kind == JoinCodeKind.individual && uses >= 1;
}

final class GroupMember {
  const GroupMember({
    required this.uid,
    required this.name,
    required this.position,
    required this.role,
  });
  final String uid;
  final String name;
  final String position;
  final GroupRole role;
}

abstract interface class GroupRepository {
  Future<PeladaGroup> getGroup(String groupId);
  Future<PeladaGroup> getSummary(String groupId);
  Future<List<PeladaGroup>> listMyGroups();
  Future<List<GroupMember>> listMembers(String groupId);
  Stream<List<GroupMember>> watchMembers(String groupId);
  Future<PeladaGroup> createGroup(
    GroupDraft draft, {
    required String operationId,
  });

  /// Atualiza nome, local, dia, horário e fuso do grupo. Exige proprietário
  /// ou administrador ativo.
  Future<PeladaGroup> updateGroup(String groupId, GroupDraft draft);

  /// Passa a propriedade a um integrante ativo; o proprietário atual continua
  /// no grupo como administrador.
  Future<void> transferOwnership(String groupId, String memberUid);

  /// Código vigente do tipo pedido (não revogado). O individual já usado
  /// continua sendo devolvido, com `isUsed`, até ser substituído.
  Future<GroupJoinCode?> getJoinCode(String groupId, JoinCodeKind kind);

  /// Gera um novo código e revoga o anterior do mesmo tipo na mesma transação.
  Future<GroupJoinCode> createJoinCode(String groupId, JoinCodeKind kind);
  Future<void> revokeJoinCode(String groupId, JoinCodeKind kind);

  /// Aceita os códigos `FUT-XXXX-XXXX` e o token longo das versões antigas.
  /// Quem saiu ou foi removido volta somente com um convite individual.
  Future<PeladaGroup> joinByInvite(String code);
  Future<void> updateMemberRole(
    String groupId,
    String memberUid,
    GroupRole role,
  );
  Future<void> removeMember(String groupId, String memberUid);

  /// Desativa o próprio vínculo depois de sair das listas de presença abertas.
  /// O proprietário não sai: transfere o grupo ou o exclui.
  Future<void> leaveGroup(String groupId);

  /// Exclusão pelo proprietário: revoga os códigos, desvincula todos os
  /// integrantes e apaga o grupo junto com o próprio vínculo.
  Future<void> deleteGroup(String groupId);

  /// Ranking da temporada em andamento.
  Future<GroupRanking> getGroupRanking(String groupId);

  /// Todas as partidas encerradas do grupo, de todas as temporadas, da mais
  /// antiga para a mais recente. Base das conquistas.
  Future<List<GroupMatchRecord>> listMatchRecords(String groupId);

  /// Temporadas encerradas, da mais recente para a mais antiga.
  Future<List<HallOfFameSeason>> listSeasons(String groupId);

  /// Salva os destaques da temporada atual no Hall da Fama e inicia a próxima.
  Future<HallOfFameSeason> closeSeason(String groupId, {required String name});
}
