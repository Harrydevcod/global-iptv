import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_update.dart' show isNewerVersion;

/// Ficheiro que o operador edita (no GitHub) para falar com os clientes
/// sem publicar uma versão nova. Vazio desliga a função.
const operatorConfigUrl = String.fromEnvironment(
  'GLOBAL_OPERATOR_CONFIG',
  defaultValue:
      'https://raw.githubusercontent.com/Harrydevcod/global-iptv/operador/operador/config.json',
);

/// Uma mensagem do operador aos clientes (manutenção, pagamento, novidade).
class OperatorMessage {
  const OperatorMessage({
    required this.id,
    required this.title,
    required this.body,
    this.warning = false,
    this.from,
    this.until,
    this.platforms = const {},
  });

  final String id;
  final String title;
  final String body;

  /// Aviso (laranja) em vez de informação.
  final bool warning;
  final DateTime? from, until;

  /// 'android', 'windows'… vazio = todas.
  final Set<String> platforms;

  bool activeAt(DateTime now, String platform) =>
      (from == null || !now.isBefore(from!)) &&
      (until == null || now.isBefore(until!)) &&
      (platforms.isEmpty || platforms.contains(platform));

  static OperatorMessage? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], title = j['title'], body = j['body'];
    if (id is! String || id.isEmpty || title is! String || body is! String) {
      return null;
    }
    DateTime? date(Object? v) => v is String ? DateTime.tryParse(v) : null;
    return OperatorMessage(
      id: id,
      // Texto simples e curto: nunca HTML nem ligações a abrir sozinhas.
      title: _clip(title, 80),
      body: _clip(body, 600),
      warning: j['level'] == 'warning',
      from: date(j['from']),
      until: date(j['until']),
      platforms: {
        if (j['platforms'] is List)
          for (final p in j['platforms'] as List)
            if (p is String) p.toLowerCase(),
      },
    );
  }
}

String _clip(String s, int max) =>
    s.length <= max ? s.trim() : '${s.substring(0, max).trim()}…';

/// O que o operador define à distância. Só texto e números de versão:
/// servidor, contas e endereços nunca vêm daqui.
class OperatorConfig {
  const OperatorConfig({
    this.messages = const [],
    this.minVersion,
    this.support = '',
  });

  final List<OperatorMessage> messages;

  /// Abaixo desta versão a app pede para atualizar.
  final String? minVersion;

  /// Contacto do suporte a mostrar em Definições > Sobre.
  final String support;

  static OperatorConfig parse(String text) {
    final j = jsonDecode(text);
    if (j is! Map) return const OperatorConfig();
    final min = j['minVersion'];
    final support = j['support'];
    return OperatorConfig(
      messages: [
        if (j['messages'] is List)
          for (final m in (j['messages'] as List).take(20))
            ?OperatorMessage.fromJson(m),
      ],
      minVersion: min is String && RegExp(r'^\d+\.\d+\.\d+$').hasMatch(min)
          ? min
          : null,
      support: support is String ? _clip(support, 120) : '',
    );
  }

  bool outdated(String current) =>
      minVersion != null && isNewerVersion(minVersion!, current);

  List<OperatorMessage> active(DateTime now, String platform) => [
    for (final m in messages)
      if (m.activeAt(now, platform)) m,
  ];
}

/// Lê o ficheiro do operador (com cópia guardada para abrir sem internet)
/// e lembra-se das mensagens já mostradas.
class OperatorConfigStore extends ChangeNotifier {
  OperatorConfigStore({
    HttpClient Function()? client,
    FlutterSecureStorage? storage,
    this.url = operatorConfigUrl,
  }) : _client = client ?? HttpClient.new,
       _storage = storage ?? const FlutterSecureStorage();

  final HttpClient Function() _client;
  final FlutterSecureStorage _storage;
  final String url;
  static const _cacheKey = 'global_iptv_operator_v1';
  static const _seenKey = 'global_iptv_operator_seen_v1';

  OperatorConfig config = const OperatorConfig();
  Set<String> _seen = {};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final cached = await _storage.read(key: _cacheKey);
      if (cached != null) config = OperatorConfig.parse(cached);
      final seen = await _storage.read(key: _seenKey);
      if (seen != null) {
        _seen = {
          for (final s in jsonDecode(seen) as List)
            if (s is String) s,
        };
      }
    } catch (_) {}
  }

  /// Vai buscar a versão mais recente; sem internet fica a guardada.
  Future<void> refresh() async {
    await load();
    if (url.isEmpty) return;
    final client = _client()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.userAgentHeader, 'GlobalIPTV-app');
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode != 200) {
        await response.drain<void>();
        return;
      }
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 10));
      if (text.length > 64 * 1024) return;
      config = OperatorConfig.parse(text);
      notifyListeners();
      try {
        await _storage.write(key: _cacheKey, value: text);
      } catch (_) {}
    } catch (_) {
      // Sem internet ou ficheiro inválido: fica o que havia.
    } finally {
      client.close(force: true);
    }
  }

  /// Mensagens ativas ainda não mostradas neste aparelho.
  List<OperatorMessage> unseen(DateTime now, String platform) => [
    for (final m in config.active(now, platform))
      if (!_seen.contains(m.id)) m,
  ];

  Future<void> markSeen(String id) async {
    _seen = {..._seen, id};
    // Guarda só as últimas 100.
    final list = _seen.toList();
    if (list.length > 100) _seen = list.sublist(list.length - 100).toSet();
    try {
      await _storage.write(key: _seenKey, value: jsonEncode(_seen.toList()));
    } catch (_) {}
  }
}

final operatorConfig = OperatorConfigStore();

String get currentPlatformName => kIsWeb ? 'web' : Platform.operatingSystem;
