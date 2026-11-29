import 'dart:convert';

import 'package:web/web.dart' as web;

import '../domain/invite_link.dart';

InviteLinkSource createInviteLinkSource() => const BrowserInviteLinkSource();

PendingInviteStore createPendingInviteStore() => BrowserPendingInviteStore();

/// O site aberto por `https://where-is-fut.web.app/convite/FUT-XXXX-XXXX`
/// recebe o convite pelo próprio endereço (o Hosting entrega o app em
/// qualquer caminho).
final class BrowserInviteLinkSource implements InviteLinkSource {
  const BrowserInviteLinkSource();

  @override
  Stream<Uri> get links async* {
    final address = Uri.base;
    if (inviteFromLink(address) == null) return;
    // O endereço volta para a raiz, preservando o estado e o trecho após `#`
    // que o Flutter usa no histórico. Assim, recarregar a página depois de
    // entrar no grupo não reabre o mesmo convite.
    try {
      final history = web.window.history;
      history.replaceState(history.state, '', '/${web.window.location.hash}');
    } catch (_) {
      // Sem acesso ao histórico, o convite só reaparece ao recarregar.
    }
    yield address;
  }
}

/// Convite pendente no `localStorage`: sobrevive a fechar a aba enquanto a
/// pessoa confirma o e-mail. No modo privado de alguns navegadores o
/// armazenamento falha e o convite fica só na memória da página.
final class BrowserPendingInviteStore implements PendingInviteStore {
  BrowserPendingInviteStore({DateTime Function()? clock})
    : _now = clock ?? DateTime.now;
  final DateTime Function() _now;
  static const _key = 'whereisfut.convitePendente';
  String? _memory;

  @override
  Future<String?> read() async {
    try {
      final text = web.window.localStorage.getItem(_key);
      if (text == null) return _memory;
      return pendingInviteFromRecord(jsonDecode(text), _now());
    } catch (_) {
      return _memory;
    }
  }

  @override
  Future<void> write(String code) async {
    _memory = code;
    try {
      web.window.localStorage.setItem(
        _key,
        jsonEncode(pendingInviteRecord(code, _now())),
      );
    } catch (_) {
      // Fica em [_memory].
    }
  }

  @override
  Future<void> clear() async {
    _memory = null;
    try {
      web.window.localStorage.removeItem(_key);
    } catch (_) {
      // Um registro que não sai vence sozinho em [pendingInviteLifetime].
    }
  }
}
