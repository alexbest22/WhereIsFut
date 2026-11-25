import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../data/firebase_mvp_repository.dart';
import '../domain/mvp_vote.dart';
import 'live_providers.dart';

final mvpRepositoryProvider = Provider.autoDispose
    .family<MvpRepository, String>((ref, uid) {
      final f = ref.watch(firebaseServicesProvider);
      return FirebaseMvpRepository(f.firestore, f.auth, uid);
    });

final mvpBallotProvider = StreamProvider.autoDispose
    .family<MvpBallot, LiveMatchKey>(
      (ref, key) =>
          ref.watch(mvpRepositoryProvider(key.$1)).watch(key.$2, key.$3),
    );
