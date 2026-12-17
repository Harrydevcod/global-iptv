/// Configuração definida no momento da compilação.
///
/// Exemplo:
/// `flutter run --dart-define=GLOBAL_DEFAULT_SERVER=https://tv.exemplo.cv:8080`
/// `--dart-define=GLOBAL_DEV_TOOLS=true` mostra as ferramentas de teste
/// (lista M3U e fontes Xtream múltiplas) e nunca deve ir para produção.
class AppConfig {
  const AppConfig({
    this.appName = 'Global IPTV',
    this.defaultServer = '',
    this.supportContact = '',
    this.devTools = false,
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
    appName: String.fromEnvironment(
      'GLOBAL_APP_NAME',
      defaultValue: 'Global IPTV',
    ),
    defaultServer: String.fromEnvironment('GLOBAL_DEFAULT_SERVER'),
    supportContact: String.fromEnvironment('GLOBAL_SUPPORT_CONTACT'),
    devTools: bool.fromEnvironment('GLOBAL_DEV_TOOLS'),
  );

  final String appName;

  /// Servidor IPTV já preenchido. Vazio obriga o cliente a escrevê-lo.
  final String defaultServer;

  /// Telefone ou email mostrado em erros e conta expirada/suspensa.
  final String supportContact;
  final bool devTools;

  bool get hasDefaultServer => defaultServer.trim().isNotEmpty;
}
