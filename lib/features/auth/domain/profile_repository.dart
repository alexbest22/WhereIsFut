final class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    required this.nickname,
    required this.position,
  });
  final String uid;
  final String name;
  final String nickname;
  final String position;
  String get displayName => nickname.isEmpty ? name : nickname;
}

abstract interface class ProfileRepository {
  Future<UserProfile?> getProfile(String uid);
  Future<void> saveProfile(UserProfile profile);
}
