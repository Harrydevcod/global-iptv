import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Serviços externos que pedem uma chave pessoal.
enum ApiService { gemini, groq, deepl, tmdb, youtube, openSubtitles, subdl }

/// Resultado do último teste de uma chave.
enum KeyStatus { untested, ok, invalid, limited, offline }

/// Pedido HTTP GET que devolve só o código de estado (injetável nos testes).
typedef KeyProbe = Future<int> Function(Uri url, Map<String, String> headers);

class ApiServiceInfo {
  const ApiServiceInfo(this.name, this.purpose, this.where);
  final String name, purpose, where;
}

const apiServiceInfo = <ApiService, ApiServiceInfo>{
  ApiService.gemini: ApiServiceInfo(
    'Google Gemini',
    'Tradução de legendas, resumos e descrições',
    'aistudio.google.com → Get API key',
  ),
  ApiService.groq: ApiServiceInfo(
    'Groq',
    'Tradução de legendas, resumos e descrições',
    'console.groq.com → API Keys',
  ),
  ApiService.deepl: ApiServiceInfo(
    'DeepL',
    'Tradução de legendas (500 mil caracteres grátis por mês)',
    'deepl.com/pro-api → DeepL API Free',
  ),
  ApiService.tmdb: ApiServiceInfo(
    'TMDB',
    'Trailers, capas, títulos e géneros oficiais',
    'themoviedb.org → Definições → API',
  ),
  ApiService.youtube: ApiServiceInfo(
    'YouTube',
    'Trailers quando o TMDB não tem',
    'console.cloud.google.com → YouTube Data API v3',
  ),
  ApiService.openSubtitles: ApiServiceInfo(
    'OpenSubtitles',
    'Procurar legendas',
    'opensubtitles.com/consumers',
  ),
  ApiService.subdl: ApiServiceInfo(
    'SubDL',
    'Procurar legendas',
    'subdl.com/panel/api',
  ),
};

/// Cofre único das chaves de API: um só registo no armazenamento seguro do
/// sistema (Windows: DPAPI; Android: Keystore), nunca em ficheiros, registos
/// de erro, diagnóstico ou estatísticas. Guarda também o resultado do último
/// teste de cada chave.
class ApiKeyVault {
  ApiKeyVault({FlutterSecureStorage? storage, KeyProbe? probe})
    : _storage = storage ?? const FlutterSecureStorage(),
      _probe = probe ?? _httpProbe;

  static const storageKey = 'global_iptv_api_keys_v1';
  final FlutterSecureStorage _storage;
  final KeyProbe _probe;
  Future<void>? _loading;
  final _keys = <ApiService, String>{};
  final _status = <ApiService, KeyStatus>{};
  final _checkedAt = <ApiService, DateTime>{};

  Future<void> load() => _loading ??= () async {
    try {
      final raw = await _storage.read(key: storageKey);
      final data = raw == null ? null : jsonDecode(raw);
      if (data is! Map) return;
      final keys = data['keys'], checks = data['checks'];
      for (final s in ApiService.values) {
        if (keys is Map && keys[s.name] is String) {
          _keys[s] = keys[s.name] as String;
        }
        final c = checks is Map ? checks[s.name] : null;
        if (c is Map) {
          _status[s] = KeyStatus.values.firstWhere(
            (v) => v.name == c['r'],
            orElse: () => KeyStatus.untested,
          );
          final at = DateTime.tryParse('${c['at']}');
          if (at != null) _checkedAt[s] = at;
        }
      }
    } catch (_) {
      // Ilegível: começa vazio.
    }
  }();

  /// Esquece o que está em memória (testes e troca de aparelho).
  void reset() {
    _loading = null;
    _keys.clear();
    _status.clear();
    _checkedAt.clear();
  }

  String key(ApiService s) => _keys[s] ?? '';
  bool has(ApiService s) => key(s).isNotEmpty;
  KeyStatus status(ApiService s) =>
      has(s) ? (_status[s] ?? KeyStatus.untested) : KeyStatus.untested;
  DateTime? checkedAt(ApiService s) => _checkedAt[s];

  /// Guarda (ou apaga, se vazia) a chave. Uma chave nova fica "por testar".
  Future<void> set(ApiService s, String value) async {
    final clean = cleanKey(value);
    if (clean == key(s)) return;
    if (clean.isEmpty) {
      _keys.remove(s);
    } else {
      _keys[s] = clean;
    }
    _status.remove(s);
    _checkedAt.remove(s);
    await save();
  }

  /// Muda várias chaves de uma vez com uma só escrita.
  Future<void> setAll(Map<ApiService, String> values) async {
    var changed = false;
    for (final e in values.entries) {
      final clean = cleanKey(e.value);
      if (clean == key(e.key)) continue;
      changed = true;
      if (clean.isEmpty) {
        _keys.remove(e.key);
      } else {
        _keys[e.key] = clean;
      }
      _status.remove(e.key);
      _checkedAt.remove(e.key);
    }
    if (changed) await save();
  }

  Future<void> save() async {
    try {
      await _storage.write(
        key: storageKey,
        value: jsonEncode({
          'keys': {for (final e in _keys.entries) e.key.name: e.value},
          'checks': {
            for (final e in _status.entries)
              e.key.name: {
                'r': e.value.name,
                if (_checkedAt[e.key] != null)
                  'at': _checkedAt[e.key]!.toIso8601String(),
              },
          },
        }),
      );
    } catch (_) {
      // Sem armazenamento seguro: vale só nesta sessão.
    }
  }

  /// Testa a chave guardada com um pedido de leitura barato ao serviço.
  Future<KeyStatus> check(ApiService s) async {
    final k = key(s);
    if (k.isEmpty) return KeyStatus.untested;
    final result = await testKey(s, k, _probe);
    _status[s] = result;
    _checkedAt[s] = DateTime.now();
    await save();
    return result;
  }

  /// Tira espaços, aspas, quebras de linha e prefixos colados por engano
  /// ("Bearer ", "api_key=").
  static String cleanKey(String raw) {
    var k = raw.trim();
    k = k.replaceAll(RegExp(r'''^["'`]+|["'`]+$'''), '');
    k = k.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '');
    k = k.replaceFirst(
      RegExp(r'^(api[_-]?key|key)\s*[=:]\s*', caseSensitive: false),
      '',
    );
    return k.replaceAll(RegExp(r'\s'), '');
  }

  /// Serviços a que a chave pode pertencer, pelo formato. Vazio se não
  /// reconhecer (o utilizador escolhe).
  static List<ApiService> detect(String raw) {
    final k = cleanKey(raw);
    if (RegExp(r'^AIza[0-9A-Za-z_\-]{30,}$').hasMatch(k)) {
      return const [ApiService.gemini, ApiService.youtube];
    }
    // DeepL: UUID, com ":fx" no fim nas contas grátis.
    if (RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}(:fx)?$',
    ).hasMatch(k)) {
      return const [ApiService.deepl];
    }
    if (RegExp(r'^gsk_[0-9A-Za-z]{20,}$').hasMatch(k)) {
      return const [ApiService.groq];
    }
    // Token de leitura v4 do TMDB (JWT).
    if (RegExp(
      r'^eyJ[0-9A-Za-z_\-]+\.[0-9A-Za-z_\-]+\.[0-9A-Za-z_\-]+$',
    ).hasMatch(k)) {
      return const [ApiService.tmdb];
    }
    // Chave v3 do TMDB: 32 hexadecimais em minúsculas.
    if (RegExp(r'^[0-9a-f]{32}$').hasMatch(k)) {
      return const [ApiService.tmdb, ApiService.openSubtitles];
    }
    if (RegExp(r'^[0-9A-Za-z]{32}$').hasMatch(k)) {
      return const [ApiService.openSubtitles, ApiService.subdl];
    }
    if (RegExp(r'^[0-9A-Za-z_\-]{20,64}$').hasMatch(k)) {
      return const [ApiService.subdl, ApiService.openSubtitles];
    }
    return const [];
  }

  /// "••••a1B2": nunca mostra a chave inteira.
  static String mask(String key) {
    if (key.isEmpty) return '';
    final tail = key.length <= 8 ? '' : key.substring(key.length - 4);
    return '••••••$tail';
  }
}

/// Pedido de teste de cada serviço. A chave vai sempre em cabeçalho quando o
/// serviço o aceita (não fica em registos de proxies).
Future<KeyStatus> testKey(ApiService s, String key, KeyProbe probe) async {
  final (Uri url, Map<String, String> headers) = switch (s) {
    ApiService.gemini => (
      Uri.parse('https://generativelanguage.googleapis.com/v1beta/models'),
      {'x-goog-api-key': key},
    ),
    ApiService.groq => (
      Uri.parse('https://api.groq.com/openai/v1/models'),
      {'Authorization': 'Bearer $key'},
    ),
    ApiService.deepl => (
      Uri.parse('${deeplBase(key)}/v2/usage'),
      {'Authorization': 'DeepL-Auth-Key $key'},
    ),
    ApiService.tmdb =>
      key.startsWith('eyJ')
          ? (
              Uri.parse('https://api.themoviedb.org/3/configuration'),
              {'Authorization': 'Bearer $key'},
            )
          : (
              Uri.https('api.themoviedb.org', '/3/configuration', {
                'api_key': key,
              }),
              <String, String>{},
            ),
    ApiService.youtube => (
      Uri.https('www.googleapis.com', '/youtube/v3/i18nLanguages', {
        'part': 'snippet',
        'hl': 'pt',
      }),
      {'x-goog-api-key': key},
    ),
    ApiService.openSubtitles => (
      Uri.parse('https://api.opensubtitles.com/api/v1/infos/formats'),
      {'Api-Key': key, 'User-Agent': 'GlobalIPTV v1'},
    ),
    ApiService.subdl => (
      Uri.https('api.subdl.com', '/api/v1/subtitles', {
        'api_key': key,
        'film_name': 'test',
      }),
      <String, String>{},
    ),
  };
  try {
    final code = await probe(url, headers);
    if (code >= 200 && code < 300) return KeyStatus.ok;
    if (code == 429) return KeyStatus.limited;
    if (code == 400 || code == 401 || code == 403) return KeyStatus.invalid;
    return KeyStatus.offline;
  } catch (_) {
    return KeyStatus.offline;
  }
}

/// As chaves grátis do DeepL (":fx") usam outro servidor.
String deeplBase(String key) => key.trim().endsWith(':fx')
    ? 'https://api-free.deepl.com'
    : 'https://api.deepl.com';

Future<int> _httpProbe(Uri url, Map<String, String> headers) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.getUrl(url);
    headers.forEach(request.headers.set);
    final response = await request.close().timeout(const Duration(seconds: 10));
    // SubDL responde 200 com {"status":false} quando a chave é má.
    if (url.host == 'api.subdl.com' && response.statusCode == 200) {
      final body = await response
          .transform(utf8.decoder)
          .take(1)
          .join()
          .timeout(const Duration(seconds: 5));
      if (body.contains('"status":false') &&
          body.toLowerCase().contains('api')) {
        return 401;
      }
      return 200;
    }
    await response.drain<void>();
    return response.statusCode;
  } finally {
    client.close(force: true);
  }
}

final apiKeys = ApiKeyVault();
