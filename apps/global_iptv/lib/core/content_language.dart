import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../subtitles/subtitle_providers.dart';
import '../subtitles/subtitle_settings.dart';
import '../subtitles/subtitle_translate.dart';
import 'trailer_finder.dart';
import 'xtream.dart';

/// Línguas para títulos, descrições e géneros de filmes e séries.
/// Código vazio = como vem do fornecedor.
const contentLanguages = <String, String>{
  'pt-PT': 'Português',
  'pt-BR': 'Português (Brasil)',
  'en-US': 'English',
  'fr-FR': 'Français',
  'es-ES': 'Español',
  '': 'Original (como vem do fornecedor)',
};

/// Nome da língua para pedir à IA ("português de Portugal", …).
String _aiTarget(String code) => switch (code) {
  'pt-PT' => 'português de Portugal',
  'pt-BR' => 'português do Brasil',
  'en-US' => 'English',
  'fr-FR' => 'français',
  'es-ES' => 'español',
  _ => code,
};

/// Põe títulos e descrições na língua escolhida em Definições:
/// 1.º TMDB (chave grátis do utilizador, a mesma dos trailers): título,
/// descrição e géneros oficiais nessa língua;
/// 2.º sem TMDB (ou sem descrição nessa língua): traduz a descrição com a
/// IA das legendas (Gemini/Groq, chave do utilizador).
/// Sem chaves fica como vem do fornecedor.
class ContentLanguage {
  ContentLanguage({
    FlutterSecureStorage? storage,
    TrailerHttp? http,
    SubtitleHttp? aiHttp,
    TrailerFinder? keys,
    SubtitleSettings? ai,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _http = http,
       _aiHttp = aiHttp ?? defaultSubtitleHttp,
       _keys = keys,
       _ai = ai;

  static const _key = 'global_iptv_content_lang_v1';
  final FlutterSecureStorage _storage;
  final TrailerHttp? _http;
  final SubtitleHttp _aiHttp;
  final TrailerFinder? _keys;
  final SubtitleSettings? _ai;
  Future<void>? _loading;
  final _cache = <String, Future<VodInfo>>{};

  /// Língua escolhida (pt-PT por defeito).
  String code = 'pt-PT';

  String get label => contentLanguages[code] ?? code;

  Future<void> load() => _loading ??= () async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw != null && contentLanguages.containsKey(raw)) code = raw;
    } catch (_) {}
  }();

  Future<void> setCode(String value) async {
    code = value;
    _cache.clear();
    try {
      await _storage.write(key: _key, value: value);
    } catch (_) {}
  }

  TrailerFinder get _trailerKeys => _keys ?? trailerFinder;
  SubtitleSettings get _aiKeys => _ai ?? subtitleSettings;

  /// Junta [load] a outra função de detalhes (ex.: client.vodInfo).
  Future<VodInfo> Function(XtreamItem) wrap(
    Future<VodInfo> Function(XtreamItem) base,
  ) =>
      (item) => localize(item, base);

  Future<VodInfo> localize(
    XtreamItem item,
    Future<VodInfo> Function(XtreamItem) base,
  ) {
    final key = '$code|${item.kind.name}|${item.id}';
    return _cache[key] ??= _localize(item, base).catchError((Object _) {
      _cache.remove(key);
      return base(item);
    });
  }

  Future<VodInfo> _localize(
    XtreamItem item,
    Future<VodInfo> Function(XtreamItem) base,
  ) async {
    final info = await base(item);
    // As preferências e chaves são lidas no arranque (main); aqui não se
    // espera por elas (nos testes, esperar por globais encrava).
    final target = code;
    if (target.isEmpty) return info;
    String? title, plot, genre;
    final tmdb = _trailerKeys.tmdbKey.trim();
    if (tmdb.isNotEmpty) {
      try {
        final found = await _fromTmdb(item, info, tmdb, target);
        if (found != null) (title, plot, genre) = found;
      } catch (_) {}
    }
    if ((plot == null || plot.isEmpty) && info.plot.isNotEmpty) {
      plot = await _translate(info.plot, target);
    }
    return info.localized(
      title: title,
      plot: plot != null && plot.isNotEmpty ? plot : null,
      genre: genre != null && genre.isNotEmpty ? genre : null,
    );
  }

  Future<String> _get(Uri url) => (_http ?? _trailerKeys.http)(url);

  Future<(String, String, String)?> _fromTmdb(
    XtreamItem item,
    VodInfo info,
    String key,
    String language,
  ) async {
    final tv = item.kind == XtreamKind.series;
    final kind = tv ? 'tv' : 'movie';
    var id = info.tmdbId;
    if (int.tryParse(id) == null) {
      final year = item.year > 0 ? item.year : int.tryParse(info.year) ?? 0;
      final search = jsonDecode(
        await _get(
          Uri.https('api.themoviedb.org', '/3/search/$kind', {
            'api_key': key,
            'query': trailerSearchName(item.name),
            'language': language,
            if (year > 0) (tv ? 'first_air_date_year' : 'year'): '$year',
          }),
        ),
      );
      final results = search is Map ? search['results'] : null;
      if (results is! List || results.isEmpty) return null;
      id = '${(results.first as Map)['id']}';
    }
    final data = jsonDecode(
      await _get(
        Uri.https('api.themoviedb.org', '/3/$kind/$id', {
          'api_key': key,
          'language': language,
        }),
      ),
    );
    if (data is! Map) return null;
    final genres = data['genres'];
    return (
      '${data[tv ? 'name' : 'title'] ?? ''}'.trim(),
      '${data['overview'] ?? ''}'.trim(),
      genres is List
          ? [
              for (final g in genres)
                if (g is Map && '${g['name'] ?? ''}'.isNotEmpty) '${g['name']}',
            ].join(', ')
          : '',
    );
  }

  /// Traduz a descrição com a IA (null se não houver chave ou falhar).
  Future<String?> _translate(String text, String target) async {
    final apiKey = _aiKeys.aiKey.trim();
    if (apiKey.isEmpty) return null;
    final engine = AiEngine.byId(_aiKeys.aiProvider);
    try {
      final reply = await _aiHttp(
        'POST',
        engine.endpoint,
        headers: {'Authorization': 'Bearer $apiKey'},
        body: {
          'model': engine.model,
          'temperature': 0.2,
          'messages': [
            {
              'role': 'system',
              'content':
                  'Traduz cada elemento do array JSON para ${_aiTarget(target)}. '
                  'Se já estiver nessa língua, devolve-o igual. Responde só '
                  'com um array JSON com 1 texto.',
            },
            {
              'role': 'user',
              'content': jsonEncode([text]),
            },
          ],
        },
      );
      if (reply.status != 200) return null;
      final content =
          (((reply.json as Map)['choices'] as List).first as Map)['message']
              as Map;
      return parseTranslatedBatch('${content['content']}', 1)?.single;
    } catch (_) {
      return null;
    }
  }
}

final contentLanguage = ContentLanguage();
