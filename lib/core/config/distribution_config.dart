final class DistributionConfig {
  /// Endereço público do instalador, informado no build com
  /// `--dart-define=APP_DOWNLOAD_URL=https://...`. Vazio enquanto o APK for
  /// distribuído diretamente, pois o repositório do GitHub é privado.
  static const downloadUrl = String.fromEnvironment('APP_DOWNLOAD_URL');
}
