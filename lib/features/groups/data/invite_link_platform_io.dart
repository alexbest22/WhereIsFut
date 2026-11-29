import 'dart:convert';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/invite_link.dart';

/// App Links só no Android. Nos testes (rodam no Windows), sem o plugin
/// nativo, não há links e o convite fica na memória.
InviteLinkSource createInviteLinkSource() => Platform.isAndroid
    ? const AndroidInviteLinkSource()
    : const NoInviteLinks();

PendingInviteStore createPendingInviteStore() =>
    Platform.isAndroid ? FilePendingInviteStore() : MemoryPendingInviteStore();

/// Links `https://where-is-fut.web.app/convite/...` recebidos pelo filtro do
/// `AndroidManifest.xml`. O plugin guarda o link que abriu o app até o Dart
/// começar a ouvir, e depois entrega os que chegam com o app aberto.
final class AndroidInviteLinkSource implements InviteLinkSource {
  const AndroidInviteLinkSource();
  @override
  Stream<Uri> get links => AppLinks().uriLinkStream;
}

/// Convite pendente num arquivo do app, que resiste ao Android encerrar o
/// processo enquanto a pessoa confirma o e-mail em outro aplicativo.
final class FilePendingInviteStore implements PendingInviteStore {
  FilePendingInviteStore({DateTime Function()? clock})
    : _now = clock ?? DateTime.now;
  final DateTime Function() _now;

  Future<File> _file() async => File(
    '${(await getApplicationSupportDirectory()).path}/convite_pendente.json',
  );

  @override
  Future<String?> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      return pendingInviteFromRecord(
        jsonDecode(await file.readAsString()),
        _now(),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String code) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode(pendingInviteRecord(code, _now())),
        flush: true,
      );
    } catch (_) {
      // Sem arquivo, o convite continua na memória enquanto o app estiver
      // aberto.
    }
  }

  @override
  Future<void> clear() async {
    try {
      final file = await _file();
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Um registro que não sai vence sozinho em [pendingInviteLifetime].
    }
  }
}
