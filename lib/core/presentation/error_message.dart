import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

String errorMessage(Object error) {
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'invalid-email' => 'Informe um e-mail válido.',
      'weak-password' => 'Use uma senha com pelo menos 8 caracteres.',
      'email-already-in-use' =>
        'Não foi possível criar a conta com este e-mail. Tente entrar.',
      'too-many-requests' => 'Muitas tentativas. Aguarde e tente novamente.',
      'network-request-failed' => 'Não foi possível conectar. Tente novamente.',
      _ => 'Não foi possível entrar. Confira seu e-mail e sua senha.',
    };
  }
  if (error is FirebaseFunctionsException &&
      [
        'invalid-argument',
        'failed-precondition',
        'permission-denied',
        'not-found',
        'already-exists',
        'resource-exhausted',
      ].contains(error.code)) {
    return error.message ?? 'Não foi possível concluir esta ação.';
  }
  if (error is FirebaseException && error.code == 'permission-denied') {
    return 'Você não tem acesso a estes dados.';
  }
  return 'Não foi possível concluir. Verifique a conexão e tente novamente.';
}
