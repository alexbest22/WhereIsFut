import 'package:firebase_core/firebase_core.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/presentation/error_message.dart';
import '../../../core/utils/operation_id.dart';
import '../../cards/domain/player_career.dart';
import '../data/live_match_store.dart';
import '../domain/live_match_models.dart';
import '../domain/match_clock.dart';
import '../domain/team_rotation.dart';

final class LiveMatchController extends ChangeNotifier {
  LiveMatchController({
    required this.repository,
    required this.store,
    required this.uid,
    required this.groupId,
    required this.matchId,
    DateTime Function()? now,
    int Function()? monotonicMs,
    bool automatic = true,
  }) : _now = now ?? DateTime.now {
    final watch = Stopwatch()..start();
    clock = MatchClock(
      wallNow: _now,
      monotonicMs: monotonicMs ?? () => watch.elapsedMilliseconds,
    );
    if (automatic) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!_disposed) notifyListeners();
      });
      _retry = Timer.periodic(const Duration(seconds: 10), (_) {
        if (hasPending) unawaited(sync());
      });
    }
  }
  final LiveMatchRepository repository;
  final LiveMatchStore store;
  final String uid, groupId, matchId;
  final DateTime Function() _now;
  late final MatchClock clock;
  LiveMatchState? state;
  List<TeamPlayer> _players = [];
  List<LiveAction> _serverEvents = [];
  final List<LiveAction> _pending = [];
  final List<LiveAction> _acknowledged = [];
  final Map<String, EvolutionReceipt> results = {};
  StreamSubscription<LiveMatchState>? _stateSub;
  StreamSubscription<List<LiveAction>>? _eventSub;
  StreamSubscription<List<TeamPlayer>>? _playerSub;
  Timer? _tick, _retry;
  String? _playersDraw;
  Map<String, dynamic>? _clockProposal, _finishProposal;
  bool _clockInitialized = false;
  bool loading = true,
      syncing = false,
      finishing = false,
      _dirty = false,
      _disposed = false,
      _locked = false,
      _savingFailed = false;
  int _clockGeneration = 0;
  String? error;
  bool get canControl =>
      !_locked &&
      state?.controllerUid == uid &&
      state?.status == 'em_andamento';
  bool get canApplyAll =>
      !_locked && state?.controllerUid == uid && state?.status == 'finalizada';
  bool get hasPending =>
      _dirty || _pending.isNotEmpty || _clockProposal != null;
  int get pendingCount =>
      _pending.length + (_dirty || _clockProposal != null ? 1 : 0);
  List<LiveAction> get events {
    final list = List<LiveAction>.of(_serverEvents),
        ids = list.map((e) => e.id).toSet();
    for (final p in [..._acknowledged, ..._pending]) {
      if (!ids.add(p.id)) continue;
      list.add(p);
      if (p.type == LiveActionType.assistencia) {
        final i = list.indexWhere((e) => e.id == p.goalId);
        if (i >= 0) list[i] = _flags(list[i], assist: p.id);
      }
      if (p.type == LiveActionType.anular) {
        final i = list.indexWhere((e) => e.id == p.targetId);
        if (i >= 0) {
          final original = list[i];
          list[i] = _flags(original, cancelled: true);
          if (original.type == LiveActionType.assistencia) {
            final g = list.indexWhere((e) => e.id == original.goalId);
            if (g >= 0) list[g] = _flags(list[g], clearAssist: true);
          }
        }
      }
    }
    return list;
  }

  static LiveAction _flags(
    LiveAction e, {
    bool? cancelled,
    String? assist,
    bool clearAssist = false,
  }) => LiveAction(
    id: e.id,
    type: e.type,
    elapsedMs: e.elapsedMs,
    playerId: e.playerId,
    team: e.team,
    goalId: e.goalId,
    targetId: e.targetId,
    cancelled: cancelled ?? e.cancelled,
    assistId: clearAssist ? null : assist ?? e.assistId,
  );
  List<LiveAction> get activeEvents => events
      .where(
        (e) =>
            !e.cancelled &&
            [
              LiveActionType.gol,
              LiveActionType.assistencia,
              LiveActionType.defesa,
            ].contains(e.type),
      )
      .toList();
  int score(String team) => activeEvents
      .where((e) => e.type == LiveActionType.gol && e.team == team)
      .length;

  /// Operações na ordem de aplicação: servidor, confirmadas e pendentes.
  List<LiveAction> get _timeline {
    final ids = <String>{};
    return [
      for (final e in [..._serverEvents, ..._acknowledged, ..._pending])
        if (ids.add(e.id)) e,
    ];
  }

  /// Rodízio reconstruído a partir dos lances, incluindo os pendentes neste
  /// aparelho. Usa o estado do servidor se a reconstrução não for possível.
  ({TeamRotation? rotation, Set<String> round}) get _replay {
    final confirmed = state?.rotation;
    if (confirmed == null) return (rotation: null, round: const {});
    var r = TeamRotation.initial(confirmed.teams.length, confirmed.tieRule);
    final active = <String>[], round = <String>{};
    final byId = <String, LiveAction>{};
    try {
      for (final e in _timeline) {
        byId[e.id] = e;
        switch (e.type) {
          case LiveActionType.gol:
            r = r.withGoal(e.team!, 1);
            active.add(e.id);
            round.add(e.id);
          case LiveActionType.assistencia || LiveActionType.defesa:
            active.add(e.id);
            round.add(e.id);
          case LiveActionType.anular:
            final target = byId[e.targetId];
            if (target?.type == LiveActionType.gol) {
              r = r.withGoal(target!.team!, -1);
            }
            active.remove(e.targetId);
            round.remove(e.targetId);
          case LiveActionType.queda:
            r = r.next(
              penaltyWinner: e.team,
              elapsedMs: e.elapsedMs,
              activeEvents: active.length,
            );
            round.clear();
          default:
            break;
        }
      }
    } catch (_) {
      return (
        rotation: confirmed,
        round: state!.activeEvents.skip(confirmed.base).toSet(),
      );
    }
    return (rotation: state?.status == 'finalizada' ? confirmed : r, round: round);
  }

  TeamRotation? get rotation => _replay.rotation;

  /// Na súmula com rodízio, somente lances da queda atual podem ser desfeitos.
  bool get canUndo {
    final active = activeEvents;
    if (active.isEmpty) return false;
    final replay = _replay;
    return replay.rotation == null || replay.round.contains(active.last.id);
  }

  List<String> get teamIds {
    final r = rotation;
    if (r != null) return rotationTeamIds.take(r.teams.length).toList();
    final ids = _lineup
        .map((p) => p.team)
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return ids.isEmpty ? const ['A', 'B'] : ids;
  }

  /// Escalação com as substituições e saídas, inclusive as pendentes.
  List<TeamPlayer> get _lineup {
    final byUid = {for (final p in _players) p.uid: p};
    for (final e in _timeline) {
      final p = byUid[e.playerId];
      if (p == null) continue;
      if (e.type == LiveActionType.substituicao && e.team != null) {
        byUid[p.uid] = p.assigned(e.team!);
      } else if (e.type == LiveActionType.saida) {
        byUid[p.uid] = p.leaving();
      }
    }
    return [for (final p in _players) byUid[p.uid]!];
  }

  List<TeamPlayer> get players => _lineup.map((p) {
    final e = activeEvents.where((e) => e.playerId == p.uid);
    return p.performance(
      goalDelta: e.where((e) => e.type == LiveActionType.gol).length - p.goals,
      assistDelta:
          e.where((e) => e.type == LiveActionType.assistencia).length -
          p.assists,
      saveDelta:
          e.where((e) => e.type == LiveActionType.defesa).length - p.saves,
    );
  }).toList();
  List<LiveAction> availableGoals(TeamPlayer p) {
    final replay = _replay;
    return activeEvents
        .where(
          (e) =>
              e.type == LiveActionType.gol &&
              e.team == p.team &&
              e.playerId != p.uid &&
              e.assistId == null &&
              (replay.rotation == null || replay.round.contains(e.id)),
        )
        .toList();
  }

  /// O jogador pode receber lances: não saiu e, no rodízio, está em quadra.
  bool canRecord(TeamPlayer p) =>
      !p.left && (rotation?.onCourt(p.team) ?? true);
  Future<void> initialize() async {
    try {
      final saved = await store.load();
      if (_disposed) return;
      if (saved != null) _restore(saved);
    } catch (e) {
      error = errorMessage(e);
    }
    if (_disposed) return;
    loading = false;
    notifyListeners();
    _eventSub = repository.watchEvents(groupId, matchId).listen((e) {
      if (_disposed) return;
      _serverEvents = e;
      final observed = e.map((e) => e.id).toSet();
      _acknowledged.removeWhere((e) => observed.contains(e.id));
      _persistLater();
      notifyListeners();
    }, onError: _streamError);
    _stateSub = repository
        .watch(groupId, matchId)
        .listen(_receive, onError: _streamError);
    if (state?.drawId != null) _watchPlayers(state!.drawId!);
  }

  void _streamError(Object e) {
    if (_disposed) return;
    if (e.toString().contains('permission-denied')) _locked = true;
    error = errorMessage(e);
    notifyListeners();
  }

  void _receive(LiveMatchState value) {
    if (_disposed) return;
    state = value;
    if (value.drawId != null) _watchPlayers(value.drawId!);
    if (!hasPending &&
        (!_clockInitialized ||
            value.controllerUid != uid ||
            value.status == 'finalizada')) {
      _clockInitialized = true;
      clock.restore(
        value.elapsedMs,
        value.clockAt ?? _now(),
        value.running && value.status == 'em_andamento',
      );
    }
    if (value.status == 'finalizada' && !hasPending) unawaited(loadResults());
    _persistLater();
    notifyListeners();
    if (hasPending && canControl) unawaited(sync());
  }

  void _watchPlayers(String id) {
    if (_playersDraw == id) return;
    _playersDraw = id;
    unawaited(_playerSub?.cancel());
    _playerSub = repository.watchPlayers(groupId, matchId, id).listen((p) {
      if (_disposed) return;
      _players = p;
      _persistLater();
      notifyListeners();
      if (state?.status == 'finalizada') unawaited(loadResults());
    }, onError: _streamError);
  }

  Future<void> _persist() async {
    await store.save(_snapshot());
    _savingFailed = false;
  }

  void _persistLater() {
    unawaited(
      _persist().catchError((Object e) {
        if (!_disposed) {
          _savingFailed = true;
          error =
              'Não foi possível salvar a súmula neste aparelho. ${errorMessage(e)}';
          notifyListeners();
        }
      }),
    );
  }

  Future<void> toggleClock() async {
    if (!canControl || finishing) return;
    clock.setRunning(!clock.running);
    _dirty = true;
    _clockGeneration++;
    await _persist();
    notifyListeners();
    unawaited(sync());
  }

  Future<void> add(
    LiveActionType type,
    TeamPlayer player, {
    String? goalId,
  }) async {
    if (!canControl || finishing) {
      throw StateError('Esta súmula está somente para leitura.');
    }
    if (![
      LiveActionType.gol,
      LiveActionType.assistencia,
      LiveActionType.defesa,
    ].contains(type)) {
      throw ArgumentError('Lance inválido.');
    }
    final current = _lineup
        .where((p) => p.uid == player.uid && p.team == player.team)
        .firstOrNull;
    if (current == null) {
      throw StateError('Jogador não está neste time.');
    }
    if (!canRecord(current)) {
      throw StateError(
        current.left
            ? 'Este jogador já saiu da partida.'
            : 'O Time ${current.team} não está em quadra.',
      );
    }
    if (type == LiveActionType.assistencia &&
        !availableGoals(player).any((g) => g.id == goalId)) {
      throw StateError(
        'Escolha um gol sem assistência de outro jogador do mesmo time.',
      );
    }
    if (_pending.length >= 1000 || activeEvents.length >= 1000) {
      throw StateError('Limite de lances atingido.');
    }
    await _append(
      LiveAction(
        id: createOperationId(),
        type: type,
        elapsedMs: clock.elapsedMs,
        playerId: player.uid,
        team: player.team,
        goalId: goalId,
      ),
    );
  }

  Future<void> undo() async {
    if (!canControl || finishing || !canUndo) return;
    await _append(
      LiveAction(
        id: createOperationId(),
        type: LiveActionType.anular,
        elapsedMs: clock.elapsedMs,
        targetId: activeEvents.last.id,
      ),
    );
  }

  void _requireControl() {
    if (!canControl || finishing) {
      throw StateError('Esta súmula está somente para leitura.');
    }
  }

  /// Encerra a queda: o vencedor fica, o perdedor vai para o fim da fila.
  /// Em empate com pênaltis, informe `penaltyWinner`.
  Future<void> endRound({String? penaltyWinner}) async {
    _requireControl();
    final r = rotation;
    if (r == null) throw StateError('Esta partida não usa rodízio.');
    if (r.needsPenaltyWinner && !r.onCourt(penaltyWinner ?? '')) {
      throw StateError('Informe quem venceu nos pênaltis.');
    }
    if (_pending.length >= 1000) throw StateError('Limite de lances atingido.');
    final elapsed = clock.elapsedMs;
    await _append(
      LiveAction(
        id: createOperationId(),
        type: LiveActionType.queda,
        elapsedMs: elapsed < r.roundStartMs ? r.roundStartMs : elapsed,
        team: r.stayingTeam(penaltyWinner: penaltyWinner),
      ),
    );
  }

  /// Troca o jogador de time sem perder gols, assistências e defesas.
  Future<void> movePlayer(TeamPlayer player, String team) async {
    _requireControl();
    final current = _lineup.where((p) => p.uid == player.uid).firstOrNull;
    if (current == null || current.left) {
      throw StateError('Este jogador não está disponível.');
    }
    if (current.team == team || !teamIds.contains(team)) {
      throw StateError('Escolha outro time desta partida.');
    }
    await _append(
      LiveAction(
        id: createOperationId(),
        type: LiveActionType.substituicao,
        elapsedMs: clock.elapsedMs,
        playerId: player.uid,
        team: team,
      ),
    );
  }

  /// Registra a saída antecipada; os números já registrados permanecem.
  Future<void> markLeft(TeamPlayer player) async {
    _requireControl();
    final current = _lineup.where((p) => p.uid == player.uid).firstOrNull;
    if (current == null || current.left) {
      throw StateError('Este jogador não está disponível.');
    }
    await _append(
      LiveAction(
        id: createOperationId(),
        type: LiveActionType.saida,
        elapsedMs: clock.elapsedMs,
        playerId: player.uid,
      ),
    );
  }

  Future<void> _append(LiveAction action) async {
    _pending.add(action);
    try {
      await _persist();
    } catch (_) {
      _pending.removeLast();
      rethrow;
    }
    error = null;
    notifyListeners();
    unawaited(sync());
  }

  Future<void> sync() async {
    if (syncing || _disposed || _locked || _savingFailed || !hasPending) return;
    syncing = true;
    notifyListeners();
    try {
      final remote = await repository.read(groupId, matchId);
      if (_disposed) return;
      if (remote.status != 'em_andamento' || remote.controllerUid != uid) {
        throw StateError(
          'A partida mudou. Confira os lances pendentes antes de atualizar.',
        );
      }
      state = remote;
      if (_clockProposal != null) {
        await _sendClock(_clockProposal!);
        if (_disposed) return;
        _clockProposal = null;
        await _persist();
      }
      final generation = _clockGeneration;
      _clockProposal = {
        'id': createOperationId(),
        'tempoMs': clock.elapsedMs,
        'rodando': clock.running,
      };
      await _persist();
      await _sendClock(_clockProposal!);
      if (_disposed) return;
      _clockProposal = null;
      if (_clockGeneration == generation) _dirty = false;
      await _persist();
      while (_pending.isNotEmpty && !_disposed) {
        if (_dirty) break;
        final next = _pending.first;
        await repository.record(groupId, matchId, next);
        if (_disposed) return;
        if (!_serverEvents.any((e) => e.id == next.id)) _acknowledged.add(next);
        _pending.removeAt(0);
        await _persist();
      }
      if (!_disposed) {
        error = null;
        state = await repository.read(groupId, matchId);
      }
    } catch (e) {
      if (!_disposed) {
        error =
            e is FirebaseException &&
                [
                  'unavailable',
                  'deadline-exceeded',
                  'network-request-failed',
                ].contains(e.code)
            ? 'Sem conexão. Os lances aguardam sincronização neste aparelho.'
            : errorMessage(e);
      }
    } finally {
      if (!_disposed) {
        syncing = false;
        notifyListeners();
        if (_dirty && error == null) unawaited(sync());
      }
    }
  }

  Future<void> _sendClock(Map<String, dynamic> p) => repository.syncClock(
    groupId,
    matchId,
    operationId: p['id'] as String,
    elapsedMs: p['tempoMs'] as int,
    running: p['rodando'] as bool,
  );
  Future<void> finish() async {
    if (finishing || (!canControl && state?.status != 'finalizada')) return;
    finishing = true;
    error = null;
    notifyListeners();
    try {
      if (state?.status != 'finalizada') {
        while (syncing && !_disposed) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        if (_disposed) return;
        await sync();
        if (_disposed) return;
        if (hasPending) {
          throw StateError(
            'Conecte-se e sincronize todos os lances antes de encerrar.',
          );
        }
        _finishProposal ??= {
          'id': createOperationId(),
          'tempoMs': clock.elapsedMs,
        };
        await _persist();
        await repository.finish(
          groupId,
          matchId,
          operationId: _finishProposal!['id'] as String,
          elapsedMs: _finishProposal!['tempoMs'] as int,
        );
        if (_disposed) return;
        state = await repository.read(groupId, matchId);
        clock.restore(state!.elapsedMs, _now(), false);
        _finishProposal = null;
        await _persist();
      }
      await applyAll();
    } catch (e) {
      if (!_disposed) error = errorMessage(e);
    } finally {
      if (!_disposed) {
        finishing = false;
        notifyListeners();
      }
    }
  }

  Future<void> applyAll() async {
    if (!canApplyAll) return;
    for (final p in _players) {
      if (_disposed) return;
      if (state!.applied.contains(p.uid)) {
        final saved = await repository.receipt(groupId, matchId, p.uid);
        if (saved == null) {
          throw StateError('Resultado não encontrado. Tente novamente.');
        }
        results[p.uid] = saved;
        continue;
      }
      results[p.uid] = await repository.applyResult(groupId, matchId, p.uid);
      if (_disposed) return;
      state = await repository.read(groupId, matchId);
      await _persist();
      notifyListeners();
    }
  }

  Future<void> applyMine() async {
    if (state?.status != 'finalizada' || !_players.any((p) => p.uid == uid)) {
      return;
    }
    try {
      results[uid] = await repository.applyResult(groupId, matchId, uid);
      if (_disposed) return;
      state = await repository.read(groupId, matchId);
      await _persist();
      error = null;
    } catch (e) {
      if (!_disposed) error = errorMessage(e);
    }
    if (!_disposed) notifyListeners();
  }

  bool _loadingResults = false;
  Future<void> loadResults() async {
    if (_loadingResults || _disposed || state?.status != 'finalizada') return;
    _loadingResults = true;
    try {
      for (final p in _players) {
        if (_disposed) return;
        if (results.containsKey(p.uid) || !state!.applied.contains(p.uid)) {
          continue;
        }
        final r = await repository.receipt(groupId, matchId, p.uid);
        if (r != null && !_disposed) results[p.uid] = r;
      }
    } catch (e) {
      if (!_disposed) error = errorMessage(e);
    } finally {
      _loadingResults = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> discardPending() async {
    if (syncing || finishing) return;
    _pending.clear();
    _clockProposal = null;
    _finishProposal = null;
    _dirty = false;
    final remote = await repository.read(groupId, matchId);
    if (_disposed) return;
    state = remote;
    _locked = false;
    clock.restore(remote.elapsedMs, remote.clockAt ?? _now(), remote.running);
    await _persist();
    error = null;
    notifyListeners();
  }

  Map<String, dynamic> _snapshot() => {
    'estado': state == null ? null : _stateMap(state!),
    'jogadores': _players.map((p) => p.toMap()).toList(),
    'eventos': _serverEvents.map((e) => e.toMap()).toList(),
    'confirmadosLocais': _acknowledged.map((e) => e.toMap()).toList(),
    'pendentes': _pending.map((e) => e.toMap()).toList(),
    'relogio': clock.toMap(),
    'sujo': _dirty,
    'propostaRelogio': _clockProposal,
    'propostaFim': _finishProposal,
    'resultados': {
      for (final e in results.entries)
        e.key: {
          'antes': e.value.before.toMap(),
          'depois': e.value.after.toMap(),
        },
    },
  };
  void _restore(Map<String, dynamic> d) {
    if ((d['pendentes'] as List).length > 1000 ||
        (d['jogadores'] as List).length > 100 ||
        (d['eventos'] as List).length > 4000) {
      throw const FormatException('Rascunho de súmula inválido.');
    }
    state = d['estado'] == null
        ? null
        : _decodeState(Map<String, dynamic>.from(d['estado'] as Map));
    _players = (d['jogadores'] as List)
        .map((p) => TeamPlayer.fromMap(Map<String, dynamic>.from(p as Map)))
        .toList();
    _serverEvents = (d['eventos'] as List)
        .map((p) => LiveAction.fromMap(Map<String, dynamic>.from(p as Map)))
        .toList();
    _acknowledged.addAll(
      (d['confirmadosLocais'] as List? ?? []).map(
        (e) => LiveAction.fromMap(Map<String, dynamic>.from(e as Map)),
      ),
    );
    _pending.addAll(
      (d['pendentes'] as List).map(
        (p) => LiveAction.fromMap(Map<String, dynamic>.from(p as Map)),
      ),
    );
    final c = Map<String, dynamic>.from(d['relogio'] as Map);
    clock.restore(
      c['tempoMs'] as int,
      DateTime.fromMillisecondsSinceEpoch(c['ancora'] as int),
      c['rodando'] as bool,
    );
    _clockInitialized = true;
    _dirty = d['sujo'] as bool;
    _clockProposal = d['propostaRelogio'] == null
        ? null
        : Map<String, dynamic>.from(d['propostaRelogio'] as Map);
    _finishProposal = d['propostaFim'] == null
        ? null
        : Map<String, dynamic>.from(d['propostaFim'] as Map);
    for (final e in (d['resultados'] as Map).entries) {
      final r = Map<String, dynamic>.from(e.value as Map);
      results[e.key as String] = EvolutionReceipt(
        PlayerCareer.fromMap(Map<String, dynamic>.from(r['antes'] as Map)),
        PlayerCareer.fromMap(Map<String, dynamic>.from(r['depois'] as Map)),
      );
    }
  }

  static Map<String, dynamic> _stateMap(LiveMatchState s) => {
    'status': s.status,
    'draw': s.drawId,
    'elenco': s.rosterVersion,
    'mesario': s.controllerUid,
    'inicio': s.startedAt?.millisecondsSinceEpoch,
    'relogio': s.clockAt?.millisecondsSinceEpoch,
    'rodando': s.running,
    'tempoMs': s.elapsedMs,
    'versao': s.version,
    'a': s.scoreA,
    'b': s.scoreB,
    'ativos': s.activeEvents,
    'total': s.eventCount,
    'aplicados': s.applied,
    'ultima': s.lastOperation,
    'rodizio': s.rotation?.toMap(),
  };
  static LiveMatchState _decodeState(Map<String, dynamic> d) => LiveMatchState(
    status: d['status'] as String,
    drawId: d['draw'] as String?,
    rosterVersion: d['elenco'] as int,
    controllerUid: d['mesario'] as String?,
    startedAt: d['inicio'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(d['inicio'] as int),
    clockAt: d['relogio'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(d['relogio'] as int),
    running: d['rodando'] as bool,
    elapsedMs: d['tempoMs'] as int,
    version: d['versao'] as int,
    scoreA: d['a'] as int,
    scoreB: d['b'] as int,
    activeEvents: List<String>.from(d['ativos'] as List),
    eventCount: d['total'] as int,
    applied: List<String>.from(d['aplicados'] as List),
    lastOperation: d['ultima'] as String?,
    rotation: d['rodizio'] is Map
        ? TeamRotation.fromMap(Map<String, dynamic>.from(d['rodizio'] as Map))
        : null,
  );
  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    _retry?.cancel();
    unawaited(_stateSub?.cancel());
    unawaited(_eventSub?.cancel());
    unawaited(_playerSub?.cancel());
    super.dispose();
  }
}
