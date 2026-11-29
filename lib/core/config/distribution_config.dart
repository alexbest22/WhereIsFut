final class DistributionConfig {
  /// Página da versão mais recente no GitHub Releases, com o APK assinado.
  /// Desde que o repositório ficou público, qualquer pessoa baixa por ela.
  /// Um build pode apontar para outro endereço com
  /// `--dart-define=APP_DOWNLOAD_URL=https://...`, ou omitir o download com
  /// o valor vazio.
  static const downloadUrl = String.fromEnvironment(
    'APP_DOWNLOAD_URL',
    defaultValue: 'https://github.com/alexbest22/WhereIsFut/releases/latest',
  );

  /// Site público do app (Firebase Hosting do projeto `where-is-fut`),
  /// divulgado na arte e na legenda da carta compartilhada e nos links de
  /// convite.
  static const siteUrl = 'https://where-is-fut.web.app';

  /// O mesmo endereço sem o protocolo, para exibir em imagens.
  static const siteAddress = 'where-is-fut.web.app';
}
