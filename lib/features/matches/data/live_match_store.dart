import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

abstract interface class LiveMatchStore {
  Future<Map<String, dynamic>?> load();
  Future<void> save(Map<String, dynamic> value);
}

/// Armazenamento que reserva recursos (como a trava entre abas do navegador)
/// e precisa liberá-los quando a súmula é fechada.
abstract interface class ClosableLiveMatchStore implements LiveMatchStore {
  void close();
}

/// Envelope comum a todos os armazenamentos do rascunho: o texto gravado
/// carrega a identidade `projeto|conta|grupo|partida` e o esquema, e nunca
/// passa de 2 MB.
abstract final class LiveMatchDraftCodec {
  static const maxBytes = 2097152;

  /// Nome do registro local, sem expor a identidade em texto claro.
  static String key(String identity) =>
      sha256.convert(utf8.encode(identity)).toString();

  static String encode(String identity, Map<String, dynamic> value) {
    final text = jsonEncode({
      'schema': 1,
      'identidade': identity,
      'dados': value,
    });
    if (utf8.encode(text).length > maxBytes) {
      throw const FormatException('Esta súmula atingiu o limite local.');
    }
    return text;
  }

  static Map<String, dynamic> decode(String identity, String text) {
    if (utf8.encode(text).length > maxBytes) {
      throw const FormatException('Rascunho de súmula muito grande.');
    }
    final d = jsonDecode(text) as Map<String, dynamic>;
    if (d['identidade'] != identity || d['schema'] != 1) {
      throw const FormatException('Rascunho de outra conta ou ambiente.');
    }
    return Map<String, dynamic>.from(d['dados'] as Map);
  }
}

final class FileLiveMatchStore implements LiveMatchStore {
  FileLiveMatchStore(this.identity, {this.directory});
  final String identity;
  final Future<Directory> Function()? directory;
  Future<void> _writes = Future.value();
  Future<File> _file() async {
    final dir = directory == null
        ? Directory('${(await getApplicationSupportDirectory()).path}/sumulas')
        : await directory!();
    await dir.create(recursive: true);
    return File('${dir.path}/${LiveMatchDraftCodec.key(identity)}.json');
  }

  @override
  Future<Map<String, dynamic>?> load() async {
    await _writes;
    final file = await _file();
    if (!await file.exists()) return null;
    if (await file.length() > LiveMatchDraftCodec.maxBytes) {
      throw const FormatException('Rascunho de súmula muito grande.');
    }
    return LiveMatchDraftCodec.decode(identity, await file.readAsString());
  }

  @override
  Future<void> save(Map<String, dynamic> value) {
    final text = LiveMatchDraftCodec.encode(identity, value);
    final work = _writes.catchError((Object _) {}).then((_) async {
      final file = await _file(), temp = File('${(await _file()).path}.tmp');
      await temp.writeAsString(text, flush: true);
      await temp.rename(file.path);
    });
    _writes = work;
    return work;
  }
}
