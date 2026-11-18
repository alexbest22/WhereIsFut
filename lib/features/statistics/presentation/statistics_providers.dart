import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../data/firebase_match_history_repository.dart';
import '../domain/match_history.dart';

final matchHistoryRepositoryProvider = Provider.autoDispose
    .family<MatchHistoryRepository, String>((ref, uid) {
      final services = ref.watch(firebaseServicesProvider);
      return FirebaseMatchHistoryRepository(
        services.firestore,
        services.auth,
        uid,
      );
    });
