import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../../core/utils/operation_id.dart';
import '../../cards/domain/player_career.dart';
import '../domain/balanced_team_draw.dart';
import '../domain/live_match_models.dart';
import '../domain/match_evolution_engine.dart';
import '../domain/match_outcome.dart';
import '../domain/team_rotation.dart';
import '../domain/teammate_history.dart';

final class FirebaseLiveMatchRepository implements LiveMatchRepository {
  FirebaseLiveMatchRepository(this._db, this._auth, this.uid);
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
  DocumentReference<Map<String, dynamic>> _draw(
    String g,
    String m,
    String id,
  ) => _match(g, m).collection('lineups').doc(id);
  DocumentReference<Map<String, dynamic>> _operation(
    String g,
    String m,
    String id,
  ) => _match(g, m).collection('liveOperations').doc(id);
  DocumentReference<Map<String, dynamic>> _proof(String player, String id) =>
      _db.doc('playerStats/$player/results/$id');
  LiveMatchState _state(Map<String, dynamic> d) {
    final j = Map<String, dynamic>.from(d['jogo'] as Map? ?? {});
    return LiveMatchState(
      status: d['status'] as String,
      drawId: d['sorteioAtual'] as String?,
      rosterVersion: d['versaoElenco'] as int,
      controllerUid: j['mesarioUid'] as String?,
      startedAt: (j['iniciadaEm'] as Timestamp?)?.toDate(),
      clockAt: (j['relogioEm'] as Timestamp?)?.toDate(),
      running: j['rodando'] as bool? ?? false,
      elapsedMs: j['tempoMs'] as int? ?? 0,
      version: j['versao'] as int? ?? 0,
      scoreA: j['placarA'] as int? ?? 0,
      scoreB: j['placarB'] as int? ?? 0,
      activeEvents: List<String>.from(j['eventosAtivos'] as List? ?? []),
      eventCount: j['eventosTotal'] as int? ?? 0,
      applied: j['evoluidos'] is Map
          ? Map<String, dynamic>.from(j['evoluidos'] as Map).keys.toList()
          : const [],
      lastOperation: j['ultimaOperacao'] as String?,
      rotation: j['rodizio'] is Map
          ? TeamRotation.fromMap(Map<String, dynamic>.from(j['rodizio'] as Map))
          : null,
    );
  }

  @override
  Future<LiveMatchState> read(String g, String m) async {
    _session();
    final d = (await _match(g, m).get(const GetOptions(source: Source.server)))
        .data();
    if (d == null) throw StateError('Partida não encontrada.');
    return _state(d);
  }

  @override
  Stream<LiveMatchState> watch(String g, String m) => _match(g, m)
      .snapshots(includeMetadataChanges: true)
      .where((s) => !s.metadata.isFromCache && !s.metadata.hasPendingWrites)
      .map((s) {
        _session();
        if (!s.exists) throw StateError('Partida não encontrada.');
        return _state(s.data()!);
      });
  @override
  Stream<List<LiveAction>> watchEvents(String g, String m) => _match(g, m)
      .collection('liveOperations')
      .orderBy('versao')
      .snapshots(includeMetadataChanges: true)
      .where((s) => !s.metadata.isFromCache && !s.metadata.hasPendingWrites)
      .map(
        (s) => s.docs
            .map((d) => LiveAction.fromMap(d.data()))
            .where((e) => scoreSheetActions.contains(e.type))
            .toList(),
      );
  @override
  Stream<List<TeamPlayer>> watchPlayers(String g, String m, String id) =>
      _draw(g, m, id)
          .collection('players')
          .snapshots(includeMetadataChanges: true)
          .where((s) => !s.metadata.isFromCache && !s.metadata.hasPendingWrites)
          .map((s) => s.docs.map((d) => TeamPlayer.fromMap(d.data())).toList());
  Future<TeamDraw> _loadDraw(String g, String m, String id) async {
    final d = (await _draw(
      g,
      m,
      id,
    ).get(const GetOptions(source: Source.server))).data();
    if (d == null) throw StateError('Sorteio não encontrado.');
    final p = await _draw(
      g,
      m,
      id,
    ).collection('players').get(const GetOptions(source: Source.server));
    final players = p.docs.map((p) => TeamPlayer.fromMap(p.data())).toList();
    final distinctTeams = players
        .map((p) => p.team)
        .where((t) => t.isNotEmpty)
        .toSet()
        .length;
    return TeamDraw(
      id: id,
      rosterVersion: d['versaoElenco'] as int,
      players: players,
      published: d['publicado'] as bool,
      teamCount:
          d['quantidadeEquipes'] as int? ??
          (distinctTeams >= 2 ? distinctTeams : 2),
      playersPerTeam: d['jogadoresPorTime'] as int?,
    );
  }

  @override
  Future<TeamDraw?> draw(String g, String m) async {
    final state = await read(g, m);
    return state.drawId == null ? null : _loadDraw(g, m, state.drawId!);
  }

  @override
  Future<void> setStrength(String g, String id, int? value) async {
    _session();
    if (value != null && (value < 50 || value > 99)) {
      throw ArgumentError('Use uma força entre 50 e 99.');
    }
    await _db.doc('groups/$g/members/$id').update({'forcaSorteio': value});
  }

  @override
  Future<TeamDraw> prepareTeams(
    String g,
    String m, {
    required String operationId,
    int teamCount = 2,
    int? playersPerTeam,
    bool separateTeammates = true,
  }) async {
    _session();
    final mr = _match(g, m), dr = _draw(g, m, operationId);
    final existing = await dr.get(const GetOptions(source: Source.server));
    if (existing.data()?['publicado'] == true) {
      return _loadDraw(g, m, operationId);
    }
    final d = (await mr.get(const GetOptions(source: Source.server))).data()!;
    if (d['status'] != 'aberta') {
      throw StateError('O sorteio só pode mudar antes de iniciar.');
    }
    final roster = List<String>.from([
          ...(d['linha'] as List),
          ...(d['goleiros'] as List),
        ]),
        version = d['versaoElenco'] as int;
    if (roster.length < 2) {
      throw StateError('Confirme pelo menos dois jogadores para sortear.');
    }
    final effectiveTeams = BalancedTeamDraw.resolveTeamCount(
      roster.length,
      teamCount: teamCount,
      playersPerTeam: playersPerTeam,
    );
    if (roster.length < effectiveTeams) {
      throw StateError(
        'Confirme pelo menos $effectiveTeams jogadores para dividir em $effectiveTeams equipes.',
      );
    }
    // O histórico das duplas é lido junto com as cartas, sem atrasar o sorteio.
    final historyLoad = separateTeammates
        ? _recentTeammates(g)
        : Future.value(TeammateHistory.empty);
    final playersLoad = _db
        .collection('groups/$g/members')
        .where('ativo', isEqualTo: true)
        .get(const GetOptions(source: Source.server))
        .then((members) {
          final byUid = {for (final p in members.docs) p.id: p.data()};
          return Future.wait(
            roster.map((id) async {
              final member = byUid[id];
              if (member == null) {
                throw StateError('A lista mudou. Atualize as presenças.');
              }
              final career = PlayerCareer.fromMap(
                (await _db
                        .doc('playerStats/$id')
                        .get(const GetOptions(source: Source.server)))
                    .data(),
              );
              return TeamPlayer(
                uid: id,
                name: member['nomeExibicao'] as String,
                position: member['posicaoNoGrupo'] as String,
                attributes: career.attributes,
                careerVersion: career.version,
                strengthOverride: member['forcaSorteio'] as int?,
              );
            }),
          );
        });
    final loaded = await Future.wait<Object>([playersLoad, historyLoad]);
    final sources = loaded[0] as List<TeamPlayer>,
        history = loaded[1] as TeammateHistory;
    final seed = operationId.codeUnits.fold<int>(
      2166136261,
      (v, c) => ((v ^ c) * 16777619) & 0x7fffffff,
    );
    _session();
    final assigned = await compute(_balance, (
      sources,
      seed,
      effectiveTeams,
      playersPerTeam,
      history.toMap(),
    ));
    await _db.runTransaction((tx) async {
      final old = await tx.get(dr), match = await tx.get(mr);
      if (old.exists) {
        if (old.data()?['versaoElenco'] != version) {
          throw StateError('A lista mudou. Faça um novo sorteio.');
        }
        return;
      }
      if (match.data()?['versaoElenco'] != version) {
        throw StateError('A lista mudou. Faça um novo sorteio.');
      }
      tx.set(dr, {
        'versaoElenco': version,
        'elenco': roster,
        'preparados': <String>[],
        'timeA': <String>[],
        'timeB': <String>[],
        'forcaA': 0,
        'forcaB': 0,
        'goleirosA': 0,
        'goleirosB': 0,
        'ultimoUid': null,
        'publicado': false,
        'criadoPorUid': uid,
        'criadoEm': FieldValue.serverTimestamp(),
        'publicadoEm': null,
        if (effectiveTeams != 2) 'quantidadeEquipes': effectiveTeams,
        'jogadoresPorTime': ?playersPerTeam,
      });
    });
    for (final player in assigned) {
      _session();
      final pr = dr.collection('players').doc(player.uid);
      await _db.runTransaction((tx) async {
        final meta = (await tx.get(dr)).data()!, old = await tx.get(pr);
        if (old.exists) {
          final saved = TeamPlayer.fromMap(old.data()!);
          if (saved.team != player.team ||
              saved.strength != player.strength ||
              saved.careerVersion != player.careerVersion) {
            throw StateError('As notas mudaram. Faça um novo sorteio.');
          }
          return;
        }
        if (meta['publicado'] == true) {
          throw StateError('O sorteio já foi publicado.');
        }
        final team = player.team;
        tx.set(pr, player.toMap());
        tx.update(dr, {
          'preparados': [...meta['preparados'] as List, player.uid],
          if (team == 'A' || team == 'B') ...{
            team == 'A' ? 'timeA' : 'timeB': [
              ...meta[team == 'A' ? 'timeA' : 'timeB'] as List,
              player.uid,
            ],
            team == 'A' ? 'forcaA' : 'forcaB':
                (meta[team == 'A' ? 'forcaA' : 'forcaB'] as int) +
                player.strength,
            team == 'A' ? 'goleirosA' : 'goleirosB':
                (meta[team == 'A' ? 'goleirosA' : 'goleirosB'] as int) +
                (player.keeper ? 1 : 0),
          },
          'ultimoUid': player.uid,
        });
      });
    }
    await _db.runTransaction((tx) async {
      final meta = (await tx.get(dr)).data()!,
          match = (await tx.get(mr)).data()!;
      if (meta['publicado'] == true) return;
      if (match['status'] != 'aberta' || match['versaoElenco'] != version) {
        throw StateError('As presenças mudaram. Faça um novo sorteio.');
      }
      tx.update(dr, {
        'publicado': true,
        'publicadoEm': FieldValue.serverTimestamp(),
      });
      tx.update(mr, {
        'sorteioAtual': operationId,
        'atualizadoEm': FieldValue.serverTimestamp(),
      });
    });
    return _loadDraw(g, m, operationId);
  }

  static List<TeamPlayer> _balance(
    (List<TeamPlayer>, int, int, int?, Map<String, int>) args,
  ) => BalancedTeamDraw.split(
    args.$1,
    seed: args.$2,
    teamCount: args.$3,
    playersPerTeam: args.$4,
    history: TeammateHistory.fromMap(args.$5),
  );

  /// Quem jogou no mesmo time nas últimas partidas encerradas do grupo. A
  /// consulta é a mesma do ranking (todas as encerradas); só os times das
  /// mais recentes são lidos.
  Future<TeammateHistory> _recentTeammates(String g) async {
    final finished = await _db
        .collection('groups/$g/matches')
        .where('status', isEqualTo: 'finalizada')
        .get(const GetOptions(source: Source.server));
    DateTime? finishedAt(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
      final value = (doc.data()['jogo'] as Map?)?['finalizadaEm'];
      return value is Timestamp ? value.toDate() : null;
    }

    final recent =
        finished.docs
            .where(
              (doc) =>
                  finishedAt(doc) != null &&
                  doc.data()['sorteioAtual'] is String,
            )
            .toList()
          ..sort((a, b) => finishedAt(b)!.compareTo(finishedAt(a)!));
    final lineups = await Future.wait(
      recent.take(TeammateHistory.recentMatches).map((doc) async {
        final players = await doc.reference
            .collection('lineups')
            .doc(doc.data()['sorteioAtual'] as String)
            .collection('players')
            .get(const GetOptions(source: Source.server));
        return {
          for (final p in players.docs)
            if (p.data()['time'] is String) p.id: p.data()['time'] as String,
        };
      }),
    );
    return TeammateHistory.fromLineups(lineups);
  }

  @override
  Future<void> start(
    String g,
    String m, {
    required String operationId,
    TieRule? tieRule,
  }) async {
    _session();
    final mr = _match(g, m), op = _operation(g, m, operationId);
    await _db.runTransaction((tx) async {
      final old = await tx.get(op), d = (await tx.get(mr)).data()!;
      if (old.exists) {
        if (old.data()?['tipo'] != 'iniciar') {
          throw StateError('Operação já utilizada.');
        }
        return;
      }
      if (d['status'] != 'aberta' || d['sorteioAtual'] == null) {
        throw StateError('Sorteie os times antes de iniciar.');
      }
      final draw = (await tx.get(_draw(g, m, d['sorteioAtual'] as String)))
          .data()!;
      if (draw['versaoElenco'] != d['versaoElenco']) {
        throw StateError('As presenças mudaram. Sorteie novamente.');
      }
      final teamCount = draw['quantidadeEquipes'] as int? ?? 2;
      final rotation = teamCount >= 3 && tieRule != null
          ? TeamRotation.initial(teamCount, tieRule)
          : null;
      final action = LiveAction(
        id: operationId,
        type: LiveActionType.iniciar,
        elapsedMs: 0,
      );
      tx.set(op, {
        ...action.toMap(),
        'rodando': true,
        'autorUid': uid,
        'versao': 0,
        'criadoEm': FieldValue.serverTimestamp(),
      });
      tx.update(mr, {
        'status': 'em_andamento',
        'jogo': {
          'mesarioUid': uid,
          'iniciadaEm': FieldValue.serverTimestamp(),
          'relogioEm': FieldValue.serverTimestamp(),
          'rodando': true,
          'tempoMs': 0,
          'versao': 0,
          'placarA': 0,
          'placarB': 0,
          'eventosAtivos': <String>[],
          'eventosTotal': 0,
          'ultimaOperacao': operationId,
          'finalizadaEm': null,
          'evoluidos': <String, String>{},
          'ultimoEvoluido': null,
          'rodizio': ?rotation?.toMap(),
        },
        'atualizadoEm': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<void> syncClock(
    String g,
    String m, {
    required String operationId,
    required int elapsedMs,
    required bool running,
  }) => _operate(
    g,
    m,
    LiveAction(
      id: operationId,
      type: LiveActionType.relogio,
      elapsedMs: elapsedMs,
    ),
    running: running,
  );
  @override
  Future<void> record(String g, String m, LiveAction action) =>
      _operate(g, m, action);
  @override
  Future<void> finish(
    String g,
    String m, {
    required String operationId,
    required int elapsedMs,
  }) => _operate(
    g,
    m,
    LiveAction(
      id: operationId,
      type: LiveActionType.finalizar,
      elapsedMs: elapsedMs,
    ),
    running: false,
  );
  Future<void> _operate(
    String g,
    String m,
    LiveAction action, {
    bool? running,
  }) async {
    _session();
    final mr = _match(g, m), op = _operation(g, m, action.id);
    for (var attempt = 0; attempt < 5; attempt++) {
      int? version;
      try {
        await _db.runTransaction((tx) async {
          _session();
          final old = await tx.get(op);
          if (old.exists) {
            if (!LiveAction.fromMap(old.data()!).sameIntent(action) ||
                old.data()?['rodando'] != running) {
              throw StateError('Operação já utilizada com outro lance.');
            }
            return;
          }
          final d = (await tx.get(mr)).data()!;
          if (d['status'] != 'em_andamento') {
            throw StateError('A partida não está em andamento.');
          }
          final j = Map<String, dynamic>.from(d['jogo'] as Map);
          version = j['versao'] as int;
          if (j['mesarioUid'] != uid) {
            throw StateError(
              'Somente quem iniciou pode controlar esta súmula.',
            );
          }
          final stack = List<String>.from(j['eventosAtivos'] as List);
          final dr = _draw(g, m, d['sorteioAtual'] as String);
          var rotation = j['rodizio'] is Map
              ? TeamRotation.fromMap(
                  Map<String, dynamic>.from(j['rodizio'] as Map),
                )
              : null;
          LiveAction effective = action;
          Map<String, dynamic>? original, goal;
          DocumentReference<Map<String, dynamic>>? originalRef, goalRef;
          final undo = action.type == LiveActionType.anular;
          if (undo) {
            if (stack.isEmpty || stack.last != action.targetId) {
              throw StateError(
                'A súmula mudou em outro aparelho. Atualize antes de desfazer.',
              );
            }
            if (rotation != null && stack.length <= rotation.base) {
              throw StateError(
                'Lances de quedas encerradas não podem ser desfeitos.',
              );
            }
            originalRef = _operation(g, m, action.targetId!);
            original = (await tx.get(originalRef)).data()!;
            effective = LiveAction.fromMap(original);
            if (effective.cancelled) throw StateError('Lance já desfeito.');
          }
          final isEvent = [
            LiveActionType.gol,
            LiveActionType.assistencia,
            LiveActionType.defesa,
          ].contains(effective.type);
          Map<String, dynamic>? player;
          DocumentReference<Map<String, dynamic>>? playerRef;
          if (isEvent) {
            playerRef = dr.collection('players').doc(effective.playerId);
            player = (await tx.get(playerRef)).data();
            if (player == null ||
                (!undo &&
                    (player['time'] != effective.team ||
                        player['saiu'] == true))) {
              throw StateError('Jogador não pertence a esse time.');
            }
            if (!undo &&
                rotation != null &&
                !rotation.onCourt(effective.team!)) {
              throw StateError('O Time ${effective.team} não está em quadra.');
            }
            if (effective.type == LiveActionType.assistencia) {
              goalRef = _operation(g, m, effective.goalId!);
              goal = (await tx.get(goalRef)).data();
              if (goal == null ||
                  goal['tipo'] != 'gol' ||
                  goal['anulado'] == true ||
                  goal['time'] != effective.team ||
                  goal['jogadorUid'] == effective.playerId ||
                  (!undo && goal['assistenciaId'] != null) ||
                  (undo && goal['assistenciaId'] != effective.id)) {
                throw StateError(
                  'Escolha um gol válido de outro jogador do mesmo time.',
                );
              }
              if (!undo &&
                  rotation != null &&
                  !stack.skip(rotation.base).contains(effective.goalId)) {
                throw StateError('Escolha um gol da queda em andamento.');
              }
            }
            if (undo &&
                effective.type == LiveActionType.gol &&
                original!['assistenciaId'] != null) {
              throw StateError('Desfaça a assistência antes do gol.');
            }
          }
          if (action.type == LiveActionType.relogio ||
              action.type == LiveActionType.finalizar) {
            if (action.elapsedMs < (j['tempoMs'] as int)) {
              throw StateError(
                'O cronômetro mudou em outro aparelho. Atualize a súmula.',
              );
            }
            j['tempoMs'] = action.elapsedMs;
            j['rodando'] = running;
            j['relogioEm'] = FieldValue.serverTimestamp();
            if (action.type == LiveActionType.finalizar && rotation != null) {
              j['rodizio'] = rotation.finished().toMap();
            }
          } else if (action.type == LiveActionType.queda) {
            if (rotation == null) {
              throw StateError('Esta partida não usa rodízio.');
            }
            if (rotation.stayingTeam(penaltyWinner: action.team) !=
                action.team) {
              throw StateError(
                'O placar da queda mudou em outro aparelho. Confira antes de encerrar.',
              );
            }
            j['rodizio'] = rotation
                .next(
                  penaltyWinner: action.team,
                  elapsedMs: action.elapsedMs,
                  activeEvents: stack.length,
                )
                .toMap();
          } else if (action.type == LiveActionType.substituicao ||
              action.type == LiveActionType.saida) {
            final ref = dr.collection('players').doc(action.playerId);
            final p = (await tx.get(ref)).data();
            if (p == null || p['saiu'] == true) {
              throw StateError('Este jogador já saiu da partida.');
            }
            if (action.type == LiveActionType.substituicao) {
              final teams =
                  (await tx.get(dr)).data()?['quantidadeEquipes'] as int? ?? 2;
              final index = rotationTeamIds.indexOf(action.team ?? '');
              if (index < 0 || index >= teams || p['time'] == action.team) {
                throw StateError('Escolha outro time desta partida.');
              }
              tx.update(ref, {'time': action.team});
            } else {
              tx.update(ref, {'saiu': true});
            }
          } else if (!isEvent) {
            throw StateError('Operação de súmula inválida.');
          }
          if (isEvent) {
            if ((j['eventosTotal'] as int) >= 2000 ||
                (!undo && stack.length >= 1000)) {
              throw StateError('Esta súmula atingiu o limite de lances.');
            }
            final sign = undo ? -1 : 1;
            final field = switch (effective.type) {
              LiveActionType.gol => 'gols',
              LiveActionType.assistencia => 'assistencias',
              _ => 'defesas',
            };
            final value = (player![field] as int) + sign;
            if (value < 0 || value > 1000) {
              throw StateError('Quantidade de lances inválida.');
            }
            tx.update(playerRef!, {field: value});
            if (effective.type == LiveActionType.gol &&
                (effective.team == 'A' || effective.team == 'B')) {
              final score = effective.team == 'A' ? 'placarA' : 'placarB';
              j[score] = (j[score] as int) + sign;
            }
            if (effective.type == LiveActionType.gol && rotation != null) {
              rotation = rotation.withGoal(effective.team!, sign);
              j['rodizio'] = rotation.toMap();
            }
            if (goalRef != null) {
              tx.update(goalRef, {'assistenciaId': undo ? null : action.id});
            }
            if (undo) {
              tx.update(originalRef!, {'anulado': true});
              stack.removeLast();
            } else {
              stack.add(action.id);
            }
            j['eventosAtivos'] = stack;
            j['eventosTotal'] = (j['eventosTotal'] as int) + 1;
          }
          j['versao'] = version! + 1;
          j['ultimaOperacao'] = action.id;
          if (action.type == LiveActionType.finalizar) {
            j['finalizadaEm'] = FieldValue.serverTimestamp();
          }
          tx.set(op, {
            ...action.toMap(),
            'rodando': running,
            'autorUid': uid,
            'versao': version! + 1,
            'criadoEm': FieldValue.serverTimestamp(),
          });
          tx.update(mr, {
            'jogo': j,
            if (action.type == LiveActionType.finalizar) 'status': 'finalizada',
            'atualizadoEm': FieldValue.serverTimestamp(),
          });
        });
        return;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied' || attempt == 4 || version == null) {
          rethrow;
        }
        final latest = await read(g, m);
        if (latest.version == version) rethrow;
      }
    }
  }

  @override
  Future<EvolutionReceipt?> receipt(String g, String m, String player) async {
    _session();
    final game = (await _match(
      g,
      m,
    ).get(const GetOptions(source: Source.server))).data();
    final applied = Map<String, dynamic>.from(
          (game?['jogo'] as Map?)?['evoluidos'] as Map? ?? {},
        ),
        id = applied[player] as String?;
    if (id == null) return null;
    final d = (await _proof(
      player,
      id,
    ).get(const GetOptions(source: Source.server))).data();
    return d == null
        ? null
        : EvolutionReceipt(
            PlayerCareer.fromMap(Map<String, dynamic>.from(d['antes'] as Map)),
            PlayerCareer.fromMap(Map<String, dynamic>.from(d['depois'] as Map)),
          );
  }

  @override
  Future<EvolutionReceipt> applyResult(
    String g,
    String m,
    String player,
  ) async {
    _session();
    final mr = _match(g, m),
        proofId = createOperationId(),
        sr = _db.doc('playerStats/$player');
    for (var attempt = 0; attempt < 5; attempt++) {
      int? careerVersion, appliedCount;
      try {
        return await _db.runTransaction((tx) async {
          _session();
          final d = (await tx.get(mr)).data()!;
          if (d['status'] != 'finalizada') {
            throw StateError('Encerre a partida antes de aplicar evolução.');
          }
          final j = Map<String, dynamic>.from(d['jogo'] as Map),
              applied = Map<String, String>.from(j['evoluidos'] as Map);
          appliedCount = applied.length;
          if (applied.containsKey(player)) {
            final old = (await tx.get(_proof(player, applied[player]!))).data();
            if (old == null) throw StateError('Resultado não encontrado.');
            return EvolutionReceipt(
              PlayerCareer.fromMap(
                Map<String, dynamic>.from(old['antes'] as Map),
              ),
              PlayerCareer.fromMap(
                Map<String, dynamic>.from(old['depois'] as Map),
              ),
            );
          }
          final p = (await tx.get(
            _draw(
              g,
              m,
              d['sorteioAtual'] as String,
            ).collection('players').doc(player),
          )).data();
          if (p == null) throw StateError('Este jogador não participou.');
          final before = PlayerCareer.fromMap((await tx.get(sr)).data()),
              outcome = MatchOutcome.fromGame(j),
              team = p['time'] as String;
          careerVersion = before.version;
          final after = MatchEvolutionEngine.apply(
            before,
            position: p['posicao'] as String,
            goals: p['gols'] as int,
            assists: p['assistencias'] as int,
            saves: p['defesas'] as int,
            won: outcome.won(team),
            conceded: outcome.conceded(team),
            cleanSheet: outcome.cleanSheet(team),
            roundsPlayed: outcome.roundsPlayed(team),
            roundsWon: outcome.roundsWon(team),
            durationMs: j['tempoMs'] as int,
          );
          tx.set(sr, {
            ...after.toMap(),
            'ultimaAplicacao': proofId,
            'atualizadoEm': FieldValue.serverTimestamp(),
          });
          tx.set(_proof(player, proofId), {
            'groupId': g,
            'matchId': m,
            'uid': player,
            'antes': before.toMap(),
            'depois': after.toMap(),
            'aplicadaPorUid': uid,
            'criadoEm': FieldValue.serverTimestamp(),
          });
          j['evoluidos'] = {...applied, player: proofId};
          j['ultimoEvoluido'] = player;
          tx.update(mr, {
            'jogo': j,
            'atualizadoEm': FieldValue.serverTimestamp(),
          });
          return EvolutionReceipt(before, after);
        });
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied' ||
            attempt == 4 ||
            careerVersion == null) {
          rethrow;
        }
        _session();
        final latest = PlayerCareer.fromMap(
              (await sr.get(const GetOptions(source: Source.server))).data(),
            ),
            game = await read(g, m);
        if (latest.version == careerVersion &&
            game.applied.length == appliedCount) {
          rethrow;
        }
      }
    }
    throw StateError('Há resultados simultâneos. Tente novamente.');
  }
}
