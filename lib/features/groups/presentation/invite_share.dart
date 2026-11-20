import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/distribution_config.dart';
import '../domain/group_repository.dart';
import '../domain/invite_code.dart';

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

String _downloadLine(String downloadUrl) => downloadUrl.isEmpty
    ? 'Ainda não tem o app? Peça o instalador a quem enviou este convite.'
    : 'Ainda não tem o app? Baixe aqui: $downloadUrl';

const _howTo =
    'Copie esta mensagem, abra o WhereIsFut e toque em Meus grupos → '
    'Entrar por convite. O código é preenchido automaticamente.';

/// Mensagem pronta para o WhatsApp: o código do grupo vai para a turma toda;
/// o individual, no privado, para uma pessoa.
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
    individual
        ? 'Código individual (vale para uma pessoa): $formatted'
        : 'Código do grupo: $formatted',
    '',
    _howTo,
    '',
    _downloadLine(downloadUrl),
  ].join('\n');
}
