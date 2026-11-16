import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:where_is_fut/app.dart';
import 'package:where_is_fut/core/config/emulator_config.dart';
import 'package:where_is_fut/core/firebase/firebase_providers.dart';
import 'package:where_is_fut/core/firebase/firebase_services.dart';
import 'package:where_is_fut/features/auth/presentation/auth_providers.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/matches/presentation/match_providers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('integrar Flutter, Riverpod e os três emuladores Firebase', (
    tester,
  ) async {
    final services = await FirebaseServices.initialize(
      EmulatorConfig.fromEnvironment(),
    );
    await services.auth.signOut();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [firebaseServicesProvider.overrideWithValue(services)],
        child: const WhereIsFutApp(),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(WhereIsFutApp)),
    );
    final auth = container.read(authRepositoryProvider);
    final signedInUid = Completer<String>();
    final subscription = container.listen(sessionProvider, (previous, next) {
      final uid = next.asData?.value?.uid;
      if (uid != null && !signedInUid.isCompleted) signedInUid.complete(uid);
    });
    try {
      final user = await auth.signIn(
        email: 'jogador@whereisfut.test',
        password: 'SomenteDemo#2026',
      );
      expect(user.uid, 'demo-jogador');
      expect(
        await signedInUid.future.timeout(const Duration(seconds: 15)),
        user.uid,
      );
      final groups = container.read(groupRepositoryProvider);
      expect(
        (await groups.getGroup('racha-demo')).name,
        'Pelada de demonstração',
      );
      expect((await groups.getSummary('racha-demo')).id, 'racha-demo');
      final matches = await container
          .read(matchRepositoryProvider)
          .listMatches('racha-demo');
      expect(matches.single.id, 'partida-demo');
      expect(matches.single.maxPlayers, 14);
      await tester.pumpAndSettle();
      expect(find.text('WhereIsFut'), findsOneWidget);
      await auth.signOut();
      await expectLater(
        groups.getGroup('racha-demo'),
        throwsA(
          isA<FirebaseException>().having(
            (error) => error.code,
            'code',
            'permission-denied',
          ),
        ),
      );
    } finally {
      subscription.close();
      await auth.signOut();
      await tester.pumpWidget(const SizedBox.shrink());
      await services.firestore.terminate();
    }
  });
}
