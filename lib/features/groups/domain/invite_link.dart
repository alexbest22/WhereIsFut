import '../../../core/config/distribution_config.dart';
import 'invite_code.dart';

/// Primeiro trecho do caminho dos links de convite no site:
/// `https://where-is-fut.web.app/convite/FUT-XXXX-XXXX`.
///
/// O WhatsApp só torna tocáveis os endereços `https://`. O mesmo link abre o
/// app Android, quando instalado (App Links verificados pelo
/// `/.well-known/assetlinks.json` do site), ou o próprio site, que é o app no
/// navegador.
const inviteLinkSegment = 'convite';

/// Link tocável do convite com o código [code] (os 8 símbolos).
String inviteLink(String code, {String site = DistributionConfig.siteUrl}) =>
    '$site/$inviteLinkSegment/${formatInviteCode(code)}';

/// Convite contido num link recebido, ou `null` se o link for de outra coisa.
///
/// O domínio não é conferido: no Android, o filtro do manifesto já limita os
/// links ao site, e na web o endereço é o do próprio site (inclusive o local,
/// nos testes). O link só preenche a tela do convite; a entrada no grupo
/// continua dependendo da confirmação da pessoa e das regras do Firestore.
/// Tokens longos das versões até 0.1.5 nunca foram enviados por link.
InviteInput? inviteFromLink(Uri uri) {
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  final segments = [
    for (final segment in uri.pathSegments)
      if (segment.isNotEmpty) segment,
  ];
  if (segments.length != 2 ||
      segments.first.toLowerCase() != inviteLinkSegment) {
    return null;
  }
  final invite = InviteInput.parse(segments.last);
  return invite == null || invite.legacy ? null : invite;
}

/// Origem dos links que abrem o app: no Android, os App Links; na web, o
/// endereço com que o site foi aberto.
abstract interface class InviteLinkSource {
  /// Inclui o link que abriu o app e os que chegarem com ele aberto.
  Stream<Uri> get links;
}

/// Sem links: plataformas sem App Links e testes que não os usam.
final class NoInviteLinks implements InviteLinkSource {
  const NoInviteLinks();
  @override
  Stream<Uri> get links => const Stream.empty();
}

/// Guarda o código recebido por link enquanto a pessoa entra, cria a conta,
/// confirma o e-mail e preenche o perfil, que podem fechar o app ou a aba.
///
/// Fica só no aparelho, fora do Firestore. As implementações não lançam
/// erros: sem armazenamento, o convite vale apenas enquanto o app estiver
/// aberto.
abstract interface class PendingInviteStore {
  /// Os 8 símbolos do código guardado, ou `null` se não houver ou vencer.
  Future<String?> read();
  Future<void> write(String code);
  Future<void> clear();
}

/// Por quanto tempo o convite recebido por link fica guardado sem uso.
const pendingInviteLifetime = Duration(days: 7);

/// Registro guardado no aparelho: código e momento em que chegou.
Map<String, Object> pendingInviteRecord(String code, DateTime now) => {
  'codigo': code,
  'recebidoEm': now.millisecondsSinceEpoch,
};

/// Lê o [record] guardado; descarta registro ilegível, inválido ou vencido.
String? pendingInviteFromRecord(Object? record, DateTime now) {
  if (record is! Map) return null;
  final code = record['codigo'], received = record['recebidoEm'];
  if (code is! String || received is! int) return null;
  final age = now.difference(DateTime.fromMillisecondsSinceEpoch(received));
  if (age.isNegative || age > pendingInviteLifetime) return null;
  final invite = InviteInput.parse(code);
  return invite == null || invite.legacy ? null : invite.value;
}

/// Guarda só na memória do app; usada fora do Android e nos testes.
final class MemoryPendingInviteStore implements PendingInviteStore {
  String? _code;
  @override
  Future<String?> read() async => _code;
  @override
  Future<void> write(String code) async => _code = code;
  @override
  Future<void> clear() async => _code = null;
}
