import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

/// Última resposta do servidor para cada consulta da conta atual, guardada
/// só em memória: nunca vai para o disco e some ao recarregar a página.
///
/// Ao reabrir uma tela, ela aparece na hora com essa cópia enquanto a versão
/// atual chega do servidor. A cópia sempre veio do servidor para o mesmo UID;
/// toda leitura informa o UID e, se ele mudou, o conteúdo da conta anterior é
/// descartado antes de qualquer valor ser devolvido. O `SessionGate` também
/// limpa tudo ao trocar ou encerrar a sessão.
final class SessionCache {
  String? _owner;
  final _entries = <String, Object>{};

  T? read<T extends Object>(String uid, String key) {
    if (_owner != uid) {
      clear();
      _owner = uid;
    }
    final value = _entries[key];
    return value is T ? value : null;
  }

  /// Ignora respostas que chegam depois de a sessão ter mudado de conta.
  void write(String uid, String key, Object value) {
    if (_owner != null && _owner != uid) return;
    _owner = uid;
    _entries[key] = value;
  }

  void forget(String uid, String key) {
    if (_owner == uid) _entries.remove(key);
  }

  void clear() {
    _owner = null;
    _entries.clear();
  }
}

final sessionCacheProvider = Provider<SessionCache>((ref) => SessionCache());

/// Emite a cópia da sessão, se houver, e depois a resposta do servidor.
///
/// Se o servidor falhar, o erro chega à tela como antes; a cópia não esconde
/// a falta de conexão.
Stream<T> cachedThenServer<T extends Object>(
  SessionCache cache,
  String uid,
  String key,
  Future<T> Function() load,
) async* {
  final cached = cache.read<T>(uid, key);
  // O servidor começa a responder antes de a cópia ser exibida. `ignore` só
  // evita o aviso de erro sem tratamento enquanto a cópia é entregue; a falha
  // continua chegando ao `await` abaixo.
  final loading = load()..ignore();
  if (cached != null) yield cached;
  final fresh = await loading;
  cache.write(uid, key, fresh);
  yield fresh;
}

/// Igual a [cachedThenServer] para consultas que continuam ouvindo o servidor.
///
/// Não usa `async*` de propósito: um `await for` dentro de `async*` só solta
/// a consulta de origem no evento seguinte ao cancelamento, e o listener do
/// Firestore ficaria vivo depois de a tela fechar (no logout, ele recebe
/// `permission-denied`). Aqui, cancelar ou pausar repassa na hora à origem.
Stream<T> cachedThenStream<T extends Object>(
  SessionCache cache,
  String uid,
  String key,
  Stream<T> source,
) {
  StreamSubscription<T>? subscription;
  late final StreamController<T> controller;
  controller = StreamController<T>(
    onListen: () {
      final cached = cache.read<T>(uid, key);
      if (cached != null) controller.add(cached);
      subscription = source.listen(
        (value) {
          cache.write(uid, key, value);
          controller.add(value);
        },
        onError: controller.addError,
        onDone: controller.close,
      );
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () => subscription?.cancel(),
  );
  return controller.stream;
}

extension CachedAsyncValue<T> on AsyncValue<T> {
  /// Igual ao `when`, mas mantém a última resposta na tela enquanto houver
  /// uma busca em andamento, inclusive as novas tentativas automáticas do
  /// Riverpod após uma falha. O `when` padrão troca a resposta pelo
  /// carregando ou pelo erro já na primeira falha; aqui o erro só aparece
  /// quando as tentativas acabam. Sem resposta anterior, mostra o carregando.
  R whenCached<R>({
    required R Function(T data) data,
    required R Function(Object error, StackTrace stackTrace) error,
    required R Function() loading,
  }) => isLoading && hasValue
      ? data(requireValue)
      : when(data: data, error: error, loading: loading);
}

extension SessionCacheReload on WidgetRef {
  /// Busca de novo direto no servidor, sem reapresentar a cópia da sessão.
  /// Usado na atualização manual e depois de alterações da própria pessoa,
  /// para a tela não voltar por um instante ao estado anterior.
  void reloadFromServer(ProviderOrFamily provider, String uid, String key) {
    read(sessionCacheProvider).forget(uid, key);
    invalidate(provider);
  }
}
