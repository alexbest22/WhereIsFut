import 'package:where_is_fut/features/cards/domain/player_attributes.dart';
import 'package:where_is_fut/features/cards/domain/player_career.dart';

import 'dart:typed_data';
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:where_is_fut/features/auth/domain/auth_repository.dart';
import 'package:where_is_fut/features/auth/domain/profile_repository.dart';
import 'package:where_is_fut/features/groups/domain/group_ranking.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/domain/season.dart';

class FakeAuth implements AuthRepository {
  final _changes = StreamController<SessionUser?>.broadcast();
  SessionUser? user;
  int calls = 0;
  int verificationSends = 0, verificationChecks = 0, passwordResetSends = 0;
  int deletions = 0;
  String? lastPasswordResetEmail;
  bool signInVerified = true, verificationCompleted = false;
  bool deleteRequiresRecentLogin = false;
  DateTime registeredAt = DateTime.utc(2026, 11, 18, 12);
  Object? verificationError, reloadError, passwordResetError, deleteError;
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
      createdAt: registeredAt,
    );
    _changes.add(user);
    return user!;
  }

  @override
  Future<bool> deleteUnverifiedAccount(String uid) async {
    if (user?.uid != uid) throw StateError('A sessão mudou.');
    if (!user!.canDeleteUnverified) {
      throw StateError('Este cadastro não pode ser excluído por aqui.');
    }
    deletions++;
    if (deleteError != null) throw deleteError!;
    if (deleteRequiresRecentLogin) return false;
    user = null;
    _changes.add(null);
    return true;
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
    careers[uid] ??
        PlayerCareer(
          attributes:
              records[uid]?.attributes ?? const PlayerCareer().attributes,
        ),
  );
  final records = <String, UserProfile>{};

  /// Carreira devolvida para a conta; sem registro, só os atributos do perfil.
  final careers = <String, PlayerCareer>{};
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
  final membersByGroup = <String, List<GroupMember>>{};
  final matchesByGroup = <String, List<GroupMatchRecord>>{};

  /// Partidas de temporadas já encerradas, que continuam nas conquistas.
  final archivedMatchesByGroup = <String, List<GroupMatchRecord>>{};
  final attributesByUid = <String, PlayerAttributes>{};
  Object? rankingError;
  Object? managementError;
  int creates = 0;
  int roleUpdates = 0;
  int removals = 0;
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
      weeklyMatch: draft.weeklyMatch,
    );
    records[group.id] = group;
    owners[group.id] = auth.user!.uid;
    return group;
  }

  int edits = 0;
  int transfers = 0;
  @override
  Future<PeladaGroup> updateGroup(String groupId, GroupDraft draft) async {
    if (managementError != null) throw managementError!;
    edits++;
    final old = records[groupId]!;
    return records[groupId] = PeladaGroup(
      id: groupId,
      name: draft.name,
      location: draft.location,
      weekday: draft.weekday,
      startTime: draft.startTime,
      timeZone: draft.timeZone,
      role: old.role,
      // Como no Firestore: a configuração nova preserva a última semana.
      weeklyMatch: switch (draft.weeklyMatch) {
        final weekly? => WeeklyMatchSettings(
          enabled: weekly.enabled,
          maxPlayers: weekly.maxPlayers,
          maxGoalkeepers: weekly.maxGoalkeepers,
          lastCreated: old.weeklyMatch?.lastCreated,
        ),
        null => old.weeklyMatch,
      },
    );
  }

  @override
  Future<void> transferOwnership(String groupId, String memberUid) async {
    if (managementError != null) throw managementError!;
    final list = [...await listMembers(groupId)];
    final actor = auth.user!.uid;
    transfers++;
    membersByGroup[groupId] = [
      for (final m in list)
        GroupMember(
          uid: m.uid,
          name: m.name,
          position: m.position,
          role: m.uid == memberUid
              ? GroupRole.proprietario
              : m.uid == actor
              ? GroupRole.administrador
              : m.role,
        ),
    ];
    final old = records[groupId]!;
    records[groupId] = PeladaGroup(
      id: groupId,
      name: old.name,
      location: old.location,
      weekday: old.weekday,
      startTime: old.startTime,
      timeZone: old.timeZone,
      role: GroupRole.administrador,
    );
  }

  int leaves = 0;
  int deletions = 0;
  @override
  Future<void> leaveGroup(String groupId) async {
    if (managementError != null) throw managementError!;
    if (records[groupId]?.isOwner ?? false) {
      throw StateError('O proprietário não sai do grupo.');
    }
    leaves++;
    records.remove(groupId);
    owners.remove(groupId);
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    if (managementError != null) throw managementError!;
    deletions++;
    records.remove(groupId);
    owners.remove(groupId);
    membersByGroup.remove(groupId);
  }

  @override
  Future<List<GroupMember>> listMembers(String groupId) async =>
      membersByGroup[groupId] ??
      const [
        GroupMember(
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

  /// Códigos vigentes por grupo e tipo.
  final joinCodes = <(String, JoinCodeKind), GroupJoinCode>{};
  final joinedWith = <String>[];
  Object? joinCodeError;
  Object? joinError;
  final joinCodeCreates = {for (final kind in JoinCodeKind.values) kind: 0};
  final joinCodeRevokes = {for (final kind in JoinCodeKind.values) kind: 0};
  static const _codes = {
    JoinCodeKind.group: ['K7M2QX9P', 'H4ZR8WNA'],
    JoinCodeKind.individual: ['P3RT6YBC', 'W8NE5JHD'],
  };
  @override
  Future<GroupJoinCode?> getJoinCode(String groupId, JoinCodeKind kind) async {
    if (joinCodeError != null) throw joinCodeError!;
    return joinCodes[(groupId, kind)];
  }

  @override
  Future<GroupJoinCode> createJoinCode(
    String groupId,
    JoinCodeKind kind,
  ) async {
    if (joinCodeError != null) throw joinCodeError!;
    final count = joinCodeCreates[kind] = joinCodeCreates[kind]! + 1;
    final code = GroupJoinCode(
      code: _codes[kind]![(count - 1) % 2],
      kind: kind,
      uses: 0,
    );
    joinCodes[(groupId, kind)] = code;
    return code;
  }

  @override
  Future<void> revokeJoinCode(String groupId, JoinCodeKind kind) async {
    joinCodeRevokes[kind] = joinCodeRevokes[kind]! + 1;
    joinCodes.remove((groupId, kind));
  }

  @override
  Future<PeladaGroup> joinByInvite(String code) async {
    if (joinError != null) throw joinError!;
    joinedWith.add(code);
    return records.values.first;
  }

  @override
  Future<void> updateMemberRole(
    String groupId,
    String memberUid,
    GroupRole role,
  ) async {
    if (managementError != null) throw managementError!;
    if (role == GroupRole.proprietario) {
      throw StateError('O proprietário do grupo não pode ser alterado.');
    }
    final list = [...await listMembers(groupId)];
    final index = list.indexWhere((m) => m.uid == memberUid);
    if (index == -1) throw StateError('Integrante não encontrado.');
    if (list[index].role == GroupRole.proprietario) {
      throw StateError('O proprietário do grupo não pode ser alterado.');
    }
    roleUpdates++;
    list[index] = GroupMember(
      uid: list[index].uid,
      name: list[index].name,
      position: list[index].position,
      role: role,
    );
    membersByGroup[groupId] = list;
  }

  @override
  Future<void> removeMember(String groupId, String memberUid) async {
    if (managementError != null) throw managementError!;
    final list = [...await listMembers(groupId)];
    final index = list.indexWhere((m) => m.uid == memberUid);
    if (index == -1) return;
    if (list[index].role == GroupRole.proprietario) {
      throw StateError('O proprietário não pode ser removido do grupo.');
    }
    removals++;
    list.removeAt(index);
    membersByGroup[groupId] = list;
  }

  /// Hall da Fama em memória; encerrar a temporada zera as partidas do ranking.
  final seasonsByGroup = <String, List<HallOfFameSeason>>{};
  final seasonStarts = <String, DateTime>{};
  DateTime Function() clock = () => DateTime.utc(2026, 11, 24, 12);

  @override
  Future<GroupRanking> getGroupRanking(String groupId) async {
    if (rankingError != null) throw rankingError!;
    return GroupRanking.calculate(
      members: await listMembers(groupId),
      attributesByUid: attributesByUid,
      matches: matchesByGroup[groupId] ?? const [],
      seasonNumber: (seasonsByGroup[groupId]?.length ?? 0) + 1,
      seasonStart: seasonStarts[groupId],
    );
  }

  @override
  Future<List<GroupMatchRecord>> listMatchRecords(String groupId) async {
    if (rankingError != null) throw rankingError!;
    return GroupMatchRecord.byFinish([
      ...?archivedMatchesByGroup[groupId],
      ...?matchesByGroup[groupId],
    ]);
  }

  @override
  Future<List<HallOfFameSeason>> listSeasons(String groupId) async {
    if (rankingError != null) throw rankingError!;
    return (seasonsByGroup[groupId] ?? const []).reversed.toList();
  }

  @override
  Future<HallOfFameSeason> closeSeason(
    String groupId, {
    required String name,
  }) async {
    if (managementError != null) throw managementError!;
    final ranking = await getGroupRanking(groupId);
    final h = HallOfFameSeason.highlightsFrom(ranking);
    SeasonHighlight? read(String k) => h[k] == null
        ? null
        : SeasonHighlight.fromMap(Map<String, dynamic>.from(h[k] as Map));
    final now = clock();
    final season = HallOfFameSeason(
      number: ranking.seasonNumber,
      name: name.trim(),
      startedAt: seasonStarts[groupId] ?? DateTime.utc(2026, 1, 1),
      endedAt: now,
      matches: ranking.completedMatches,
      scorer: read('artilheiro'),
      assister: read('garcom'),
      keeper: read('paredao'),
      winner: read('vitorias'),
    );
    (seasonsByGroup[groupId] ??= []).add(season);
    seasonStarts[groupId] = now;
    (archivedMatchesByGroup[groupId] ??= []).addAll(
      matchesByGroup[groupId] ?? const [],
    );
    matchesByGroup[groupId] = [];
    return season;
  }
}
