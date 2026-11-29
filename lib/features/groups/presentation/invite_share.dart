import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/distribution_config.dart';
import '../domain/group_repository.dart';
import '../domain/invite_code.dart';
import '../domain/invite_link.dart';

abstract interface class InviteSharer {
  Future<void> share(String text, {required String subject});
}

final inviteSharerProvider = Provider<InviteSharer>(
  (ref) => const NativeInviteSharer(),
);

final class NativeInviteSharer implements InviteSharer {
  const NativeInviteSharer();
  @override
  Future<void> share(String text, {required String subject}) async {
    await SharePlus.instance.share(ShareParams(text: text, subject: subject));
  }
}

/// Sem o app, o link abre o site, que já serve para entrar no grupo; o APK
/// fica para quem usa Android e quer o app instalado.
String _downloadLine(String downloadUrl) => downloadUrl.isEmpty
    ? 'Ainda não tem o app? O link abre o WhereIsFut no navegador.'
    : 'Ainda não tem o app? O link abre o WhereIsFut no navegador. '
          'Para instalar no Android: $downloadUrl';

const _howTo =
    'Se o link não abrir, copie esta mensagem, abra o WhereIsFut e toque em '
    'Meus grupos → Entrar por convite. O código é preenchido '
    'automaticamente.';

/// Mensagem pronta para o WhatsApp: o código do grupo vai para a turma toda;
/// o individual, no privado, para uma pessoa. O link vem primeiro, porque é
/// o que a pessoa toca; o código continua no texto para quem copia a
/// mensagem ou digita.
String joinCodeMessage({
  required PeladaGroup group,
  required GroupJoinCode code,
  String downloadUrl = DistributionConfig.downloadUrl,
}) {
  final formatted = formatInviteCode(code.code);
  final individual = code.kind == JoinCodeKind.individual;
  return [
    individual
        ? 'Você recebeu um convite para o grupo "${group.name}" no WhereIsFut.'
        : 'Bora pro racha! Entre no grupo "${group.name}" no WhereIsFut.',
    '',
    'Toque no link para entrar:',
    inviteLink(code.code),
    '',
    individual
        ? 'Código individual (vale para uma pessoa): $formatted'
        : 'Código do grupo: $formatted',
    '',
    _howTo,
    '',
    _downloadLine(downloadUrl),
  ].join('\n');
}
