final class DistributionConfig {
  /// Endereço público do instalador, informado no build com
  /// `--dart-define=APP_DOWNLOAD_URL=https://...`. Vazio enquanto o APK for
  /// distribuído diretamente, pois o repositório do GitHub é privado.
  static const downloadUrl = String.fromEnvironment('APP_DOWNLOAD_URL');

  /// Site público do app (Firebase Hosting do projeto `where-is-fut`),
  /// divulgado na arte e na legenda da carta compartilhada.
  static const siteUrl = 'https://where-is-fut.web.app';

  /// O mesmo endereço sem o protocolo, para exibir em imagens.
  static const siteAddress = 'where-is-fut.web.app';
}
