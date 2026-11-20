import 'dart:math';

/// Alfabeto dos códigos de convite: 32 símbolos sem 0, 1, I e O, que se
/// confundem ao ditar ou digitar. Oito símbolos geram 2^40 combinações.
const inviteCodeAlphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
const inviteCodeLength = 8;
const inviteCodePrefix = 'FUT';

/// Os dois convites usam o formato `FUT-XXXX-XXXX` e não expiram: valem até
/// que um responsável gere outro (ou revogue o atual).
enum JoinCodeKind {
  /// Vários usos, para a turma toda.
  group,

  /// Uso único, para uma pessoa.
  individual,
}

final _codeBody = RegExp('^[$inviteCodeAlphabet]{$inviteCodeLength}\$');
final _legacyToken = RegExp(r'^[A-Za-z0-9_-]{43}$');
final _codeInText = RegExp(
  '(?<![A-Za-z0-9_-])$inviteCodePrefix-([$inviteCodeAlphabet]{4})-'
  '([$inviteCodeAlphabet]{4})(?![A-Za-z0-9_-])',
  caseSensitive: false,
);
final _legacyInText = RegExp(
  r'(?<![A-Za-z0-9_-])[A-Za-z0-9_-]{43}(?![A-Za-z0-9_-])',
);

/// Convite digitado ou colado, já normalizado para consulta.
final class InviteInput {
  const InviteInput._(this.value, {this.legacy = false});

  /// Os 8 símbolos do código, ou o token longo de versões anteriores.
  final String value;

  /// Token de 43 caracteres gerado pelo app até a versão 0.1.5; continua
  /// aceito enquanto houver convites antigos válidos.
  final bool legacy;

  /// Interpreta somente o texto do campo: aceita o código com ou sem prefixo,
  /// hífens, espaços e minúsculas.
  static InviteInput? parse(String raw) {
    final text = raw.trim();
    if (_legacyToken.hasMatch(text)) return InviteInput._(text, legacy: true);
    var code = text.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
    if (code.length == inviteCodeLength + inviteCodePrefix.length &&
        code.startsWith(inviteCodePrefix)) {
      code = code.substring(inviteCodePrefix.length);
    }
    return _codeBody.hasMatch(code) ? InviteInput._(code) : null;
  }

  /// Procura um convite dentro de uma mensagem copiada (por exemplo, do
  /// WhatsApp). O código exige o formato completo `FUT-XXXX-XXXX`.
  static InviteInput? find(String text) {
    final code = _codeInText.firstMatch(text);
    if (code != null) {
      return InviteInput._('${code[1]}${code[2]}'.toUpperCase());
    }
    final token = _legacyInText.firstMatch(text);
    return token == null ? null : InviteInput._(token[0]!, legacy: true);
  }

  /// Texto exibido no campo depois de reconhecer o convite.
  String get display => legacy ? value : formatInviteCode(value);
}

/// Gera os 8 símbolos do código com gerador criptográfico.
String generateInviteCode([Random? random]) {
  final source = random ?? Random.secure();
  return List.generate(
    inviteCodeLength,
    (_) => inviteCodeAlphabet[source.nextInt(inviteCodeAlphabet.length)],
  ).join();
}

/// `K7M2QX9P` → `FUT-K7M2-QX9P`.
String formatInviteCode(String code) =>
    '$inviteCodePrefix-${code.substring(0, 4)}-${code.substring(4)}';
