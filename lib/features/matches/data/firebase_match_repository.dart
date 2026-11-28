import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/firebase/spark_documents.dart';
import '../../../core/utils/operation_id.dart';
import '../../../core/utils/plural.dart';
import '../../groups/domain/weekly_match.dart';
import '../domain/match_repository.dart';

/// Cancelar a partida apaga o documento; quem estiver com ela aberta recebe
/// esta mensagem.
const cancelledMatchMessage = 'Esta partida foi cancelada.';

final class FirebaseMatchRepository implements MatchRepository {
  FirebaseMatchRepository(this._firestore, this._auth);
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  CollectionReference<Map<String, dynamic>> _matches(String groupId) =>
      _firestore.collection('groups').doc(groupId).collection('matches');
  FootballMatch _match(
    String groupId,
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    if (data == null) throw StateError(cancelledMatchMessage);
    final date = data['dataHora'];
    final total = data['limiteJogadores'];
    final keepers = data['limiteGoleiros'];
    final lineCount = data['confirmadosLinha'];
    final keeperCount = data['confirmadosGoleiros'];
    final version = data['versaoElenco'];
    if (date is! Timestamp ||
        total is! int ||
        keepers is! int ||
        lineCount is! int ||
        keeperCount is! int ||
        version is! int ||
        total < 1 ||
        keepers < 0 ||
        keepers > total) {
      throw const FormatException('Dados de partida inválidos.');
    }
    final status = switch (data['status']) {
      'aberta' => MatchStatus.aberta,
      'em_andamento' => MatchStatus.emAndamento,
      'finalizada' => MatchStatus.finalizada,
      _ => throw const FormatException('Estado de partida inválido.'),
    };
    return FootballMatch(
      id: document.id,
      groupId: groupId,
      startsAt: date.toDate(),
      maxPlayers: total,
      maxGoalkeepers: keepers,
      status: status,
      confirmedPlayers: lineCount,
      confirmedGoalkeepers: keeperCount,
      rosterVersion: version,
    );
  }

  AttendanceStatus _status(dynamic value) => switch (value) {
    'confirmado' => AttendanceStatus.confirmado,
    'espera' => AttendanceStatus.espera,
    'cancelado' => AttendanceStatus.cancelado,
    _ => throw const FormatException('Presença inválida.'),
  };
  @override
  Future<List<FootballMatch>> listMatches(String groupId) async {
    final snapshot = await _matches(groupId)
        .orderBy('dataHora', descending: true)
        .get(const GetOptions(source: Source.server));
    return snapshot.docs
        .map((document) => _match(groupId, document))
        .toList(growable: false);
  }

  @override
  Stream<List<FootballMatch>> watchMatches(String groupId) =>
      _matches(groupId)
          .orderBy('dataHora', descending: true)
          .snapshots(includeMetadataChanges: true)
          .where((snapshot) => !snapshot.metadata.isFromCache)
          .map(
            (snapshot) => snapshot.docs
                .map((document) => _match(groupId, document))
                .toList(growable: false),
          );
  @override
  Stream<FootballMatch> watchMatch(String groupId, String matchId) =>
      _matches(groupId)
          .doc(matchId)
          .snapshots(includeMetadataChanges: true)
          .where((snapshot) => !snapshot.metadata.isFromCache)
          .map((document) => _match(groupId, document));

  @override
  Stream<List<AttendanceEntry>> watchAttendance(
    String groupId,
    String matchId,
  ) => _matches(groupId)
      .doc(matchId)
      .snapshots(includeMetadataChanges: true)
      .where((s) => !s.metadata.isFromCache)
      .map((snapshot) {
        final d = snapshot.data();
        if (d == null) throw StateError(cancelledMatchMessage);
        if (d['schemaVersion'] != 2) {
          throw StateError(
            'Esta partida precisa ser recriada no modelo Spark.',
          );
        }
        final entries = Map<String, dynamic>.from(d['inscricoes'] as Map);
        final confirmed = [...d['linha'] as List, ...d['goleiros'] as List];
        return entries.entries.map((e) {
          final v = Map<String, dynamic>.from(e.value as Map);
          return AttendanceEntry(
            uid: e.key,
            status: confirmed.contains(e.key)
                ? AttendanceStatus.confirmado
                : AttendanceStatus.espera,
            category: SpotCategory.values.byName(v['categoriaVaga'] as String),
            order: v['ordemEntrada'] as int,
          );
        }).toList()..sort((a, b) => a.order.compareTo(b.order));
      });
  @override
  Future<String> createMatch(
    String groupId,
    MatchDraft draft, {
    required String operationId,
  }) async {
    final uid = requireUid(_auth), id = stableId('$uid:$groupId:$operationId');
    final ref = _matches(groupId).doc(id),
        receipt = _firestore.doc(
          'users/$uid/operations/criarPartida_$operationId',
        );
    final input = {
      'dataHora': Timestamp.fromDate(draft.startsAt.toUtc()),
      'limiteJogadores': draft.maxPlayers,
      'limiteGoleiros': draft.maxGoalkeepers,
    };
    await _firestore.runTransaction((tx) async {
      final previous = await tx.get(receipt);
      final existing = await tx.get(ref);
      if (previous.exists) {
        if (previous.data()?['groupId'] != groupId ||
            previous.data()?['matchId'] != id ||
            input.entries.any((e) => existing.data()?[e.key] != e.value)) {
          throw StateError('Esta tentativa já foi usada com outros dados.');
        }
        return;
      }
      _create(tx, groupId, id, input, uid: uid, operationId: operationId);
    });
    return id;
  }

  /// Partida aberta e vazia, com o recibo de criação que as regras exigem.
  void _create(
    Transaction tx,
    String groupId,
    String matchId,
    Map<String, Object> input, {
    required String uid,
    required String operationId,
  }) {
    tx.set(_matches(groupId).doc(matchId), {
      ...input,
      'schemaVersion': 2,
      'status': 'aberta',
      'confirmadosLinha': 0,
      'confirmadosGoleiros': 0,
      'proximaOrdem': 1,
      'versaoElenco': 0,
      'linha': <String>[],
      'goleiros': <String>[],
      'esperaLinha': <String>[],
      'esperaGoleiros': <String>[],
      'inscricoes': <String, dynamic>{},
      'ultimaOperacao': null,
      'criadoEm': FieldValue.serverTimestamp(),
      'atualizadoEm': FieldValue.serverTimestamp(),
      'criadoPorUid': uid,
      'creationOperationId': operationId,
    });
    tx.set(_firestore.doc('users/$uid/operations/criarPartida_$operationId'), {
      'tipo': 'criarPartida',
      'groupId': groupId,
      'matchId': matchId,
      'criadoEm': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<String?> ensureWeeklyMatch(
    String groupId,
    WeeklyOccurrence occurrence,
  ) async {
    final uid = requireUid(_auth), operationId = createOperationId();
    final groupRef = _firestore.doc('groups/$groupId');
    final ref = _matches(groupId).doc(occurrence.matchId);
    // Partida criada à mão no mesmo dia (no fuso do grupo): a semana só é
    // marcada, sem duplicar. Consultas não entram em transações no cliente;
    // a corrida com uma criação manual simultânea é aceitável.
    final sameDay = await _matches(groupId)
        .where(
          'dataHora',
          isGreaterThanOrEqualTo: Timestamp.fromDate(occurrence.day),
        )
        .where('dataHora', isLessThan: Timestamp.fromDate(occurrence.nextDay))
        .limit(1)
        .get(const GetOptions(source: Source.server));
    return _firestore.runTransaction<String?>((tx) async {
      // Ler o grupo e a partida na transação faz a segunda pessoa, se duas
      // abrirem o grupo ao mesmo tempo, repetir a tentativa e ver a semana
      // já marcada.
      final weekly = (await tx.get(groupRef)).data()?['recorrencia'];
      final existing = await tx.get(ref);
      if (weekly is! Map ||
          weekly['ativa'] != true ||
          weekly['ultimaCriada'] == occurrence.key) {
        return null;
      }
      final created = !existing.exists && sameDay.docs.isEmpty;
      if (created) {
        _create(
          tx,
          groupId,
          occurrence.matchId,
          {
            'dataHora': Timestamp.fromDate(occurrence.startsAt),
            'limiteJogadores': weekly['limiteJogadores'] as int,
            'limiteGoleiros': weekly['limiteGoleiros'] as int,
          },
          uid: uid,
          operationId: operationId,
        );
      }
      tx.update(groupRef, {
        'recorrencia.ultimaCriada': occurrence.key,
        'atualizadoEm': FieldValue.serverTimestamp(),
      });
      return created ? occurrence.matchId : null;
    });
  }

  /// Confere, dentro da transação, se a pessoa ainda é responsável ativa e
  /// se a partida segue aberta. Devolve a recusa em vez de lançá-la: no
  /// Android, um erro lançado na transação pode virar falha genérica.
  Future<StateError?> _checkManagedOpenMatch(
    Transaction tx,
    String groupId,
    Map<String, dynamic>? match,
    String action,
  ) async {
    final uid = requireUid(_auth);
    final actor = (await tx.get(_firestore.doc('groups/$groupId/members/$uid')))
        .data();
    if (actor?['ativo'] != true || actor?['papel'] == 'jogador') {
      return StateError('Apenas responsáveis podem $action a partida.');
    }
    if (match == null) return StateError(cancelledMatchMessage);
    if (match['schemaVersion'] != 2) {
      return StateError('Recrie esta partida no modelo Spark.');
    }
    if (match['status'] != 'aberta') {
      return StateError(
        'A partida já começou. Só é possível $action antes do início.',
      );
    }
    return null;
  }

  @override
  Future<void> updateMatch(
    String groupId,
    String matchId,
    MatchDraft draft,
  ) async {
    final ref = _matches(groupId).doc(matchId);
    final refusal = await _firestore.runTransaction<StateError?>((tx) async {
      final d = (await tx.get(ref)).data();
      final blocked = await _checkManagedOpenMatch(tx, groupId, d, 'editar');
      if (blocked != null) return blocked;
      final line = (d!['linha'] as List).length;
      final keepers = (d['goleiros'] as List).length;
      if (draft.maxGoalkeepers < keepers) {
        return StateError(
          'Já há ${plural(keepers, 'goleiro confirmado', 'goleiros confirmados')}. '
          'Reserve pelo menos $keepers ${keepers == 1 ? 'vaga' : 'vagas'} para goleiros.',
        );
      }
      if (draft.maxPlayers - draft.maxGoalkeepers < line) {
        return StateError(
          'Já há ${plural(line, 'confirmado', 'confirmados')} na linha. '
          'Use pelo menos ${line + draft.maxGoalkeepers} vagas no total.',
        );
      }
      tx.update(ref, {
        'dataHora': Timestamp.fromDate(draft.startsAt.toUtc()),
        'limiteJogadores': draft.maxPlayers,
        'limiteGoleiros': draft.maxGoalkeepers,
        'atualizadoEm': FieldValue.serverTimestamp(),
      });
      return null;
    });
    if (refusal != null) throw refusal;
    // Vagas novas: a fila avança na ordem de chegada. Se falhar aqui, a
    // próxima confirmação ou cancelamento de qualquer integrante completa.
    try {
      await _prepare(groupId, matchId);
    } on FirebaseException {
      // A edição já foi gravada; o preenchimento é retomado depois.
    } on StateError {
      // Idem: a fila mudou ou a partida começou nesse intervalo.
    }
  }

  @override
  Future<void> deleteMatch(String groupId, String matchId) async {
    final ref = _matches(groupId).doc(matchId);
    final refusal = await _firestore.runTransaction<StateError?>((tx) async {
      final d = (await tx.get(ref)).data();
      // Já apagada por outro responsável: nada a fazer.
      if (d == null) return null;
      final blocked = await _checkManagedOpenMatch(tx, groupId, d, 'cancelar');
      if (blocked != null) return blocked;
      tx.delete(ref);
      return null;
    });
    if (refusal != null) throw refusal;
  }

  AttendanceResult _result(Map<String, dynamic> d) => AttendanceResult(
    status: _status(d['status']),
    promotedCount: d['alvoUid'] != null && d['tipo'] != 'limparInativo' ? 1 : 0,
  );
  void _sameRequest(Map<String, dynamic> d, String type, String? category) {
    if (d['tipo'] != type || (category != null && d['categoria'] != category)) {
      throw StateError('Esta tentativa já foi usada com outros dados.');
    }
  }

  Future<Map<String, dynamic>> _change(
    String groupId,
    String matchId,
    String type,
    String operationId, {
    String? category,
    String? target,
  }) async {
    final uid = requireUid(_auth), ref = _matches(groupId).doc(matchId);
    final receipt = ref.collection('operations').doc('${uid}_$operationId');
    for (var attempt = 0; attempt < 5; attempt++) {
      int? readVersion;
      try {
        return await _firestore.runTransaction<Map<String, dynamic>>((
          tx,
        ) async {
          final previous = await tx.get(receipt);
          if (previous.exists) {
            _sameRequest(previous.data()!, type, category);
            return previous.data()!;
          }
          final d = (await tx.get(ref)).data();
          readVersion = d?['versaoElenco'] as int?;
          final actor = (await tx.get(
            _firestore.doc('groups/$groupId/members/$uid'),
          )).data();
          if (d == null) throw StateError(cancelledMatchMessage);
          if (d['schemaVersion'] != 2) {
            throw StateError('Recrie esta partida no modelo Spark.');
          }
          if (d['status'] != 'aberta') {
            throw StateError(
              'A lista só pode ser alterada enquanto a partida está aberta.',
            );
          }
          if (actor?['ativo'] != true) {
            throw StateError('Você não participa deste grupo.');
          }
          final entries = Map<String, dynamic>.from(d['inscricoes'] as Map);
          final lists = {
            for (final k in [
              'linha',
              'goleiros',
              'esperaLinha',
              'esperaGoleiros',
            ])
              k: List<String>.from(d[k] as List),
          };
          final mine = entries[uid] as Map?;
          final c =
              category ??
              (mine?['categoriaVaga'] as String? ??
                  (actor!['posicaoNoGrupo'] == 'goleiro'
                      ? 'goleiro'
                      : 'linha'));
          final confirmed = lists[c == 'linha' ? 'linha' : 'goleiros']!,
              waiting = lists[c == 'linha' ? 'esperaLinha' : 'esperaGoleiros']!;
          final capacity = c == 'linha'
              ? (d['limiteJogadores'] as int) - (d['limiteGoleiros'] as int)
              : d['limiteGoleiros'] as int;
          var next = d['proximaOrdem'] as int;
          String? promoted;
          if (type == 'confirmarPresenca' && mine == null) {
            if (entries.length >= 200) {
              throw StateError('Esta partida atingiu 200 inscrições ativas.');
            }
            entries[uid] = {'categoriaVaga': c, 'ordemEntrada': next++};
            (confirmed.length < capacity && waiting.isEmpty
                    ? confirmed
                    : waiting)
                .add(uid);
          } else if (type == 'cancelarPresenca') {
            if (confirmed.remove(uid) && waiting.isNotEmpty) {
              promoted = waiting.removeAt(0);
              confirmed.add(promoted);
            }
            waiting.remove(uid);
            entries.remove(uid);
          } else if (type == 'promoverEspera' || type == 'avancarFila') {
            if (waiting.isEmpty || confirmed.length >= capacity) {
              throw StateError(
                'Não há vaga livre e integrante elegível nessa fila.',
              );
            }
            promoted = waiting.removeAt(0);
            confirmed.add(promoted);
          } else if (type == 'limparInativo') {
            if (!entries.containsKey(target)) {
              return {'status': 'cancelado', 'alvoUid': null, 'tipo': type};
            }
            final person = (await tx.get(
              _firestore.doc('groups/$groupId/members/$target'),
            )).data();
            if (person?['ativo'] == true) {
              throw StateError('O integrante continua ativo.');
            }
            for (final list in lists.values) {
              list.remove(target);
            }
            entries.remove(target);
          }
          if (promoted != null) {
            final person = (await tx.get(
              _firestore.doc('groups/$groupId/members/$promoted'),
            )).data();
            if (person?['ativo'] != true) {
              throw StateError(
                'A fila mudou. Tente novamente para atualizar os integrantes.',
              );
            }
          }
          final op = {
            'id': operationId,
            'autorUid': uid,
            'tipo': type,
            'categoria': c,
            'alvoUid': type == 'limparInativo' ? target : promoted,
          };
          final version = (d['versaoElenco'] as int) + 1;
          final status = entries.containsKey(uid)
              ? (lists['linha']!.contains(uid) ||
                        lists['goleiros']!.contains(uid)
                    ? 'confirmado'
                    : 'espera')
              : 'cancelado';
          final result = {
            ...op,
            'versaoElenco': version,
            'status': status,
            'criadoEm': FieldValue.serverTimestamp(),
          };
          tx.update(ref, {
            ...lists,
            'inscricoes': entries,
            'proximaOrdem': next,
            'versaoElenco': version,
            'confirmadosLinha': lists['linha']!.length,
            'confirmadosGoleiros': lists['goleiros']!.length,
            'ultimaOperacao': op,
            'atualizadoEm': FieldValue.serverTimestamp(),
          });
          tx.set(receipt, result);
          return result;
        });
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied' ||
            attempt == 4 ||
            readVersion == null) {
          rethrow;
        }
        final latest = (await ref.get(const GetOptions(source: Source.server)))
            .data();
        if (latest?['versaoElenco'] == readVersion) rethrow;
      }
    }
    throw StateError('A lista está sendo atualizada. Tente novamente.');
  }

  Future<void> _prepare(
    String groupId,
    String matchId, {
    bool fill = true,
  }) async {
    final ref = _matches(groupId).doc(matchId);
    var d = (await ref.get(const GetOptions(source: Source.server))).data();
    if (d == null || d['status'] != 'aberta') return;
    final members = await _firestore
        .collection('groups')
        .doc(groupId)
        .collection('members')
        .where('ativo', isEqualTo: true)
        .get(const GetOptions(source: Source.server));
    final active = members.docs.map((e) => e.id).toSet();
    for (final uid in (d['inscricoes'] as Map).keys.cast<String>().toList()) {
      if (!active.contains(uid)) {
        await _change(
          groupId,
          matchId,
          'limparInativo',
          createOperationId(),
          target: uid,
        );
      }
    }
    if (!fill) return;
    for (final c in ['linha', 'goleiro']) {
      for (var i = 0; i < 100; i++) {
        d = (await ref.get(const GetOptions(source: Source.server))).data()!;
        final queue =
            d[c == 'linha' ? 'esperaLinha' : 'esperaGoleiros'] as List;
        final count = (d[c == 'linha' ? 'linha' : 'goleiros'] as List).length;
        final capacity = c == 'linha'
            ? (d['limiteJogadores'] as int) - (d['limiteGoleiros'] as int)
            : d['limiteGoleiros'] as int;
        if (queue.isEmpty || count >= capacity) break;
        await _change(
          groupId,
          matchId,
          'avancarFila',
          createOperationId(),
          category: c,
        );
      }
    }
  }

  Future<AttendanceResult> _execute(
    String g,
    String m,
    String type,
    String id, {
    String? category,
  }) async {
    final uid = requireUid(_auth);
    final previous = await _matches(g)
        .doc(m)
        .collection('operations')
        .doc('${uid}_$id')
        .get(const GetOptions(source: Source.server));
    if (previous.exists) {
      _sameRequest(previous.data()!, type, category);
      return _result(previous.data()!);
    }
    await _prepare(g, m, fill: type != 'promoverEspera');
    return _result(await _change(g, m, type, id, category: category));
  }

  @override
  Future<AttendanceResult> confirm(
    String g,
    String m, {
    required String operationId,
  }) => _execute(g, m, 'confirmarPresenca', operationId);
  @override
  Future<AttendanceResult> cancel(
    String g,
    String m, {
    required String operationId,
  }) => _execute(g, m, 'cancelarPresenca', operationId);
  @override
  Future<int> promote(
    String g,
    String m,
    SpotCategory category, {
    required String operationId,
  }) async => (await _execute(
    g,
    m,
    'promoverEspera',
    operationId,
    category: category.name,
  )).promotedCount;
}
