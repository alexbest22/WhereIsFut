import 'dart:typed_data';

/// Fotos de perfil visíveis aos integrantes ativos de um grupo.
///
/// Cada pessoa guarda uma cópia da própria foto em cada grupo em que está
/// ativa (`groups/{g}/fotos/{uid}`). As regras só liberam a leitura enquanto
/// quem lê e o titular da foto estiverem ativos no grupo.
abstract interface class GroupPhotoRepository {
  /// Fotos das pessoas pedidas que estão visíveis; quem não tem foto, saiu do
  /// grupo ou não pode ser lido fica de fora.
  Future<Map<String, Uint8List>> load(String groupId, List<String> uids);

  /// Deixa a cópia do grupo igual à foto atual do perfil: grava, troca ou
  /// apaga. Sem mudança, não grava nada.
  Future<void> syncMine(String groupId);
}
