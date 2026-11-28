import 'match_reminder.dart';

/// Notificações agendadas no próprio aparelho.
abstract interface class ReminderScheduler {
  /// Pede a permissão de notificação (Android 13 ou mais novo). Devolve se
  /// os lembretes podem aparecer.
  Future<bool> requestPermission();

  /// Troca os lembretes pendentes por [reminders].
  Future<void> replaceAll(List<MatchReminder> reminders);

  /// Remove os pendentes e os já exibidos.
  Future<void> cancelAll();
}

abstract interface class ReminderSettingsStore {
  Future<ReminderSettings> read();
  Future<void> write(ReminderSettings settings);
}

/// Partidas recentes e próximas dos grupos, vistas por [uid].
abstract interface class ReminderSource {
  Future<List<ReminderMatch>> load(
    String uid,
    List<ReminderGroup> groups,
    DateTime now,
  );
}

/// Mantém os lembretes do aparelho de acordo com as partidas e as
/// preferências. Sem servidor (plano Spark), a lista é refeita sempre que o
/// app carrega os grupos ou a pessoa muda a própria inscrição ou vota.
final class ReminderService {
  ReminderService({
    required this.scheduler,
    required this.store,
    required this.source,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ReminderScheduler scheduler;
  final ReminderSettingsStore store;
  final ReminderSource source;
  final DateTime Function() _clock;

  String? _uid;
  List<ReminderGroup> _groups = const [];

  /// Operações em fila: duas sincronizações seguidas não se intercalam.
  Future<void> _queue = Future.value();
  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<ReminderSettings> settings() => store.read();

  /// Grupos da conta [uid] carregados na tela inicial. A troca de conta entra
  /// na fila: uma limpeza pedida antes (saída da conta anterior) não apaga a
  /// conta nova.
  Future<void> sync(String uid, List<ReminderGroup> groups) =>
      _serial(() async {
        _uid = uid;
        _groups = groups;
        await _refresh();
      });

  /// Refaz os lembretes com os últimos grupos conhecidos. Sem conexão, os
  /// lembretes já agendados ficam como estão.
  Future<void> resync() => _serial(_refresh);

  Future<void> _refresh() async {
    final uid = _uid;
    if (uid == null) return;
    final settings = await store.read();
    if (!settings.any) {
      await scheduler.cancelAll();
      return;
    }
    final now = _clock();
    final List<ReminderMatch> matches;
    try {
      matches = await source.load(uid, _groups, now);
    } catch (_) {
      return;
    }
    // A conta pode ter mudado enquanto as partidas chegavam.
    if (_uid != uid) return;
    await scheduler.replaceAll(
      planReminders(
        now: now,
        settings: settings,
        groups: {for (final group in _groups) group.id: group},
        matches: matches,
      ),
    );
  }

  /// Troca de conta ou saída: nada da conta anterior continua agendado.
  Future<void> clear() => _serial(() async {
    _uid = null;
    _groups = const [];
    await scheduler.cancelAll();
  });

  /// Grava as preferências. Ligar algum lembrete pede a permissão; se ela
  /// for negada, os lembretes continuam desligados e o resultado é `false`.
  Future<bool> update(ReminderSettings next) async {
    final current = await store.read();
    if (next.any && !await scheduler.requestPermission()) {
      await store.write(
        current.copyWith(attendance: false, mvp: false, invited: true),
      );
      await resync();
      return false;
    }
    await store.write(next.copyWith(invited: true));
    await resync();
    return true;
  }
}
