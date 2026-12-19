import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'content_language.dart';
import 'local_media.dart';
import 'trailer_finder.dart';

/// O que o TMDB devolveu para um título do conteúdo local.
class TmdbInfo {
  const TmdbInfo({
    this.id,
    this.poster,
    this.backdrop,
    this.overview,
    this.rating,
    this.year,
    this.genres = const [],
  });

  /// null = procurado e não encontrado (não volta a perguntar).
  final int? id;
  final String? poster, backdrop, overview;
  final double? rating;
  final int? year;
  final List<int> genres;

  bool get found => id != null;

  Map<String, Object?> toJson() => {
    if (id != null) 'id': id,
    if (poster != null) 'poster': poster,
    if (backdrop != null) 'backdrop': backdrop,
    if (overview != null) 'overview': overview,
    if (rating != null) 'rating': rating,
    if (year != null) 'year': year,
    if (genres.isNotEmpty) 'genres': genres,
  };

  static TmdbInfo fromJson(Map data) => TmdbInfo(
    id: data['id'] is int ? data['id'] as int : null,
    poster: data['poster'] as String?,
    backdrop: data['backdrop'] as String?,
    overview: data['overview'] as String?,
    rating: (data['rating'] as num?)?.toDouble(),
    year: data['year'] is int ? data['year'] as int : null,
    genres: [
      for (final g in (data['genres'] as List? ?? const []))
        if (g is int) g,
    ],
  );
}

/// Capas, sinopses e géneros do TMDB para o conteúdo local, com a chave
/// do utilizador (Definições > Trailers). Guarda o que encontrou no
/// aparelho; os títulos adultos nunca são enviados.
class LocalMetadata {
  LocalMetadata({
    Future<Directory> Function()? directory,
    TrailerHttp? http,
    String Function()? apiKey,
    String Function()? language,
  }) : _directory = directory ?? getApplicationSupportDirectory,
       _http = http,
       _apiKey = apiKey ?? (() => trailerFinder.tmdbKey.trim()),
       _language = language ?? (() => contentLanguage.code);

  final Future<Directory> Function() _directory;
  final TrailerHttp? _http;
  final String Function() _apiKey, _language;
  final _cache = <String, TmdbInfo>{};
  Future<void>? _loading;
  bool _busy = false;

  bool get hasKey => _apiKey().isNotEmpty;

  static String imageUrl(String path, {String size = 'w342'}) =>
      'https://image.tmdb.org/t/p/$size$path';

  String _cacheKey(LocalTitle t) =>
      '${_language()}|${t.isShow ? 'tv' : 'movie'}|${t.key}';

  Future<File> _file() async => File(
    '${(await _directory()).path}${Platform.pathSeparator}local_metadata.json',
  );

  Future<void> load() => _loading ??= () async {
    try {
      final f = await _file();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString());
        if (data is Map) {
          for (final e in data.entries) {
            if (e.value is Map) {
              _cache[e.key as String] = TmdbInfo.fromJson(e.value as Map);
            }
          }
        }
      }
    } catch (_) {}
  }();

  Future<void> _save() async {
    try {
      final f = await _file();
      await f.parent.create(recursive: true);
      await f.writeAsString(
        jsonEncode({for (final e in _cache.entries) e.key: e.value.toJson()}),
      );
    } catch (_) {}
  }

  /// Só filmes, séries e documentários; nunca adultos.
  static bool eligible(LocalTitle t) =>
      !t.adult &&
      (t.category == LocalCategory.film ||
          t.category == LocalCategory.series ||
          t.category == LocalCategory.documentary);

  /// Junta ao catálogo o que já está guardado (capas, géneros, tipo).
  void apply(LocalCatalog catalog) {
    for (final t in catalog.titles) {
      if (!eligible(t)) continue;
      final info = _cache[_cacheKey(t)];
      if (info == null) continue;
      if (!info.found) {
        t.tmdbMissing = true;
        continue;
      }
      applyInfo(t, info);
    }
  }

  /// Aplica um resultado a um título. Documentário quando o TMDB diz
  /// (género 99), a não ser que o utilizador o tenha arrumado à mão.
  static void applyInfo(LocalTitle t, TmdbInfo info) {
    if (info.poster != null && t.poster == null) {
      t.poster = imageUrl(info.poster!);
    }
    if (info.backdrop != null) {
      t.backdrop = imageUrl(info.backdrop!, size: 'w780');
    }
    t.overview ??= info.overview;
    t.rating ??= info.rating;
    t.year ??= info.year;
    t.genres.addAll(info.genres.map((g) => tmdbGenres[g]).nonNulls);
    final doc = info.genres.contains(99);
    if (doc && t.category != LocalCategory.documentary) {
      t.category = LocalCategory.documentary;
    } else if (!doc &&
        info.genres.isNotEmpty &&
        t.category == LocalCategory.documentary &&
        !t.documentaryByFolder) {
      t.category = t.isShow ? LocalCategory.series : LocalCategory.film;
    }
  }

  /// Procura no TMDB os títulos ainda sem resposta (um de cada vez).
  /// [onFound] é chamado de vez em quando para a lista se atualizar.
  Future<int> fetchMissing(
    LocalCatalog catalog, {
    void Function()? onFound,
    int limit = 400,
  }) async {
    await load();
    final key = _apiKey();
    if (key.isEmpty || _busy) return 0;
    _busy = true;
    var found = 0, asked = 0;
    try {
      for (final t in [...catalog.titles]) {
        if (!eligible(t) || _cache.containsKey(_cacheKey(t))) continue;
        if (asked++ >= limit) break;
        final info = await _search(t, key);
        if (info == null) continue; // Erro de rede: tenta noutra altura.
        _cache[_cacheKey(t)] = info;
        if (info.found) {
          found++;
          if (found % 8 == 0) {
            await _save();
            onFound?.call();
          }
        }
      }
    } finally {
      _busy = false;
      await _save();
      if (found > 0) onFound?.call();
    }
    return found;
  }

  /// Resultados para o utilizador escolher (filmes e séries).
  Future<List<(TmdbInfo, String, bool)>> candidates(
    String query, {
    int? year,
  }) async {
    final key = _apiKey();
    if (key.isEmpty || query.trim().isEmpty) return const [];
    final http = _http ?? trailerFinder.http;
    final body = jsonDecode(
      await http(
        Uri.https('api.themoviedb.org', '/3/search/multi', {
          'api_key': key,
          'query': query.trim(),
          'language': _language(),
          'include_adult': 'false',
        }),
      ),
    );
    final results = body is Map ? body['results'] as List? : null;
    final out = <(TmdbInfo, String, bool)>[];
    for (final r in results ?? const []) {
      if (r is! Map) continue;
      final type = r['media_type'];
      if (type != 'movie' && type != 'tv') continue;
      final tv = type == 'tv';
      out.add((_infoOf(r, tv: tv), '${r[tv ? 'name' : 'title'] ?? ''}', tv));
    }
    // O ano do nome primeiro (ordem estável: o resto como o TMDB deu).
    bool far((TmdbInfo, String, bool) c) =>
        year != null && c.$1.year != null && (c.$1.year! - year).abs() > 1;
    final near = [
      for (final c in out)
        if (!far(c)) c,
    ];
    out
      ..removeWhere((c) => !far(c))
      ..insertAll(0, near);
    return out.take(8).toList();
  }

  /// Guarda a escolha do utilizador para este título (vale mais do que a
  /// procura automática).
  Future<void> choose(LocalTitle t, TmdbInfo info) async {
    await load();
    _cache[_cacheKey(t)] = info;
    await _save();
  }

  static TmdbInfo _infoOf(Map r, {required bool tv}) {
    final date = '${r[tv ? 'first_air_date' : 'release_date'] ?? ''}';
    return TmdbInfo(
      id: r['id'] as int?,
      poster: r['poster_path'] as String?,
      backdrop: r['backdrop_path'] as String?,
      overview: '${r['overview'] ?? ''}'.trim().isEmpty
          ? null
          : '${r['overview']}'.trim(),
      rating: (r['vote_average'] as num?)?.toDouble(),
      year: date.length >= 4 ? int.tryParse(date.substring(0, 4)) : null,
      genres: [
        for (final g in (r['genre_ids'] as List? ?? const []))
          if (g is int) g,
      ],
    );
  }

  Future<TmdbInfo?> _search(LocalTitle t, String key) async {
    final http = _http ?? trailerFinder.http;
    final tv = t.isShow;
    Future<List?> query({bool withYear = true}) async {
      final body = jsonDecode(
        await http(
          Uri.https('api.themoviedb.org', '/3/search/${tv ? 'tv' : 'movie'}', {
            'api_key': key,
            'query': t.title,
            'language': _language(),
            'include_adult': 'false',
            if (withYear && t.year != null)
              (tv ? 'first_air_date_year' : 'year'): '${t.year}',
          }),
        ),
      );
      return body is Map ? body['results'] as List? : null;
    }

    try {
      var results = await query();
      if ((results == null || results.isEmpty) && t.year != null) {
        results = await query(withYear: false);
      }
      if (results == null || results.isEmpty || results.first is! Map) {
        return const TmdbInfo();
      }
      return _infoOf(results.first as Map, tv: tv);
    } catch (_) {
      return null;
    }
  }
}

final localMetadata = LocalMetadata();
