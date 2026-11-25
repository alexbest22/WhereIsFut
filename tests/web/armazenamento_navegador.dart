// Conferência do rascunho da súmula no IndexedDB de um navegador real.
// O `flutter test --platform chrome` não carrega nesta máquina; este alvo roda
// os mesmos cenários dentro do app web e mostra o resultado na tela.
//
// flutter build web --release -t tests/web/armazenamento_navegador.dart -o build/web-armazenamento
// node scripts/web-screen.mjs --root build/web-armazenamento --steps tests/web/roteiro-armazenamento.json --prefix armazenamento-web
import 'dart:async';
import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;
import 'package:where_is_fut/features/matches/data/browser_live_match_store.dart';
import 'package:where_is_fut/features/matches/data/live_match_store.dart';

final database =
    'whereisfut-conferencia-${DateTime.now().microsecondsSinceEpoch}';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

Future<void> throwsFormat(Future<Object?> work, [String? contains]) async {
  try {
    await work;
  } on FormatException catch (error) {
    if (contains != null && !error.message.contains(contains)) {
      throw StateError('Mensagem inesperada: ${error.message}');
    }
    return;
  }
  throw StateError('Era esperada uma recusa.');
}

/// Grava um texto direto no IndexedDB, como faria outra conta ou um
/// rascunho adulterado.
Future<void> rawPut(String key, String text) async {
  final open = web.window.indexedDB.open(database, 1);
  open.onupgradeneeded = ((web.Event _) {
    (open.result as web.IDBDatabase).createObjectStore('sumulas');
  }).toJS;
  final opened = Completer<web.IDBDatabase>();
  open.onsuccess = ((web.Event _) => opened.complete(
    open.result as web.IDBDatabase,
  )).toJS;
  final db = await opened.future;
  final tx = db.transaction('sumulas'.toJS, 'readwrite');
  final done = Completer<void>();
  tx.oncomplete = ((web.Event _) => done.complete()).toJS;
  tx.objectStore('sumulas').put(text.toJS, key.toJS);
  await done.future;
  db.close();
}

IndexedDbLiveMatchStore store(String identity) =>
    IndexedDbLiveMatchStore(identity, database: database);

final scenarios = <String, Future<void> Function()>{
  'gravar em ordem, reabrir e isolar conta projeto e partida': () async {
    final a = store('demo|a|g|m'),
        b = store('demo|b|g|m'),
        online = store('online|a|g|m'),
        other = store('demo|a|g|m2');
    check(await a.load() == null, 'rascunho inicial deveria ser vazio');
    await Future.wait([
      a.save({
        'pendentes': [1],
      }),
      a.save({
        'pendentes': [1, 2],
      }),
    ]);
    check(
      '${(await a.load())!['pendentes']}' == '[1, 2]',
      'ordem das gravações',
    );
    check(await b.load() == null, 'outra conta');
    check(await online.load() == null, 'outro projeto');
    check(await other.load() == null, 'outra partida');
    for (final s in [a, b, online, other]) {
      s.close();
    }
    final reopened = store('demo|a|g|m');
    check('${(await reopened.load())!['pendentes']}' == '[1, 2]', 'reabertura');
    reopened.close();
  },
  'recusar rascunho de outra identidade na mesma chave': () async {
    await rawPut(
      LiveMatchDraftCodec.key('demo|b|g|x'),
      LiveMatchDraftCodec.encode('demo|a|g|x', {
        'pendentes': [9],
      }),
    );
    final b = store('demo|b|g|x');
    await throwsFormat(b.load());
    b.close();
  },
  'deixar a mesma súmula editável em uma aba só': () async {
    final first = store('demo|a|g|lock'), second = store('demo|a|g|lock');
    await first.save({'aba': 1});
    await throwsFormat(second.load(), 'outra aba');
    await throwsFormat(second.save({'aba': 2}));
    second.close();
    first.close();
    final third = store('demo|a|g|lock');
    check((await third.load())!['aba'] == 1, 'súmula assumida após fechar');
    third.close();
  },
  'voltar rápido para a súmula esperar a trava anterior': () async {
    final first = store('demo|a|g|back');
    await first.save({'v': 1});
    final next = store('demo|a|g|back');
    final loading = next.load();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    first.close();
    check((await loading)!['v'] == 1, 'trava transferida');
    next.close();
  },
};

Future<void> main() async {
  final results = <String>[];
  var passed = 0;
  for (final MapEntry(key: name, value: run) in scenarios.entries) {
    try {
      await run();
      passed++;
      results.add('Aprovado: $name');
    } catch (error) {
      results.add('Falhou: $name ($error)');
    }
    web.console.log(results.last.toJS);
  }
  web.window.indexedDB.deleteDatabase(database);
  final summary = '$passed de ${scenarios.length} verificações aprovadas';
  web.console.log(summary.toJS);
  runApp(
    MaterialApp(
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [Text(summary), for (final line in results) Text(line)],
        ),
      ),
    ),
  );
}
