import 'api_keys.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'xtream.dart';

/// Como abrir os trailers: janela recolhida no ecrã ou ecrã inteiro.
enum TrailerMode { compact, fullscreen }

/// Pedido HTTP simples (substituível nos testes).
typedef TrailerHttp = Future<String> Function(Uri url);

Future<String> _get(Uri url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final req = await client.getUrl(url);
    final res = await req.close().timeout(const Duration(seconds: 10));
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    return body;
  } finally {
    client.close();
  }
}

/// Nome limpo para procurar ("|PT| Duna (2021) [4K]" → "Duna").
String trailerSearchName(String raw) {
  var name = raw
      .replaceAll(RegExp(r'^\s*[\[\(|][^\]\)|]{1,8}[\]\)|]\s*'), '')
      .replaceAll(RegExp(r'^\s*[A-Z]{2,3}\s*[:\-–|]\s*'), '')
      .replaceAll(RegExp(r'[\(\[]\s*(19|20)\d\d\s*[\)\]]'), '')
      .replaceAll(RegExp(r'[\(\[][^\)\]]*[\)\]]'), '')
      .replaceAll(RegExp(r'\s[-–|:]\s*(19|20)\d\d\s*$'), '')
      .replaceAll(
        RegExp(
          r'\b(4K|UHD|FHD|HD|SD|1080p|720p|HEVC|H265|MULTI|LEG|DUB)\b',
          caseSensitive: false,
        ),
        '',
      );
  name = name.replaceAll(RegExp(r'\s+'), ' ').trim();
  return name.isEmpty ? raw.trim() : name;
}

/// Pesquisa do YouTube (página normal) para quando não há trailer.
Uri youtubeSearchUrl(XtreamItem item) {
  final year = item.year > 0 ? ' ${item.year}' : '';
  return Uri.https('m.youtube.com', '/results', {
    'search_query': '${trailerSearchName(item.name)}$year trailer',
  });
}

/// Trailers em falta no catálogo: procura no TMDB e/ou na API do YouTube,
/// com chaves grátis do próprio utilizador (armazenamento seguro).
class TrailerFinder {
  TrailerFinder({
    FlutterSecureStorage? storage,
    TrailerHttp? http,
    ApiKeyVault? keys,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _http = http ?? _get,
       _vault = keys ?? apiKeys;
  final ApiKeyVault _vault;
  static const _key = 'global_iptv_trailers_v1';
  final FlutterSecureStorage _storage;
  final TrailerHttp _http;

  /// Pedidos HTTP (partilhados com a língua do conteúdo, para testes).
  TrailerHttp get http => _http;
  Future<void>? _loading;
  final _cache = <String, Uri?>{};

  String tmdbKey = '';
  String youtubeKey = '';
  TrailerMode mode = TrailerMode.compact;

  Future<void> load() => _loading ??= () async {
    try {
      final raw = await _storage.read(key: _key);
      final data = raw == null ? null : jsonDecode(raw);
      if (data is! Map) return;
      tmdbKey = '${data['tmdb'] ?? ''}';
      youtubeKey = '${data['yt'] ?? ''}';
      mode = data['mode'] == 'full'
          ? TrailerMode.fullscreen
          : TrailerMode.compact;
    } catch (_) {
      // Valores por defeito.
    }
    // Chaves no cofre único; as antigas daqui passam para lá.
    await _vault.load();
    final legacy = <ApiService, String>{
      if (!_vault.has(ApiService.tmdb) && tmdbKey.isNotEmpty)
        ApiService.tmdb: tmdbKey,
      if (!_vault.has(ApiService.youtube) && youtubeKey.isNotEmpty)
        ApiService.youtube: youtubeKey,
    };
    if (legacy.isNotEmpty) {
      await _vault.setAll(legacy);
      await save();
    }
    reloadKeys();
  }();

  /// Lê de novo as chaves do cofre (depois do ecrã "Chaves de API").
  void reloadKeys() {
    tmdbKey = _vault.key(ApiService.tmdb);
    youtubeKey = _vault.key(ApiService.youtube);
    _cache.clear();
  }

  Future<void> save() async {
    _cache.clear();
    await _vault.setAll({
      ApiService.tmdb: tmdbKey,
      ApiService.youtube: youtubeKey,
    });
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode({
          'mode': mode == TrailerMode.fullscreen ? 'full' : 'compact',
        }),
      );
    } catch (_) {
      // Sem armazenamento: vale só nesta sessão.
    }
  }

  bool get configured =>
      tmdbKey.trim().isNotEmpty || youtubeKey.trim().isNotEmpty;

  /// Endereço do trailer no YouTube, ou null se não encontrar.
  Future<Uri?> find(XtreamItem item) async {
    await load();
    final cacheKey = '${item.kind.name}|${item.name}|${item.year}';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey];
    Uri? found;
    if (tmdbKey.trim().isNotEmpty) {
      try {
        found = await _fromTmdb(item);
      } catch (_) {}
    }
    if (found == null && youtubeKey.trim().isNotEmpty) {
      try {
        found = await _fromYoutube(item);
      } catch (_) {}
    }
    _cache[cacheKey] = found;
    return found;
  }

  Future<Uri?> _fromTmdb(XtreamItem item) async {
    final tv = item.kind == XtreamKind.series;
    final key = tmdbKey.trim();
    final query = {
      'api_key': key,
      'query': trailerSearchName(item.name),
      'language': 'pt-PT',
      if (item.year > 0) (tv ? 'first_air_date_year' : 'year'): '${item.year}',
    };
    final search = jsonDecode(
      await _http(
        Uri.https(
          'api.themoviedb.org',
          '/3/search/${tv ? 'tv' : 'movie'}',
          query,
        ),
      ),
    );
    final results = search is Map ? search['results'] : null;
    if (results is! List || results.isEmpty) return null;
    final id = (results.first as Map)['id'];
    final videos = jsonDecode(
      await _http(
        Uri.https(
          'api.themoviedb.org',
          '/3/${tv ? 'tv' : 'movie'}/$id/videos',
          {'api_key': key, 'include_video_language': 'pt,en,null'},
        ),
      ),
    );
    final list = videos is Map ? videos['results'] : null;
    if (list is! List) return null;
    final youtube = [
      for (final v in list)
        if (v is Map && v['site'] == 'YouTube' && '${v['key']}'.isNotEmpty) v,
    ];
    if (youtube.isEmpty) return null;
    int score(Map v) =>
        (v['type'] == 'Trailer'
            ? 4
            : v['type'] == 'Teaser'
            ? 2
            : 0) +
        (v['official'] == true ? 1 : 0) +
        ('${v['iso_639_1']}' == 'pt' ? 2 : 0);
    youtube.sort((a, b) => score(b).compareTo(score(a)));
    return Uri.https('www.youtube.com', '/watch', {
      'v': '${youtube.first['key']}',
    });
  }

  Future<Uri?> _fromYoutube(XtreamItem item) async {
    final year = item.year > 0 ? ' ${item.year}' : '';
    final data = jsonDecode(
      await _http(
        Uri.https('www.googleapis.com', '/youtube/v3/search', {
          'part': 'snippet',
          'type': 'video',
          'videoEmbeddable': 'true',
          'maxResults': '1',
          'q': '${trailerSearchName(item.name)}$year trailer',
          'key': youtubeKey.trim(),
        }),
      ),
    );
    final items = data is Map ? data['items'] : null;
    if (items is! List || items.isEmpty) return null;
    final id = ((items.first as Map)['id'] as Map?)?['videoId'];
    return id == null
        ? null
        : Uri.https('www.youtube.com', '/watch', {'v': '$id'});
  }
}

final trailerFinder = TrailerFinder();
