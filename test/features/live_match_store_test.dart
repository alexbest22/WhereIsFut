import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/matches/data/live_match_store.dart';

void main() {
  test('gravar rascunhos em ordem e isolar UID projeto grupo e partida', () async {
    final workspace = Directory.current.absolute.path,
        root = Directory(
          '$workspace${Platform.pathSeparator}.dart_tool${Platform.pathSeparator}live-store-test-${DateTime.now().microsecondsSinceEpoch}',
        );
    await root.create(recursive: true);
    addTearDown(() async {
      final safe =
          Directory('$workspace${Platform.pathSeparator}.dart_tool')
              .absolute
              .path +
          Platform.pathSeparator;
      if (!root.absolute.path.startsWith(safe)) {
        throw StateError('Pasta de teste fora do workspace.');
      }
      await root.delete(recursive: true);
    });
    Future<Directory> directory() async => root;
    final a = FileLiveMatchStore('demo|a|g|m', directory: directory),
        b = FileLiveMatchStore('demo|b|g|m', directory: directory),
        online = FileLiveMatchStore('online|a|g|m', directory: directory);
    await Future.wait([
      a.save({
        'pendentes': [1],
      }),
      a.save({
        'pendentes': [1, 2],
      }),
    ]);
    expect((await a.load())!['pendentes'], [1, 2]);
    expect(await b.load(), isNull);
    expect(await online.load(), isNull);
    final fileA = File(
          '${root.path}/${sha256.convert(utf8.encode('demo|a|g|m'))}.json',
        ),
        fileB = File(
          '${root.path}/${sha256.convert(utf8.encode('demo|b|g|m'))}.json',
        );
    await fileA.copy(fileB.path);
    await expectLater(b.load(), throwsFormatException);
  });

  test('envelope do rascunho recusar outra identidade e passar de 2 MB', () {
    final text = LiveMatchDraftCodec.encode('demo|a|g|m', {
      'pendentes': [1],
    });
    expect(LiveMatchDraftCodec.decode('demo|a|g|m', text), {
      'pendentes': [1],
    });
    expect(
      () => LiveMatchDraftCodec.decode('demo|b|g|m', text),
      throwsFormatException,
    );
    expect(
      () => LiveMatchDraftCodec.encode('demo|a|g|m', {
        'texto': 'x' * LiveMatchDraftCodec.maxBytes,
      }),
      throwsFormatException,
    );
    expect(LiveMatchDraftCodec.key('demo|a|g|m'), isNot(contains('demo')));
  });
}
