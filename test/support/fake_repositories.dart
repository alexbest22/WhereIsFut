import 'package:where_is_fut/features/cards/domain/player_career.dart';

import 'dart:typed_data';
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:where_is_fut/features/auth/domain/auth_repository.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';

class FakeAuth implements AuthRepository {
  final _changes = StreamController<SessionUser?>.broadcast();
  SessionUser? user;
  int calls = 0;
  int verificationSends = 0, verificationChecks = 0, passwordResetSends = 0;
  String? lastPasswordResetEmail;
  bool signInVerified = true, verificationCompleted = false;
  Object? verificationError, reloadError, passwordResetError;
  Completer<void>? verificationGate, reloadGate, passwordResetGate;
  @override
  Stream<SessionUser?> authStateChanges() async* {
    yield user;
    yield* _changes.stream;
  }

  @override
  Future<SessionUser> signIn({
    required String email,
    required String password,
  }) async {
    calls++;
    if (password == 'incorreta') {
      throw FirebaseAuthException(code: 'invalid-credential');
    }
    user = SessionUser(
      uid: email.startsWith('outro') ? 'outra-conta' : 'conta-principal',
      email: email,
      emailVerified: signInVerified,
    );
    _changes.add(user);
    return user!;
  }

  @override
  Future<SessionUser> register({
    required String email,
    required String password,
  }) async {
    calls++;
    user = SessionUser(
      uid: 'conta-principal',
      email: email,
      emailVerified: false,
    );
    _changes.add(user);
    return user!;
  }

  @override
  Future<void> sendEmailVerification(String uid) async {
    if (user?.uid != uid) throw StateError('A sessão mudou.');
    verificationSends++;
    if (verificationGate != null) await verificationGate!.future;
    if (user?.uid != uid) throw StateError('A sessão mudou.');
    if (verificationError != null) throw verificationError!;
  }

  @override
  Future<SessionUser> reloadVerification(String uid) async {
    verificationChecks++;
    if (reloadGate != null) await reloadGate!.future;
    if (user?.uid != uid) throw StateError('A sessão mudou.');
    if (reloadError != null) throw reloadError!;
    if (verificationCompleted) {
      user = SessionUser(uid: uid, email: user!.email, emailVerified: true);
      _changes.add(user);
    }
    return user!;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    passwordResetSends++;
    lastPasswordResetEmail = email;
    if (passwordResetGate != null) await passwordResetGate!.future;
    if (passwordResetError != null) throw passwordResetError!;
  }

  @override
  Future<void> signOut() async {
    user = null;
    _changes.add(null);
  }

  Future<void> close() => _changes.close();
}

class FakeProfiles implements ProfileRepository {
  @override
  Stream<PlayerCareer> watchCareer(String uid) => Stream.value(
    PlayerCareer(
      attributes: records[uid]?.attributes ?? const PlayerCareer().attributes,
    ),
  );
  final records = <String, UserProfile>{};
  int reads = 0;
  final avatars = <String, Uint8List>{};
  final avatarChanges = StreamController<String>.broadcast();
  @override
  Stream<Uint8List?> watchAvatar(String uid) async* {
    yield avatars[uid];
    yield* avatarChanges.stream
        .where((id) => id == uid)
        .map((_) => avatars[uid]);
  }

  @override
  Future<UserProfile?> getProfile(String uid) async {
    reads++;
    return records[uid];
  }

  @override
  Future<void> saveProfile(
    UserProfile profile, {
    Uint8List? avatarBytes,
    bool removeAvatar = false,
  }) async {
    if (removeAvatar) {
      avatars.remove(profile.uid);
    } else if (avatarBytes != null) {
      avatars[profile.uid] = avatarBytes;
    }
    avatarChanges.add(profile.uid);
    records[profile.uid] = profile;
  }
}

class FakeGroups implements GroupRepository {
  FakeGroups(this.auth);
  final FakeAuth auth;
  final records = <String, PeladaGroup>{};
  final owners = <String, String>{};
  int creates = 0;
  @override
  Future<List<PeladaGroup>> listMyGroups() async => records.values
      .where((group) => owners[group.id] == auth.user?.uid)
      .toList();
  @override
  Future<PeladaGroup> getGroup(String groupId) async => records[groupId]!;
  @override
  Future<PeladaGroup> getSummary(String groupId) => getGroup(groupId);
  @override
  Future<PeladaGroup> createGroup(
    GroupDraft draft, {
    required String operationId,
  }) async {
    creates++;
    final group = PeladaGroup(
      id: operationId,
      name: draft.name,
      location: draft.location,
      weekday: draft.weekday,
      startTime: draft.startTime,
      role: GroupRole.proprietario,
    );
    records[group.id] = group;
    owners[group.id] = auth.user!.uid;
    return group;
  }

  @override
  Future<List<GroupMember>> listMembers(String groupId) async => [
    const GroupMember(
      uid: 'conta-principal',
      name: 'Pessoa Demo',
      position: 'ala',
      role: GroupRole.proprietario,
    ),
  ];
  @override
  Stream<List<GroupMember>> watchMembers(String groupId) async* {
    yield await listMembers(groupId);
  }

  @override
  Future<GroupInvite> createInvite(String groupId) async =>
      GroupInvite(code: 'A' * 43, expiresAt: DateTime(2030));
  @override
  Future<void> revokeInvite(String groupId, String code) async {}
  @override
  Future<PeladaGroup> joinByInvite(String code) async => records.values.first;
}
