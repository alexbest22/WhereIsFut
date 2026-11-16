import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../data/firebase_match_repository.dart';
import '../domain/match_repository.dart';

final matchRepositoryProvider = Provider<MatchRepository>((ref) {
  return FirebaseMatchRepository(ref.watch(firebaseServicesProvider).firestore);
});
