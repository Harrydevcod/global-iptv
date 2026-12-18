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
    _episodeCache.clear();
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
  Future<String?> _translate(String text, String target) async =>
      (await _translateAll([text], target))?.single;

  /// Traduz vários textos num só pedido à IA (null sem chave ou se falhar).
  Future<List<String>?> _translateAll(List<String> texts, String target) async {
    final apiKey = _aiKeys.aiKey.trim();
    if (apiKey.isEmpty || texts.isEmpty) return null;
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
                  'com um array JSON com ${texts.length} textos, pela mesma ordem.',
            },
            {'role': 'user', 'content': jsonEncode(texts)},
          ],
        },
      );
      if (reply.status != 200) return null;
      final content =
          (((reply.json as Map)['choices'] as List).first as Map)['message']
              as Map;
      return parseTranslatedBatch('${content['content']}', texts.length);
    } catch (_) {
      return null;
    }
  }

  final _episodeCache = <String, Future<Map<String, EpisodeText>>>{};

  /// Títulos e sinopses dos episódios de uma temporada na língua escolhida
  /// (por id do episódio). TMDB dá os oficiais; sem TMDB, a IA traduz as
  /// sinopses do painel. Vazio sem chaves ou em "Original".
  Future<Map<String, EpisodeText>> episodeTexts(
    XtreamItem series,
    String season,
    List<XtreamItem> episodes, {
    Future<VodInfo> Function(XtreamItem)? seriesInfo,
  }) {
    final key = '$code|${series.id}|$season';
    return _episodeCache[key] ??=
        _episodeTexts(series, season, episodes, seriesInfo).catchError((
          Object _,
        ) {
          _episodeCache.remove(key);
          return <String, EpisodeText>{};
        });
  }

  Future<Map<String, EpisodeText>> _episodeTexts(
    XtreamItem series,
    String season,
    List<XtreamItem> episodes,
    Future<VodInfo> Function(XtreamItem)? seriesInfo,
  ) async {
    final target = code;
    final result = <String, EpisodeText>{};
    if (target.isEmpty || episodes.isEmpty) return result;
    final tmdb = _trailerKeys.tmdbKey.trim();
    final seasonNumber = int.tryParse(season);
    if (tmdb.isNotEmpty && seasonNumber != null) {
      try {
        var id = '';
        if (seriesInfo != null) {
          id = (await seriesInfo(series)).tmdbId;
        }
        if (int.tryParse(id) == null) {
          final search = jsonDecode(
            await _get(
              Uri.https('api.themoviedb.org', '/3/search/tv', {
                'api_key': tmdb,
                'query': trailerSearchName(series.name),
                'language': target,
              }),
            ),
          );
          final results = search is Map ? search['results'] : null;
          if (results is List && results.isNotEmpty) {
            id = '${(results.first as Map)['id']}';
          }
        }
        if (int.tryParse(id) != null) {
          final data = jsonDecode(
            await _get(
              Uri.https(
                'api.themoviedb.org',
                '/3/tv/$id/season/$seasonNumber',
                {'api_key': tmdb, 'language': target},
              ),
            ),
          );
          final list = data is Map ? data['episodes'] : null;
          if (list is List) {
            final byNumber = <int, Map>{
              for (final e in list.whereType<Map>())
                if (e['episode_number'] is num)
                  (e['episode_number'] as num).toInt(): e,
            };
            for (var i = 0; i < episodes.length; i++) {
              final episode = episodes[i];
              final number = episode.episode > 0 ? episode.episode : i + 1;
              final found = byNumber[number];
              if (found == null) continue;
              final title = '${found['name'] ?? ''}'.trim();
              final plot = '${found['overview'] ?? ''}'.trim();
              if (title.isEmpty && plot.isEmpty) continue;
              result[episode.id] = EpisodeText(title, plot);
            }
          }
        }
      } catch (_) {}
    }
    // Sinopses que o TMDB não deu: a IA traduz as do painel.
    final missing = [
      for (final e in episodes)
        if (e.plot.isNotEmpty && (result[e.id]?.plot ?? '').isEmpty) e,
    ];
    if (missing.isNotEmpty) {
      final translated = await _translateAll([
        for (final e in missing) e.plot,
      ], target);
      if (translated != null) {
        for (var i = 0; i < missing.length; i++) {
          final id = missing[i].id;
          result[id] = EpisodeText(result[id]?.title ?? '', translated[i]);
        }
      }
    }
    return result;
  }
}

/// Título e sinopse de um episódio na língua escolhida (vazios = usar os
/// do painel).
class EpisodeText {
  const EpisodeText(this.title, this.plot);

  final String title, plot;
}

final contentLanguage = ContentLanguage();
