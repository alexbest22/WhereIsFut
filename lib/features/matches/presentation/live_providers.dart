import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/cloud_config.dart';
import '../../../core/config/emulator_config.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../data/browser_live_match_store_stub.dart'
    if (dart.library.js_interop) '../data/browser_live_match_store.dart';
import '../data/firebase_live_match_repository.dart';
import '../data/live_match_store.dart';
import '../domain/live_match_models.dart';
import 'live_match_controller.dart';

typedef LiveMatchKey = (String, String, String);
final liveRepositoryProvider = Provider.autoDispose
    .family<LiveMatchRepository, String>((ref, uid) {
      final f = ref.watch(firebaseServicesProvider);
      return FirebaseLiveMatchRepository(f.firestore, f.auth, uid);
    });
final liveStateProvider = StreamProvider.autoDispose
    .family<LiveMatchState, LiveMatchKey>(
      (ref, key) =>
          ref.watch(liveRepositoryProvider(key.$1)).watch(key.$2, key.$3),
    );
final teamDrawProvider = FutureProvider.autoDispose
    .family<TeamDraw?, LiveMatchKey>((ref, key) {
      ref.watch(liveStateProvider(key)).asData?.value.drawId;
      return ref.watch(liveRepositoryProvider(key.$1)).draw(key.$2, key.$3);
    });
final liveStoreProvider = Provider.autoDispose
    .family<LiveMatchStore, LiveMatchKey>((ref, key) {
      final project = CloudConfig.enabled
          ? CloudConfig.projectId
          : EmulatorConfig.projectId;
      final identity = '$project|${key.$1}|${key.$2}|${key.$3}';
      final store =
          browserLiveMatchStore(identity) ?? FileLiveMatchStore(identity);
      if (store is ClosableLiveMatchStore) ref.onDispose(store.close);
      return store;
    });
final liveControllerProvider = Provider.autoDispose
    .family<LiveMatchController, LiveMatchKey>((ref, key) {
      final c = LiveMatchController(
        repository: ref.watch(liveRepositoryProvider(key.$1)),
        store: ref.watch(liveStoreProvider(key)),
        uid: key.$1,
        groupId: key.$2,
        matchId: key.$3,
      );
      ref.onDispose(c.dispose);
      unawaited(c.initialize());
      return c;
    });
