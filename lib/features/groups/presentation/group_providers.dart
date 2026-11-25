import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../data/firebase_group_repository.dart';
import '../domain/group_ranking.dart';
import '../domain/group_repository.dart';
import '../domain/season.dart';

final groupRepositoryProvider = Provider<GroupRepository>((ref) {
  final services = ref.watch(firebaseServicesProvider);
  return FirebaseGroupRepository(services.firestore, services.auth);
});

final myGroupsProvider = FutureProvider.autoDispose
    .family<List<PeladaGroup>, String>((ref, uid) {
      return ref.watch(groupRepositoryProvider).listMyGroups();
    });
final groupDetailsProvider = FutureProvider.autoDispose
    .family<PeladaGroup, (String, String)>((ref, key) {
      return ref.watch(groupRepositoryProvider).getGroup(key.$2);
    });

final groupMembersProvider = StreamProvider.autoDispose
    .family<List<GroupMember>, (String, String)>((ref, key) {
      return ref.watch(groupRepositoryProvider).watchMembers(key.$2);
    });

final groupJoinCodeProvider = FutureProvider.autoDispose
    .family<GroupJoinCode?, (String, String, JoinCodeKind)>((ref, key) {
      return ref.watch(groupRepositoryProvider).getJoinCode(key.$2, key.$3);
    });

final groupRankingProvider = FutureProvider.autoDispose
    .family<GroupRanking, (String, String)>((ref, key) {
      return ref.watch(groupRepositoryProvider).getGroupRanking(key.$2);
    });

final hallOfFameProvider = FutureProvider.autoDispose
    .family<List<HallOfFameSeason>, (String, String)>((ref, key) {
      return ref.watch(groupRepositoryProvider).listSeasons(key.$2);
    });
