final class PeladaGroup {
  const PeladaGroup({
    required this.id,
    required this.name,
    required this.location,
  });

  final String id;
  final String name;
  final String location;
}

abstract interface class GroupRepository {
  Future<PeladaGroup> getGroup(String groupId);
  Future<PeladaGroup> getSummary(String groupId);
}
