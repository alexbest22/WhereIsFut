import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/core/presentation/session_cache.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';

import '../support/fake_repositories.dart';

/// Servidor que só responde quando o teste libera.
class _GatedGroups extends FakeGroups {
  _GatedGroups(super.auth);
  Completer<void> gate = Completer<void>();
  int loads = 0;

  @override
  Future<PeladaGroup> getGroup(String groupId) async {
    loads++;
    await gate.future;
    return super.getGroup(groupId);
  }
}

const _group = PeladaGroup(
  id: 'g1',
  name: 'Pelada de Quinta',
  location: 'Quadra Central',
  weekday: 4,
  startTime: '20:00',
  role: GroupRole.jogador,
);

void main() {
  group('SessionCache', () {
    test('descarta a conta anterior antes de devolver qualquer valor', () {
      final cache = SessionCache()..write('a', 'k', 'dado de a');
      expect(cache.read<String>('a', 'k'), 'dado de a');
      expect(cache.read<String>('b', 'k'), isNull);
      // Voltar para a conta anterior não traz a cópia de volta.
      expect(cache.read<String>('a', 'k'), isNull);
    });

    test('ignora resposta atrasada de outra conta', () {
      final cache = SessionCache();
      expect(cache.read<String>('b', 'k'), isNull);
      cache.write('a', 'k', 'dado de a');
      expect(cache.read<String>('b', 'k'), isNull);
    });

    test('forget e clear removem as cópias', () {
      final cache = SessionCache()
        ..write('a', 'k1', 'um')
        ..write('a', 'k2', 'dois');
      cache.forget('a', 'k1');
      expect(cache.read<String>('a', 'k1'), isNull);
      expect(cache.read<String>('a', 'k2'), 'dois');
      cache.clear();
      expect(cache.read<String>('a', 'k2'), isNull);
    });

    test(
      'cachedThenServer emite a cópia e depois a resposta do servidor',
      () async {
        final cache = SessionCache();
        expect(
          await cachedThenServer(cache, 'a', 'k', () async => 1).toList(),
          [1],
        );
        expect(
          await cachedThenServer(cache, 'a', 'k', () async => 2).toList(),
          [1, 2],
        );
        expect(cache.read<int>('a', 'k'), 2);
      },
    );

    test(
      'falha do servidor chega depois da cópia, sem ser escondida',
      () async {
        final cache = SessionCache()..write('a', 'k', 1);
        final events = <Object>[];
        await cachedThenServer<int>(
          cache,
          'a',
          'k',
          () async => throw StateError('sem conexão'),
        ).handleError(events.add).forEach(events.add);
        expect(events.first, 1);
        expect(events.last, isA<StateError>());
        expect(cache.read<int>('a', 'k'), 1);
      },
    );
  });

  group('cachedThenStream', () {
    test('emite a cópia, repassa a origem e guarda o último valor', () async {
      final cache = SessionCache()..write('a', 'k', 1);
      final source = StreamController<int>();
      final values = <int>[];
      final sub = cachedThenStream(
        cache,
        'a',
        'k',
        source.stream,
      ).listen(values.add);
      source.add(2);
      await pumpEventQueue();
      expect(values, [1, 2]);
      expect(cache.read<int>('a', 'k'), 2);
      await sub.cancel();
    });

    test('cancelar solta a consulta de origem na hora', () async {
      // Com `async*` + `await for`, a origem só seria solta no evento seguinte
      // e o listener do Firestore sobreviveria ao fechamento da tela.
      var cancelled = false;
      final source = StreamController<int>(onCancel: () => cancelled = true);
      final sub = cachedThenStream(
        SessionCache(),
        'a',
        'k',
        source.stream,
      ).listen((_) {});
      source.add(1);
      await pumpEventQueue();
      await sub.cancel();
      expect(cancelled, isTrue);
    });
  });

  group('providers de grupo', () {
    late FakeAuth auth;
    late _GatedGroups groups;
    late ProviderContainer container;

    setUp(() {
      auth = FakeAuth();
      groups = _GatedGroups(auth)..records[_group.id] = _group;
      container = ProviderContainer(
        overrides: [groupRepositoryProvider.overrideWithValue(groups)],
      );
    });
    tearDown(() {
      container.dispose();
      auth.close();
    });

    test(
      'reabrir o grupo mostra a cópia enquanto o servidor responde',
      () async {
        const key = ('conta-a', 'g1');
        var sub = container.listen(groupDetailsProvider(key), (_, _) {});
        expect(sub.read().isLoading, isTrue);
        groups.gate.complete();
        await container.read(groupDetailsProvider(key).future);
        sub.close();
        await container.pump();

        // Tela fechada e aberta de novo: o servidor ainda não respondeu.
        groups.gate = Completer<void>();
        sub = container.listen(groupDetailsProvider(key), (_, _) {});
        await container.pump();
        expect(sub.read().value?.name, 'Pelada de Quinta');
        expect(groups.loads, 2, reason: 'a cópia não dispensa o servidor');
        groups.gate.complete();
        sub.close();
      },
    );

    test('outra conta não recebe a cópia da anterior', () async {
      var sub = container.listen(
        groupDetailsProvider(('conta-a', 'g1')),
        (_, _) {},
      );
      groups.gate.complete();
      await container.read(groupDetailsProvider(('conta-a', 'g1')).future);
      sub.close();

      groups.gate = Completer<void>();
      sub = container.listen(
        groupDetailsProvider(('conta-b', 'g1')),
        (_, _) {},
      );
      await container.pump();
      expect(sub.read().isLoading, isTrue);
      expect(sub.read().hasValue, isFalse);
      groups.gate.complete();
      sub.close();
    });

    test('a lista de grupos já prepara a tela de cada grupo', () async {
      await auth.signIn(
        email: 'a@whereisfut.test',
        password: 'SomenteDemo#2026',
      );
      final uid = auth.user!.uid;
      groups.owners[_group.id] = uid;
      groups.gate.complete();
      final listSub = container.listen(myGroupsProvider(uid), (_, _) {});
      await container.read(myGroupsProvider(uid).future);

      groups.gate = Completer<void>();
      final sub = container.listen(
        groupDetailsProvider((uid, _group.id)),
        (_, _) {},
      );
      await container.pump();
      expect(sub.read().value?.name, 'Pelada de Quinta');
      groups.gate.complete();
      sub.close();
      listSub.close();
    });
  });
}
