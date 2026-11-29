import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/presentation/session_cache.dart';
import '../../matches/presentation/match_providers.dart';
import '../data/firebase_group_photo_repository.dart';
import '../data/firebase_group_repository.dart';
import '../domain/group_photos.dart';
import '../domain/group_ranking.dart';
import '../domain/group_repository.dart';
import '../domain/season.dart';

final groupRepositoryProvider = Provider<GroupRepository>((ref) {
  final services = ref.watch(firebaseServicesProvider);
  return FirebaseGroupRepository(
    services.firestore,
    services.auth,
    matches: ref.watch(matchRepositoryProvider),
  );
});

final groupPhotoRepositoryProvider = Provider<GroupPhotoRepository>((ref) {
  final services = ref.watch(firebaseServicesProvider);
  return FirebaseGroupPhotoRepository(services.firestore, services.auth);
});

/// Fotos visíveis de quem aparece numa tela do grupo. A chave leva os
/// identificadores separados por vírgula, para reler quando a lista muda.
final groupPhotosProvider = FutureProvider.autoDispose
    .family<Map<String, Uint8List>, (String, String, String)>((ref, key) {
      final uids = key.$3.isEmpty ? <String>[] : key.$3.split(',');
      if (uids.isEmpty) return Future.value(const {});
      return ref.watch(groupPhotoRepositoryProvider).load(key.$2, uids);
    });

/// Chaves do [SessionCache] para os dados de grupo.
abstract final class GroupCacheKeys {
  static const myGroups = 'groups';
  static String group(String groupId) => 'group/$groupId';
  static String members(String groupId) => 'members/$groupId';
  static String ranking(String groupId) => 'ranking/$groupId';
  static String seasons(String groupId) => 'seasons/$groupId';
  static String matchRecords(String groupId) => 'matchRecords/$groupId';
}

// As telas abrem com a última resposta desta sessão e são atualizadas
// assim que o servidor responde (veja [SessionCache]).

final myGroupsProvider = StreamProvider.autoDispose
    .family<List<PeladaGroup>, String>((ref, uid) {
      final cache = ref.watch(sessionCacheProvider);
      final repository = ref.watch(groupRepositoryProvider);
      return cachedThenServer(cache, uid, GroupCacheKeys.myGroups, () async {
        final groups = await repository.listMyGroups();
        // Abrir um grupo da lista já mostra os dados que vieram com ela.
        for (final group in groups) {
          cache.write(uid, GroupCacheKeys.group(group.id), group);
        }
        return groups;
      });
    });
final groupDetailsProvider = StreamProvider.autoDispose
    .family<PeladaGroup, (String, String)>((ref, key) {
      final repository = ref.watch(groupRepositoryProvider);
      return cachedThenServer(
        ref.watch(sessionCacheProvider),
        key.$1,
        GroupCacheKeys.group(key.$2),
        () => repository.getGroup(key.$2),
      );
    });

final groupMembersProvider = StreamProvider.autoDispose
    .family<List<GroupMember>, (String, String)>((ref, key) {
      return cachedThenStream(
        ref.watch(sessionCacheProvider),
        key.$1,
        GroupCacheKeys.members(key.$2),
        ref.watch(groupRepositoryProvider).watchMembers(key.$2),
      );
    });

final groupJoinCodeProvider = FutureProvider.autoDispose
    .family<GroupJoinCode?, (String, String, JoinCodeKind)>((ref, key) {
      return ref.watch(groupRepositoryProvider).getJoinCode(key.$2, key.$3);
    });

final groupRankingProvider = StreamProvider.autoDispose
    .family<GroupRanking, (String, String)>((ref, key) {
      final repository = ref.watch(groupRepositoryProvider);
      return cachedThenServer(
        ref.watch(sessionCacheProvider),
        key.$1,
        GroupCacheKeys.ranking(key.$2),
        () => repository.getGroupRanking(key.$2),
      );
    });

final hallOfFameProvider = StreamProvider.autoDispose
    .family<List<HallOfFameSeason>, (String, String)>((ref, key) {
      final repository = ref.watch(groupRepositoryProvider);
      return cachedThenServer(
        ref.watch(sessionCacheProvider),
        key.$1,
        GroupCacheKeys.seasons(key.$2),
        () => repository.listSeasons(key.$2),
      );
    });

/// Súmulas encerradas de todas as temporadas, base das conquistas.
final groupMatchRecordsProvider = StreamProvider.autoDispose
    .family<List<GroupMatchRecord>, (String, String)>((ref, key) {
      final repository = ref.watch(groupRepositoryProvider);
      return cachedThenServer(
        ref.watch(sessionCacheProvider),
        key.$1,
        GroupCacheKeys.matchRecords(key.$2),
        () => repository.listMatchRecords(key.$2),
      );
    });

/// Atualizações pedidas pela pessoa ou feitas depois de uma alteração: vão
/// direto ao servidor, sem reapresentar a cópia da sessão.
extension GroupReload on WidgetRef {
  void reloadMyGroups(String uid) =>
      reloadFromServer(myGroupsProvider(uid), uid, GroupCacheKeys.myGroups);
  void reloadGroup((String, String) key) => reloadFromServer(
    groupDetailsProvider(key),
    key.$1,
    GroupCacheKeys.group(key.$2),
  );
  void reloadMembers((String, String) key) => reloadFromServer(
    groupMembersProvider(key),
    key.$1,
    GroupCacheKeys.members(key.$2),
  );
  void reloadRanking((String, String) key) => reloadFromServer(
    groupRankingProvider(key),
    key.$1,
    GroupCacheKeys.ranking(key.$2),
  );
  void reloadSeasons((String, String) key) => reloadFromServer(
    hallOfFameProvider(key),
    key.$1,
    GroupCacheKeys.seasons(key.$2),
  );
  void reloadMatchRecords((String, String) key) => reloadFromServer(
    groupMatchRecordsProvider(key),
    key.$1,
    GroupCacheKeys.matchRecords(key.$2),
  );
}
