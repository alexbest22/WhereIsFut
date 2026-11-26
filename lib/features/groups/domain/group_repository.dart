import 'group_ranking.dart';
import 'invite_code.dart';
import 'season.dart';

export 'invite_code.dart' show JoinCodeKind;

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
  });
  final String id;
  final String name;
  final String location;
  final int weekday;
  final String startTime;
  final String timeZone;
  final GroupRole role;
  bool get canManageInvites => role != GroupRole.jogador;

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
  });
  final String name;
  final String location;
  final int weekday;
  final String startTime;
  final String timeZone;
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

  /// Temporadas encerradas, da mais recente para a mais antiga.
  Future<List<HallOfFameSeason>> listSeasons(String groupId);

  /// Salva os destaques da temporada atual no Hall da Fama e inicia a próxima.
  Future<HallOfFameSeason> closeSeason(String groupId, {required String name});
}
