import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/matches/presentation/live_match_controller.dart';
import 'package:where_is_fut/features/matches/domain/live_match_models.dart';

import '../support/fake_live_match_repository.dart';

Future<void> drain() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('persistir lances offline e recuperar após fechar sem conceder XP duplicado', () async {
    var now = DateTime.utc(2026, 11, 16), tick = 0;
    final repo = FakeLiveMatches(() => now), store = MemoryLiveStore();
    addTearDown(repo.close);
    final c = LiveMatchController(
      repository: repo,
      store: store,
      uid: 'owner',
      groupId: 'g',
      matchId: 'm',
      now: () => now,
      monotonicMs: () => tick,
      automatic: false,
    );
    await c.initialize();
    await drain();
    repo.offline = true;
    tick = 1000;
    await c.add(LiveActionType.gol, c.players.first);
    await drain();
    await c.add(
      LiveActionType.assistencia,
      c.players[1],
      goalId: c.activeEvents.first.id,
    );
    await drain();
    expect(c.score('A'), 1);
    expect(c.pendingCount, 2);
    c.dispose();
    now = now.add(const Duration(seconds: 20));
    final recovered = LiveMatchController(
      repository: repo,
      store: store,
      uid: 'owner',
      groupId: 'g',
      matchId: 'm',
      now: () => now,
      monotonicMs: () => tick,
      automatic: false,
    );
    addTearDown(recovered.dispose);
    await recovered.initialize();
    await drain();
    expect(recovered.score('A'), 1);
    expect(recovered.clock.elapsedMs, 21000);
    repo.offline = false;
    await recovered.sync();
    await drain();
    expect(recovered.pendingCount, 0);
    expect(repo.journal.where((e) => e.type == LiveActionType.gol).length, 1);
    expect(recovered.players[1].assists, 1);
    await recovered.undo();
    await drain();
    expect(recovered.players[1].assists, 0);
  });
  test('repetir lance após perda de resposta sem duplicar placar', () async {
    final now = DateTime.utc(2026, 11, 16),
        repo = FakeLiveMatches(() => now),
        store = MemoryLiveStore();
    addTearDown(repo.close);
    final c = LiveMatchController(
      repository: repo,
      store: store,
      uid: 'owner',
      groupId: 'g',
      matchId: 'm',
      now: () => now,
      monotonicMs: () => 0,
      automatic: false,
    );
    addTearDown(c.dispose);
    await c.initialize();
    await drain();
    repo.loseRecordReply = true;
    await c.add(LiveActionType.gol, c.players.first);
    await drain();
    expect(c.pendingCount, 1);
    expect(c.score('A'), 1);
    await c.sync();
    await drain();
    expect(c.pendingCount, 0);
    expect(repo.journal.where((e) => e.type == LiveActionType.gol).length, 1);
  });
  test(
    'exigir sincronização antes de encerrar e retomar aplicação de resultados',
    () async {
      var tick = 600000;
      final now = DateTime.utc(2026, 11, 16),
          repo = FakeLiveMatches(() => now),
          store = MemoryLiveStore();
      addTearDown(repo.close);
      final c = LiveMatchController(
        repository: repo,
        store: store,
        uid: 'owner',
        groupId: 'g',
        matchId: 'm',
        now: () => now,
        monotonicMs: () => tick,
        automatic: false,
      );
      addTearDown(c.dispose);
      await c.initialize();
      await drain();
      repo.offline = true;
      await c.add(LiveActionType.gol, c.players.first);
      await drain();
      await c.finish();
      expect(c.state!.status, 'em_andamento');
      expect(c.pendingCount, 1);
      repo.offline = false;
      tick += 600000;
      await c.sync();
      await drain();
      repo.loseFinishReply = true;
      await c.finish();
      await drain();
      expect(c.state!.status, 'finalizada');
      await c.finish();
      await drain();
      expect(c.results.length, 4);
      expect(repo.careers['owner']!.games, 1);
      await c.finish();
      expect(repo.careers['owner']!.games, 1);
    },
  );
  test(
    'parar envio ao descartar a sessão mantendo o rascunho da conta',
    () async {
      final now = DateTime.utc(2026, 11, 16),
          repo = FakeLiveMatches(() => now),
          store = MemoryLiveStore();
      addTearDown(repo.close);
      final c = LiveMatchController(
        repository: repo,
        store: store,
        uid: 'owner',
        groupId: 'g',
        matchId: 'm',
        now: () => now,
        monotonicMs: () => 0,
        automatic: false,
      );
      await c.initialize();
      await drain();
      repo.offline = true;
      await c.add(LiveActionType.gol, c.players.first);
      await drain();
      await c.add(LiveActionType.defesa, c.players.first);
      await drain();
      repo.offline = false;
      repo.recordGate = Completer<void>();
      final work = c.sync();
      await drain();
      c.dispose();
      repo.recordGate!.complete();
      await work;
      expect(repo.journal.length, 1);
      expect((store.data!['pendentes'] as List).length, 2);
    },
  );
  test(
    'preservar tempo monotônico do mesário ao receber eco do servidor',
    () async {
      var now = DateTime.utc(2026, 11, 16), tick = 0;
      final repo = FakeLiveMatches(() => now), store = MemoryLiveStore();
      addTearDown(repo.close);
      final c = LiveMatchController(
        repository: repo,
        store: store,
        uid: 'owner',
        groupId: 'g',
        matchId: 'm',
        now: () => now,
        monotonicMs: () => tick,
        automatic: false,
      );
      addTearDown(c.dispose);
      await c.initialize();
      await drain();
      tick = 12000;
      expect(c.clock.elapsedMs, 12000);
      now = now.add(const Duration(hours: 5));
      repo.update();
      await drain();
      expect(c.clock.elapsedMs, 12000);
    },
  );
  test(
    'manter lance confirmado até o observador receber a operação do servidor',
    () async {
      final now = DateTime.utc(2026, 11, 16),
          repo = FakeLiveMatches(() => now),
          store = MemoryLiveStore();
      addTearDown(repo.close);
      final c = LiveMatchController(
        repository: repo,
        store: store,
        uid: 'owner',
        groupId: 'g',
        matchId: 'm',
        now: () => now,
        monotonicMs: () => 0,
        automatic: false,
      );
      addTearDown(c.dispose);
      await c.initialize();
      await drain();
      repo.delayEventSnapshots = true;
      await c.add(LiveActionType.gol, c.players.first);
      await drain();
      expect(c.pendingCount, 0);
      expect(c.score('A'), 1);
      expect((store.data!['confirmadosLocais'] as List).length, 1);
      repo.delayEventSnapshots = false;
      repo.update();
      await drain();
      expect(c.score('A'), 1);
      expect((store.data!['confirmadosLocais'] as List), isEmpty);
    },
  );
}
