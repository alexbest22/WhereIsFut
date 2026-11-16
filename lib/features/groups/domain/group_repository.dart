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

final class GroupInvite {
  const GroupInvite({required this.code, required this.expiresAt});
  final String code;
  final DateTime expiresAt;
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
  Future<GroupInvite> createInvite(String groupId);
  Future<void> revokeInvite(String groupId, String code);
  Future<PeladaGroup> joinByInvite(String code);
}
