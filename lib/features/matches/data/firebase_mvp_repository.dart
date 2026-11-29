import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/utils/operation_id.dart';
import '../../cards/domain/player_career.dart';
import '../domain/mvp_vote.dart';

/// Votação de craque no Spark: as regras validam cada voto, a apuração e o
/// bônus; o aplicativo apenas propõe as transações.
final class FirebaseMvpRepository implements MvpRepository {
  FirebaseMvpRepository(this._db, this._auth, this.uid);
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final String uid;

  void _session() {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('Entre novamente nesta conta.');
    }
  }

  DocumentReference<Map<String, dynamic>> _match(String g, String m) =>
      _db.doc('groups/$g/matches/$m');
  DocumentReference<Map<String, dynamic>> _tally(String g, String m) =>
      _match(g, m).collection('mvp').doc('apuracao');
  DocumentReference<Map<String, dynamic>> _vote(String g, String m) =>
      _match(g, m).collection('mvpVotes').doc(uid);
  DocumentReference<Map<String, dynamic>> _player(
    String g,
    String m,
    String draw,
    String player,
  ) => _match(
    g,
    m,
  ).collection('lineups').doc(draw).collection('players').doc(player);

  @override
  Future<Map<String, MvpTally>> tallies(String g, List<String> ids) async {
    _session();
    final docs = await Future.wait(
      ids.map((m) => _tally(g, m).get(const GetOptions(source: Source.server))),
    );
    _session();
    return {
      for (var i = 0; i < ids.length; i++)
        ids[i]: MvpTally.fromMap(docs[i].data()),
    };
  }

  @override
  Stream<MvpBallot> watch(String g, String m) {
    final subscriptions = <StreamSubscription<Object?>>[];
    late final StreamController<MvpBallot> controller;
    Map<String, dynamic>? game;
    var tally = MvpTally.empty;
    String? mine;
    var ready = 0;
    void emit() {
      if (ready != 7 || controller.isClosed) return;
      final j = Map<String, dynamic>.from(game?['jogo'] as Map? ?? {});
      controller.add(
        MvpBallot(
          finishedAt: game?['status'] == 'finalizada'
              ? (j['finalizadaEm'] as Timestamp?)?.toDate()
              : null,
          durationMs: j['tempoMs'] as int? ?? 0,
          tally: tally,
          myVote: mine,
        ),
      );
    }

    void fail(Object error, StackTrace stack) {
      if (!controller.isClosed) controller.addError(error, stack);
    }

    controller = StreamController<MvpBallot>(
      onListen: () {
        subscriptions
          ..add(
            _match(g, m).snapshots().listen((s) {
              try {
                _session();
                if (!s.exists) throw StateError('Partida não encontrada.');
                game = s.data();
                ready |= 1;
                emit();
              } catch (e, st) {
                fail(e, st);
              }
            }, onError: fail),
          )
          ..add(
            _tally(g, m).snapshots().listen((s) {
              try {
                tally = MvpTally.fromMap(s.data());
                ready |= 2;
                emit();
              } catch (e, st) {
                fail(e, st);
              }
            }, onError: fail),
          )
          ..add(
            _vote(g, m).snapshots().listen((s) {
              mine = s.data()?['votadoUid'] as String?;
              ready |= 4;
              emit();
            }, onError: fail),
          );
      },
      onCancel: () async {
        for (final s in subscriptions) {
          await s.cancel();
        }
      },
    );
    return controller.stream;
  }

  @override
  Future<void> vote(String g, String m, String target) async {
    _session();
    if (target == uid) throw StateError('Não é possível votar em si mesmo.');
    final tallyRef = _tally(g, m), voteRef = _vote(g, m);
    for (var attempt = 0; attempt < 5; attempt++) {
      int? read;
      try {
        await _db.runTransaction((tx) async {
          _session();
          final previous = await tx.get(voteRef);
          if (previous.exists) {
            if (previous.data()?['votadoUid'] == target) return;
            throw StateError('Seu voto já foi registrado.');
          }
          final game = (await tx.get(_match(g, m))).data();
          if (game == null || game['status'] != 'finalizada') {
            throw StateError('A votação abre quando a partida é encerrada.');
          }
          final draw = game['sorteioAtual'] as String;
          final me = await tx.get(_player(g, m, draw, uid)),
              them = await tx.get(_player(g, m, draw, target));
          if (!me.exists) {
            throw StateError('Somente quem jogou esta partida pode votar.');
          }
          if (!them.exists) {
            throw StateError('Escolha um jogador desta partida.');
          }
          final tally = MvpTally.fromMap((await tx.get(tallyRef)).data());
          read = tally.total;
          tx.set(voteRef, {
            'eleitorUid': uid,
            'votadoUid': target,
            'criadoEm': FieldValue.serverTimestamp(),
          });
          tx.set(tallyRef, {
            ...tally.withVote(uid, target).toMap(),
            'atualizadoEm': FieldValue.serverTimestamp(),
          });
        });
        return;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied' || read == null) rethrow;
        // Outro voto entrou entre a leitura e a gravação: repete com a apuração nova.
        final latest = MvpTally.fromMap(
          (await tallyRef.get(const GetOptions(source: Source.server))).data(),
        );
        if (latest.total == read || attempt == 4) {
          throw StateError(
            'O voto não foi aceito. A votação pode ter sido encerrada.',
          );
        }
      }
    }
  }

  @override
  Future<void> award(String g, String m, String winner) async {
    _session();
    final tallyRef = _tally(g, m),
        statsRef = _db.doc('playerStats/$winner'),
        proofId = createOperationId();
    for (var attempt = 0; attempt < 5; attempt++) {
      int? careerVersion;
      try {
        await _db.runTransaction((tx) async {
          _session();
          final game = (await tx.get(_match(g, m))).data();
          if (game == null || game['status'] != 'finalizada') {
            throw StateError('A partida ainda não foi encerrada.');
          }
          final tally = MvpTally.fromMap((await tx.get(tallyRef)).data());
          if (tally.awarded.containsKey(winner)) return;
          if (!tally.hasWinner || !tally.leaders.contains(winner)) {
            throw StateError('Este jogador não é o craque da partida.');
          }
          final j = Map<String, dynamic>.from(game['jogo'] as Map),
              before = PlayerCareer.fromMap((await tx.get(statsRef)).data()),
              after = MvpAward.apply(before, durationMs: j['tempoMs'] as int);
          careerVersion = before.version;
          tx.set(statsRef, {
            ...after.toMap(),
            'ultimaAplicacao': proofId,
            'atualizadoEm': FieldValue.serverTimestamp(),
          });
          tx.set(_db.doc('playerStats/$winner/premios/$proofId'), {
            'tipo': 'mvp',
            'groupId': g,
            'matchId': m,
            'uid': winner,
            'votos': tally.leaderVotes,
            'antes': before.toMap(),
            'depois': after.toMap(),
            'aplicadaPorUid': uid,
            'criadoEm': FieldValue.serverTimestamp(),
          });
          tx.update(tallyRef, {
            'premiados': {...tally.awarded, winner: proofId},
            'ultimoPremiado': winner,
            'atualizadoEm': FieldValue.serverTimestamp(),
          });
        });
        return;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied' ||
            attempt == 4 ||
            careerVersion == null) {
          rethrow;
        }
        // A carta mudou (outro resultado ou prêmio) entre a leitura e a gravação.
        final latest = PlayerCareer.fromMap(
          (await statsRef.get(const GetOptions(source: Source.server))).data(),
        );
        if (latest.version == careerVersion) rethrow;
      }
    }
  }
}
