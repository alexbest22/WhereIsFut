import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'live_match_store.dart';

/// Rascunho da súmula no navegador. Usado quando o app roda na web.
LiveMatchStore? browserLiveMatchStore(String identity) =>
    IndexedDbLiveMatchStore(identity);

/// Guarda o rascunho no IndexedDB do navegador, com o mesmo envelope do
/// arquivo usado no Android: identidade `projeto|conta|grupo|partida`,
/// esquema e limite de 2 MB.
///
/// Duas abas com a mesma súmula sobrescreveriam o rascunho uma da outra e
/// poderiam apagar lances ainda não sincronizados. Uma trava do navegador
/// (Web Locks) deixa a súmula editável em uma aba só.
final class IndexedDbLiveMatchStore implements ClosableLiveMatchStore {
  IndexedDbLiveMatchStore(this.identity, {this.database = 'whereisfut'});
  final String identity, database;
  static const _table = 'sumulas';
  late final String _key = LiveMatchDraftCodec.key(identity);
  Future<web.IDBDatabase>? _db;
  Future<bool>? _lock;
  final _release = Completer<void>();
  Future<void> _writes = Future.value();

  @override
  Future<Map<String, dynamic>?> load() async {
    await _owned();
    await _writes.catchError((Object _) {});
    final text = await _request(
      (await _open())
          .transaction(_table.toJS, 'readonly')
          .objectStore(_table)
          .get(_key.toJS),
    );
    if (text == null) return null;
    if (!text.isA<JSString>()) {
      throw const FormatException('Rascunho de súmula inválido.');
    }
    return LiveMatchDraftCodec.decode(identity, (text as JSString).toDart);
  }

  @override
  Future<void> save(Map<String, dynamic> value) {
    final text = LiveMatchDraftCodec.encode(identity, value);
    final work = _writes.catchError((Object _) {}).then((_) async {
      await _owned();
      final tx = (await _open()).transaction(_table.toJS, 'readwrite');
      tx.objectStore(_table).put(text.toJS, _key.toJS);
      // Só considera gravado quando a transação termina.
      await _complete(tx);
    });
    _writes = work;
    return work;
  }

  @override
  void close() {
    if (!_release.isCompleted) _release.complete();
    unawaited(_db?.then((db) => db.close(), onError: (Object _) {}));
  }

  Future<void> _owned() async {
    if (!await (_lock ??= _acquire())) {
      throw const FormatException(
        'Esta súmula está aberta em outra aba deste navegador. '
        'Feche a outra aba e recarregue esta página.',
      );
    }
  }

  Future<bool> _acquire() async {
    final navigator = web.window.navigator;
    // Sem Web Locks (navegadores antigos), segue sem a proteção entre abas.
    if (!(navigator as JSObject).has('locks')) return true;
    // Ao sair e voltar rápido para a súmula, a trava da tela anterior ainda
    // pode estar sendo liberada; tenta por pouco mais de um segundo.
    for (var attempt = 0; attempt < 6; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      if (await _tryLock(navigator)) return true;
    }
    return false;
  }

  Future<bool> _tryLock(web.Navigator navigator) {
    final granted = Completer<bool>();
    navigator.locks
        .request(
          'whereisfut-sumula-$_key',
          web.LockOptions(ifAvailable: true),
          ((JSAny? lock) {
            if (lock == null) {
              granted.complete(false);
              return null;
            }
            granted.complete(true);
            // A trava fica com esta aba até a súmula fechar ou a página sair.
            return _release.future.toJS;
          }).toJS,
        )
        .toDart
        .then<void>(
          (_) {},
          onError: (Object error) {
            if (!granted.isCompleted) granted.completeError(error);
          },
        );
    return granted.future;
  }

  Future<web.IDBDatabase> _open() => _db ??= () async {
    final JSObject window = web.window;
    if (!window.has('indexedDB')) throw _unavailable;
    final request = web.window.indexedDB.open(database, 1);
    request.onupgradeneeded = ((web.Event _) {
      final db = request.result as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_table)) db.createObjectStore(_table);
    }).toJS;
    final db = await _request(request) as web.IDBDatabase;
    // Outra aba atualizando o banco: fecha esta conexão para não bloqueá-la.
    db.onversionchange = ((web.Event _) => db.close()).toJS;
    return db;
  }();

  static const _unavailable = FormatException(
    'Este navegador não permitiu guardar a súmula. '
    'Verifique se o armazenamento do site está liberado.',
  );

  static Future<JSAny?> _request(web.IDBRequest request) {
    final done = Completer<JSAny?>();
    request.onsuccess = ((web.Event _) => done.complete(request.result)).toJS;
    request.onerror = ((web.Event event) {
      event.preventDefault();
      done.completeError(_unavailable);
    }).toJS;
    if (request.isA<web.IDBOpenDBRequest>()) {
      (request as web.IDBOpenDBRequest).onblocked = ((web.Event _) {
        if (!done.isCompleted) done.completeError(_unavailable);
      }).toJS;
    }
    return done.future;
  }

  static Future<void> _complete(web.IDBTransaction tx) {
    final done = Completer<void>();
    tx.oncomplete = ((web.Event _) => done.complete()).toJS;
    void fail(web.Event _) {
      if (!done.isCompleted) {
        done.completeError(
          const FormatException('Não foi possível salvar a súmula.'),
        );
      }
    }

    tx.onerror = fail.toJS;
    tx.onabort = fail.toJS;
    return done.future;
  }
}
