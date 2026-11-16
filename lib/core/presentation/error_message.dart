import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';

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
  if (error is FormatException) return error.message;
  if (error is PlatformException) {
    return switch (error.code) {
      'camera_access_denied' || 'photo_access_denied' =>
        'Permita acesso à câmera ou às fotos nas configurações do aparelho.',
      'camera_unavailable' => 'A câmera não está disponível neste aparelho.',
      _ => 'Não foi possível abrir ou processar a foto. Tente novamente.',
    };
  }
  if (error is StateError) return error.message.toString();
  if (error is FirebaseException && error.code == 'permission-denied') {
    return 'Você não tem acesso a estes dados.';
  }
  return 'Não foi possível concluir. Verifique a conexão e tente novamente.';
}
