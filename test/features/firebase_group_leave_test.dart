// As interfaces FlutterFire são substituídas somente neste teste do repositório.
// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/groups/data/firebase_group_repository.dart';
import 'package:where_is_fut/features/matches/domain/match_repository.dart';

typedef _Data = Map<String, dynamic>;

final class _User implements User {
  @override
  final String uid;
  _User(this.uid);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Auth implements FirebaseAuth {
  String uid = 'jogador';
  @override
  User get currentUser => _User(uid);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Metadata implements SnapshotMetadata {
  @override
  final bool hasPendingWrites;
  @override
  final bool isFromCache;
  const _Metadata({this.hasPendingWrites = false, this.isFromCache = false});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Snapshot implements DocumentSnapshot<_Data> {
  final _Data? value;
  @override
  final SnapshotMetadata metadata;
  _Snapshot(this.value, {this.metadata = const _Metadata()});

  @override
  _Data? data() => value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _MatchSnapshot implements QueryDocumentSnapshot<_Data> {
  @override
  final String id;
  _MatchSnapshot(this.id);

  @override
  _Data data() => {
    'inscricoes': {'jogador': {}},
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _MatchesSnapshot implements QuerySnapshot<_Data> {
  @override
  List<QueryDocumentSnapshot<_Data>> get docs => [_MatchSnapshot('partida')];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Firestore implements FirebaseFirestore {
  final _Auth auth;
  _Firestore(this.auth);

  _Data? membership = {'ativo': true, 'papel': 'jogador'};
  final events = <String>[];
  final paths = <String>[];
  int reads = 0;
  int writes = 0;
  Future<void> Function()? onWrite;
  void Function(int read)? onRead;
  SnapshotMetadata initialMetadata = const _Metadata();
  SnapshotMetadata confirmationMetadata = const _Metadata();

  @override
  DocumentReference<_Data> doc(String documentPath) {
    paths.add(documentPath);
    // A cópia da foto no grupo sai antes do vínculo.
    if (documentPath == 'groups/grupo/fotos/jogador') {
      return _PhotoReference(this);
    }
    expect(documentPath, 'groups/grupo/members/jogador');
    return _MembershipReference(this);
  }

  @override
  CollectionReference<_Data> collection(String collectionPath) {
    expect(collectionPath, 'groups/grupo/matches');
    return _OpenMatches(this);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _PhotoReference implements DocumentReference<_Data> {
  final _Firestore state;
  _PhotoReference(this.state);

  @override
  Future<void> delete() async => state.events.add('apagar-foto');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _MembershipReference implements DocumentReference<_Data> {
  final _Firestore state;
  _MembershipReference(this.state);

  @override
  Future<DocumentSnapshot<_Data>> get([GetOptions? options]) async {
    expect(options?.source, Source.server);
    state.events.add('ler-vinculo');
    state.reads++;
    state.onRead?.call(state.reads);
    return _Snapshot(
      state.membership == null ? null : Map.of(state.membership!),
      metadata: state.reads > 1
          ? state.confirmationMetadata
          : state.initialMetadata,
    );
  }

  @override
  Future<void> update(Map<Object, Object?> data) async {
    state.events.add('inativar');
    state.writes++;
    expect(data, {'ativo': false});
    if (state.onWrite case final onWrite?) {
      await onWrite();
    } else {
      state.membership!['ativo'] = false;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _OpenMatches implements CollectionReference<_Data> {
  final _Firestore state;
  _OpenMatches(this.state);

  @override
  Query<_Data> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) {
    expect(field, 'status');
    expect(isEqualTo, 'aberta');
    return this;
  }

  @override
  Future<QuerySnapshot<_Data>> get([GetOptions? options]) async {
    expect(options?.source, Source.server);
    state.events.add('listar-partidas');
    return _MatchesSnapshot();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Matches implements MatchRepository {
  final _Firestore state;
  _Matches(this.state);
  int cancellations = 0;

  @override
  Future<AttendanceResult> cancel(
    String groupId,
    String matchId, {
    required String operationId,
  }) async {
    expect(groupId, 'grupo');
    expect(matchId, 'partida');
    expect(operationId, isNotEmpty);
    expect(state.membership?['ativo'], isTrue);
    cancellations++;
    state.events.add('cancelar-presenca');
    return const AttendanceResult(
      status: AttendanceStatus.cancelado,
      promotedCount: 1,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Auth auth;
  late _Firestore firestore;
  late _Matches matches;
  late FirebaseGroupRepository repository;
  final writeError = FirebaseException(
    plugin: 'cloud_firestore',
    code: 'permission-denied',
    message: 'Confirmação da escrita perdida.',
  );

  setUp(() {
    auth = _Auth();
    firestore = _Firestore(auth);
    matches = _Matches(firestore);
    repository = FirebaseGroupRepository(firestore, auth, matches: matches);
  });

  test('cancela a presença ainda ativa antes de inativar o vínculo', () async {
    await repository.leaveGroup('grupo');

    expect(firestore.events, [
      'ler-vinculo',
      'listar-partidas',
      'cancelar-presenca',
      'apagar-foto',
      'inativar',
    ]);
    expect(matches.cancellations, 1);
    expect(firestore.reads, 1);
    expect(firestore.membership?['ativo'], isFalse);
  });

  test(
    'confirma no servidor uma saída aplicada cuja resposta falhou',
    () async {
      firestore.onWrite = () async {
        firestore.membership!['ativo'] = false;
        throw writeError;
      };

      await repository.leaveGroup('grupo');

      expect(firestore.reads, 2);
      expect(firestore.writes, 1);
      expect(matches.cancellations, 1);
      expect(firestore.events.last, 'ler-vinculo');
    },
  );

  test(
    'preserva a falha original se o servidor mantém o vínculo ativo',
    () async {
      firestore.onWrite = () async => throw writeError;

      await expectLater(
        repository.leaveGroup('grupo'),
        throwsA(same(writeError)),
      );

      expect(firestore.membership?['ativo'], isTrue);
      expect(firestore.writes, 1);
    },
  );

  test('preserva a falha original quando a confirmação também falha', () async {
    firestore.onWrite = () async => throw writeError;
    firestore.onRead = (read) {
      if (read == 2) {
        throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
      }
    };

    await expectLater(
      repository.leaveGroup('grupo'),
      throwsA(same(writeError)),
    );
  });

  for (final metadata in [
    const _Metadata(hasPendingWrites: true),
    const _Metadata(isFromCache: true),
  ]) {
    test(
      'não aceita estado inativo sem confirmação do servidor: '
      'pendente=${metadata.hasPendingWrites}, cache=${metadata.isFromCache}',
      () async {
        firestore.confirmationMetadata = metadata;
        firestore.onWrite = () async {
          firestore.membership!['ativo'] = false;
          throw writeError;
        };

        await expectLater(
          repository.leaveGroup('grupo'),
          throwsA(same(writeError)),
        );
      },
    );
  }

  test(
    'documento ausente não comprova uma saída após erro de escrita',
    () async {
      firestore.onWrite = () async {
        firestore.membership = null;
        throw writeError;
      };

      await expectLater(
        repository.leaveGroup('grupo'),
        throwsA(same(writeError)),
      );
    },
  );

  test(
    'troca de conta após a escrita não confirma a saída de outra sessão',
    () async {
      firestore.onWrite = () async {
        firestore.membership!['ativo'] = false;
        auth.uid = 'outra-conta';
        throw writeError;
      };

      await expectLater(repository.leaveGroup('grupo'), throwsStateError);

      expect(firestore.reads, 1);
      expect(firestore.paths, [
        'groups/grupo/members/jogador',
        'groups/grupo/fotos/jogador',
      ]);
    },
  );

  test('troca de conta durante a confirmação também impede sucesso', () async {
    firestore.onWrite = () async {
      firestore.membership!['ativo'] = false;
      throw writeError;
    };
    firestore.onRead = (read) {
      if (read == 2) auth.uid = 'outra-conta';
    };

    await expectLater(repository.leaveGroup('grupo'), throwsStateError);
  });

  test(
    'troca de conta na leitura inicial impede sucesso e novas operações',
    () async {
      firestore.membership!['ativo'] = false;
      firestore.onRead = (_) => auth.uid = 'outra-conta';

      await expectLater(repository.leaveGroup('grupo'), throwsStateError);

      expect(firestore.writes, 0);
      expect(matches.cancellations, 0);
    },
  );

  test(
    'nova tentativa com vínculo já inativo não repete cancelamento',
    () async {
      firestore.membership!['ativo'] = false;

      await repository.leaveGroup('grupo');

      expect(firestore.writes, 0);
      expect(matches.cancellations, 0);
    },
  );

  for (final metadata in [
    const _Metadata(hasPendingWrites: true),
    const _Metadata(isFromCache: true),
  ]) {
    test(
      'não declara saída concluída a partir de vínculo inativo local: '
      'pendente=${metadata.hasPendingWrites}, cache=${metadata.isFromCache}',
      () async {
        firestore.membership!['ativo'] = false;
        firestore.initialMetadata = metadata;

        await expectLater(repository.leaveGroup('grupo'), throwsStateError);

        expect(firestore.writes, 0);
        expect(matches.cancellations, 0);
      },
    );
  }

  test(
    'troca de conta durante escrita bem-sucedida também é recusada',
    () async {
      firestore.onWrite = () async {
        firestore.membership!['ativo'] = false;
        auth.uid = 'outra-conta';
      };

      await expectLater(repository.leaveGroup('grupo'), throwsStateError);
    },
  );

  test(
    'erro de programação não é ocultado por uma leitura posterior',
    () async {
      final failure = StateError('Falha inesperada.');
      firestore.onWrite = () async {
        firestore.membership!['ativo'] = false;
        throw failure;
      };

      await expectLater(repository.leaveGroup('grupo'), throwsA(same(failure)));

      expect(firestore.reads, 1);
    },
  );
}
