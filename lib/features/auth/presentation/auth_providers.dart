import '../../cards/domain/player_career.dart';

import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../matches/presentation/match_providers.dart';
import '../data/firebase_account_repository.dart';
import '../data/firebase_auth_repository.dart';
import '../domain/account_repository.dart';
import '../domain/auth_repository.dart';
import '../domain/profile_repository.dart';
import '../data/firebase_profile_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return FirebaseAuthRepository(ref.watch(firebaseServicesProvider).auth);
});

final sessionProvider = StreamProvider.autoDispose<SessionUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// Aviso apresentado uma única vez na tela de entrada, depois que a sessão
/// termina. O [SessionGate] limpa os avisos da sessão anterior e só então
/// exibe este, sem vazar mensagens entre contas.
final signedOutNoticeProvider = NotifierProvider<SignedOutNotice, String?>(
  SignedOutNotice.new,
);

class SignedOutNotice extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? message) => state = message;

  String? take() {
    final message = state;
    state = null;
    return message;
  }
}

final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  final services = ref.watch(firebaseServicesProvider);
  return FirebaseAccountRepository(
    services.firestore,
    services.auth,
    ref.watch(matchRepositoryProvider),
  );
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
