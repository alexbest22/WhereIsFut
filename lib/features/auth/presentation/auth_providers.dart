import '../../cards/domain/player_career.dart';

import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../data/firebase_auth_repository.dart';
import '../domain/auth_repository.dart';
import '../domain/profile_repository.dart';
import '../data/firebase_profile_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return FirebaseAuthRepository(ref.watch(firebaseServicesProvider).auth);
});

final sessionProvider = StreamProvider.autoDispose<SessionUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final services = ref.watch(firebaseServicesProvider);
  return FirebaseProfileRepository(services.firestore);
});
final profileProvider = FutureProvider.autoDispose.family<UserProfile?, String>(
  (ref, uid) {
    return ref.watch(profileRepositoryProvider).getProfile(uid);
  },
);

final avatarProvider = StreamProvider.autoDispose.family<Uint8List?, String>(
  (ref, uid) => ref.watch(profileRepositoryProvider).watchAvatar(uid),
);

final careerProvider = StreamProvider.autoDispose.family<PlayerCareer, String>(
  (ref, uid) => ref.watch(profileRepositoryProvider).watchCareer(uid),
);
