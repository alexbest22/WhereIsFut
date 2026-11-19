import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/auth/domain/auth_repository.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';

final class FakeAuthRepository implements AuthRepository {
  final _controller = StreamController<SessionUser?>();
  SessionUser? _user;

  @override
  Stream<SessionUser?> authStateChanges() {
    _controller.add(_user);
    return _controller.stream;
  }

  @override
  Future<SessionUser> signIn({
    required String email,
    required String password,
  }) async {
    final user = SessionUser(
      uid: 'demo-jogador',
      email: email,
      emailVerified: true,
    );
    _user = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<SessionUser> register({
    required String email,
    required String password,
  }) => signIn(email: email, password: password);

  @override
  Future<void> signOut() async {
    _user = null;
    _controller.add(null);
  }

  @override
  Future<void> sendEmailVerification(String uid) async {}

  @override
  Future<SessionUser> reloadVerification(String uid) async => _user!;

  @override
  Future<bool> deleteUnverifiedAccount(String uid) async => false;

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  Future<void> close() => _controller.close();
}

void main() {
  test(
    'propagar entrada e saída de sessão sem acessar o SDK Firebase',
    () async {
      final repository = FakeAuthRepository();
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repository)],
      );
      final signedIn = Completer<SessionUser>();
      final signedOut = Completer<void>();
      final subscription = container.listen(sessionProvider, (previous, next) {
        final user = next.asData?.value;
        if (user != null && !signedIn.isCompleted) signedIn.complete(user);
        if (next.asData != null &&
            user == null &&
            signedIn.isCompleted &&
            !signedOut.isCompleted) {
          signedOut.complete();
        }
      });
      addTearDown(() async {
        subscription.close();
        container.dispose();
        await repository.close();
      });
      expect(await container.read(sessionProvider.future), isNull);
      await repository.signIn(
        email: 'jogador@whereisfut.test',
        password: 'ficticia',
      );
      expect(
        (await signedIn.future.timeout(const Duration(seconds: 5))).uid,
        'demo-jogador',
      );
      await repository.signOut();
      await signedOut.future.timeout(const Duration(seconds: 5));
      expect(container.read(sessionProvider).asData?.value, isNull);
    },
  );
}
