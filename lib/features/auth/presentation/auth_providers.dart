import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../data/firebase_auth_repository.dart';
import '../domain/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return FirebaseAuthRepository(ref.watch(firebaseServicesProvider).auth);
});

final sessionProvider = StreamProvider.autoDispose<SessionUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});
