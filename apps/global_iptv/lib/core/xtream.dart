import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

enum XtreamKind { live, movie, series }

class XtreamItem {
  const XtreamItem({
    required this.id,
    required this.name,
    required this.kind,
    this.extension = '',
    this.categoryId = '',
  });
  final String id;
  final String name;
  final XtreamKind kind;
  final String extension;
  final String categoryId;
}

class XtreamCategory {
  const XtreamCategory(this.id, this.name);
  final String id;
  final String name;
}

/// Só identifica países em prefixos explícitos da categoria do provedor.
String countryForCategory(String name) {
  final normalized = name.trim().toUpperCase();
  const countries = {
    'PT': 'Portugal',
    'PORTUGAL': 'Portugal',
    'BR': 'Brasil',
    'BRASIL': 'Brasil',
    'BRAZIL': 'Brasil',
    'CV': 'Cabo Verde',
    'CABO VERDE': 'Cabo Verde',
    'AO': 'Angola',
    'ANGOLA': 'Angola',
    'MZ': 'Moçambique',
    'MOÇAMBIQUE': 'Moçambique',
    'US': 'Estados Unidos',
    'USA': 'Estados Unidos',
    'UK': 'Reino Unido',
    'GB': 'Reino Unido',
    'FR': 'França',
    'FRANCE': 'França',
    'ES': 'Espanha',
    'SPAIN': 'Espanha',
    'ESPAÑA': 'Espanha',
  };
  for (final entry in countries.entries) {
    if (normalized == entry.key ||
        normalized.startsWith('|${entry.key}|') ||
        normalized.startsWith('[${entry.key}]') ||
        normalized.startsWith('${entry.key}:') ||
        normalized.startsWith('${entry.key} -')) {
      return entry.value;
    }
  }
  return 'Outros';
}

class XtreamException implements Exception {
  const XtreamException(this.message);
  final String message;
}

/// Utilizador ou palavra-passe recusados pelo servidor.
class XtreamAuthException extends XtreamException {
  const XtreamAuthException()
    : super('Utilizador ou palavra-passe incorretos.');
}

enum XtreamAccountStatus { active, expired, suspended }

/// Dados da conta devolvidos em `user_info`.
class XtreamAccount {
  const XtreamAccount({
    required this.status,
    this.expiresAt,
    this.maxConnections,
  });
  final XtreamAccountStatus status;

  /// `null` quando a conta não expira.
  final DateTime? expiresAt;
  final int? maxConnections;

  static XtreamAccount fromUserInfo(Map<dynamic, dynamic> info, DateTime now) {
    final seconds = int.tryParse(info['exp_date']?.toString() ?? '');
    final expires = seconds == null || seconds <= 0
        ? null
        : DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
    final raw = info['status']?.toString().trim().toLowerCase() ?? 'active';
    var status = switch (raw) {
      'active' || '' => XtreamAccountStatus.active,
      'expired' => XtreamAccountStatus.expired,
      _ => XtreamAccountStatus.suspended,
    };
    if (status == XtreamAccountStatus.active &&
        expires != null &&
        expires.isBefore(now.toUtc())) {
      status = XtreamAccountStatus.expired;
    }
    return XtreamAccount(
      status: status,
      expiresAt: expires,
      maxConnections: int.tryParse(info['max_connections']?.toString() ?? ''),
    );
  }
}

class XtreamClient {
  XtreamClient({
    required String server,
    required this.username,
    required this.password,
    HttpClient? client,
  }) : base = _parseServer(server),
       _http = client ?? HttpClient();

  final Uri base;
  final String username;
  final String password;
  final HttpClient _http;
  static const _timeout = Duration(seconds: 20);
  static const _maxBytes = 128 * 1024 * 1024;

  static Uri _parseServer(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const XtreamException(
        'Introduza um endereço de servidor HTTP ou HTTPS válido.',
      );
    }
    return uri.replace(path: uri.path.replaceFirst(RegExp(r'/+$'), ''));
  }

  Uri _uri(List<String> segments, [Map<String, String>? query]) => base.replace(
    pathSegments: [
      ...base.pathSegments.where((s) => s.isNotEmpty),
      ...segments,
    ],
    queryParameters: query,
  );

  Future<dynamic> _get({
    String? action,
    Map<String, String> extra = const {},
  }) async {
    final uri = _uri(
      ['player_api.php'],
      {'username': username, 'password': password, 'action': ?action, ...extra},
    );
    try {
      final request = await _http.getUrl(uri).timeout(_timeout);
      request.followRedirects = false;
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != 200) {
        throw const XtreamException('O servidor não aceitou o pedido.');
      }
      final bytes = BytesBuilder(copy: false);
      var byteCount = 0;
      await for (final chunk in response.timeout(_timeout)) {
        byteCount += chunk.length;
        if (byteCount > _maxBytes) {
          throw const XtreamException(
            'A resposta do servidor é demasiado grande.',
          );
        }
        bytes.add(chunk);
      }
      return jsonDecode(utf8.decode(bytes.takeBytes()));
    } on XtreamException {
      rethrow;
    } catch (_) {
      throw const XtreamException(
        'Não foi possível comunicar com o servidor. Verifique o endereço e a ligação.',
      );
    }
  }

  Future<void> authenticate() async {
    final data = await _get();
    final info = data is Map ? data['user_info'] : null;
    if (info is! Map ||
        info['auth']?.toString() != '1' ||
        (info['status'] != null &&
            info['status'].toString().toLowerCase() != 'active')) {
      throw const XtreamException('A conta não foi aceite ou não está ativa.');
    }
  }

  /// Lê o estado da conta. Lança [XtreamAuthException] se o servidor recusar
  /// as credenciais; contas expiradas ou suspensas são devolvidas, não lançadas.
  Future<XtreamAccount> accountInfo({DateTime? now}) async {
    final data = await _get();
    final info = data is Map ? data['user_info'] : null;
    if (info is! Map) {
      throw const XtreamException('O servidor não respondeu como IPTV Xtream.');
    }
    if (info['auth']?.toString() != '1') throw const XtreamAuthException();
    return XtreamAccount.fromUserInfo(info, now ?? DateTime.now());
  }

  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async {
    final action = switch (kind) {
      XtreamKind.live => 'get_live_streams',
      XtreamKind.movie => 'get_vod_streams',
      XtreamKind.series => 'get_series',
    };
    final data = await _get(
      action: action,
      extra: {'category_id': ?categoryId},
    );
    if (data is! List) {
      throw const XtreamException('O catálogo recebido é inválido.');
    }
    return List.unmodifiable(
      data
          .whereType<Map>()
          .map((row) {
            final id =
                row[kind == XtreamKind.series ? 'series_id' : 'stream_id']
                    ?.toString() ??
                '';
            final name = row['name']?.toString().trim() ?? '';
            return XtreamItem(
              id: id,
              name: name,
              kind: kind,
              extension: row['container_extension']?.toString() ?? '',
              categoryId: row['category_id']?.toString() ?? '',
            );
          })
          .where((item) => _validId(item.id) && item.name.isNotEmpty),
    );
  }

  Future<List<XtreamCategory>> categories(XtreamKind kind) async {
    final action = switch (kind) {
      XtreamKind.live => 'get_live_categories',
      XtreamKind.movie => 'get_vod_categories',
      XtreamKind.series => 'get_series_categories',
    };
    final data = await _get(action: action);
    if (data is! List) throw const XtreamException('Categorias indisponíveis.');
    final seen = <String>{};
    return List.unmodifiable(
      data
          .whereType<Map>()
          .map(
            (row) => XtreamCategory(
              row['category_id']?.toString() ?? '',
              row['category_name']?.toString().trim() ?? '',
            ),
          )
          .where(
            (category) =>
                category.id.isNotEmpty &&
                category.name.isNotEmpty &&
                seen.add(category.id),
          ),
    );
  }

  Future<Map<String, List<XtreamItem>>> episodes(String seriesId) async {
    if (!_validId(seriesId)) throw const XtreamException('Série inválida.');
    final data = await _get(
      action: 'get_series_info',
      extra: {'series_id': seriesId},
    );
    final groups = data is Map ? data['episodes'] : null;
    if (groups is! Map) {
      throw const XtreamException('Os episódios recebidos são inválidos.');
    }
    final result = <String, List<XtreamItem>>{};
    for (final group in groups.entries) {
      if (group.value is! List) continue;
      final items = (group.value as List)
          .whereType<Map>()
          .map(
            (row) => XtreamItem(
              id: row['id']?.toString() ?? '',
              name: row['title']?.toString().trim() ?? '',
              kind: XtreamKind.series,
              extension: row['container_extension']?.toString() ?? '',
            ),
          )
          .where((item) => _validId(item.id) && item.name.isNotEmpty)
          .toList(growable: false);
      if (items.isNotEmpty) result[group.key.toString()] = items;
    }
    return result;
  }

  static bool _validId(String id) => RegExp(r'^\d+$').hasMatch(id);
  Uri stream(XtreamItem item) {
    if (!_validId(item.id)) throw const XtreamException('Conteúdo inválido.');
    final ext = item.kind == XtreamKind.live
        ? 'ts'
        : item.extension.toLowerCase();
    if (!RegExp(r'^[a-z0-9]{1,8}$').hasMatch(ext)) {
      throw const XtreamException('Formato de vídeo indisponível.');
    }
    final directory = switch (item.kind) {
      XtreamKind.live => 'live',
      XtreamKind.movie => 'movie',
      XtreamKind.series => 'series',
    };
    return _uri([directory, username, password, '${item.id}.$ext']);
  }

  void close() => _http.close(force: true);
}
