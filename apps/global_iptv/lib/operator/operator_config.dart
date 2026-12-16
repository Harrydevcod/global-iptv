/// Configuração do operador, definida no momento da compilação.
///
/// Exemplo:
/// `flutter run --dart-define=GLOBAL_PORTAL_URL=https://portal.exemplo.cv`
/// `--dart-define=GLOBAL_DEV_TOOLS=true` mostra as ferramentas de teste
/// (lista M3U e ligação Xtream manual) e nunca deve ir para produção.
class OperatorConfig {
  const OperatorConfig({
    required this.portalUrl,
    this.operatorName = 'Global IPTV',
    this.supportContact = '',
    this.devTools = false,
    this.offlineGrace = const Duration(hours: 72),
  });

  factory OperatorConfig.fromEnvironment() => const OperatorConfig(
    portalUrl: String.fromEnvironment('GLOBAL_PORTAL_URL'),
    operatorName: String.fromEnvironment(
      'GLOBAL_OPERATOR_NAME',
      defaultValue: 'Global IPTV',
    ),
    supportContact: String.fromEnvironment('GLOBAL_SUPPORT_CONTACT'),
    devTools: bool.fromEnvironment('GLOBAL_DEV_TOOLS'),
  );

  /// Endereço base do portal do operador (ISPM), sem barra final.
  final String portalUrl;
  final String operatorName;

  /// Telefone ou email mostrado em erros e conta suspensa.
  final String supportContact;
  final bool devTools;

  /// Tempo durante o qual a app abre sem confirmar a conta no portal
  /// (por exemplo, falha momentânea da ligação ao ISPM).
  final Duration offlineGrace;

  bool get hasPortal => portalUrl.trim().isNotEmpty;
}

/// Normaliza o código de ativação: maiúsculas, sem espaços nem hífenes.
/// Devolve `null` se o formato não for aceitável.
String? normalizeActivationCode(String input) {
  final code = input.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  if (!RegExp(r'^[A-Z0-9]{6,12}$').hasMatch(code)) return null;
  return code;
}
