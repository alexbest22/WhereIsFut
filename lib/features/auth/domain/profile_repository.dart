import '../../cards/domain/player_career.dart';

import 'dart:typed_data';

import '../../cards/domain/player_attributes.dart';

final class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    required this.nickname,
    required this.position,
    this.attributes = const PlayerAttributes(),
  });
  final String uid;
  final String name;
  final String nickname;
  final String position;
  final PlayerAttributes attributes;
  UserProfile withAttributes(PlayerAttributes value) => UserProfile(
    uid: uid,
    name: name,
    nickname: nickname,
    position: position,
    attributes: value,
  );
  String get displayName => nickname.isEmpty ? name : nickname;
}

abstract interface class ProfileRepository {
  Future<UserProfile?> getProfile(String uid);
  Stream<PlayerCareer> watchCareer(String uid);
  Future<void> saveProfile(
    UserProfile profile, {
    Uint8List? avatarBytes,
    bool removeAvatar = false,
  });
  Stream<Uint8List?> watchAvatar(String uid);
}
