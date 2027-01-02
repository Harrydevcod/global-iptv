import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'subtitle_file.dart';
import '../l10n/strings.dart';

/// Resposta HTTP simples (os testes trocam o cliente por um falso).
class SubtitleHttpReply {
  const SubtitleHttpReply(this.status, this.bytes);
  final int status;
  final Uint8List bytes;
  dynamic get json => jsonDecode(utf8.decode(bytes));
}

typedef SubtitleHttp =
    Future<SubtitleHttpReply> Function(
      String method,
      Uri url, {
      Map<String, String> headers,
      Object? body,
    });

const _agent = 'GlobalIPTV v0.1';

/// Cliente HTTP por defeito (dart:io), com limite de tempo e de tamanho.
Future<SubtitleHttpReply> defaultSubtitleHttp(
  String method,
  Uri url, {
  Map<String, String> headers = const {},
  Object? body,
  Duration timeout = const Duration(seconds: 25),
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final request = await client.openUrl(method, url);
    request.headers.set(HttpHeaders.userAgentHeader, _agent);
    headers.forEach(request.headers.set);
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(body)));
    }
    // O limite vale para o pedido inteiro (cabeçalhos e corpo): uma ligação
    // parada a meio do corpo deixava a tradução presa para sempre.
    final deadline = DateTime.now().add(timeout);
    final response = await request.close().timeout(timeout);
    final out = BytesBuilder(copy: false);
    final left = deadline.difference(DateTime.now());
    await for (final chunk in response.timeout(
      left > Duration.zero ? left : const Duration(milliseconds: 1),
    )) {
      out.add(chunk);
      if (out.length > 8 * 1024 * 1024) {
        throw const SubtitleProviderException('Resposta demasiado grande.');
      }
    }
    return SubtitleHttpReply(response.statusCode, out.takeBytes());
  } on SocketException {
    throw SubtitleProviderException(tr('Sem ligação ao serviço.'));
  } on TimeoutException {
    throw SubtitleTimeoutException(tr('O serviço demorou a responder.'));
  } finally {
    client.close(force: true);
  }
}

/// O serviço não respondeu a tempo (a tradução tenta de novo com menos
/// linhas de cada vez).
class SubtitleTimeoutException extends SubtitleProviderException {
  const SubtitleTimeoutException(super.message);
}

class SubtitleProviderException implements Exception {
  const SubtitleProviderException(this.message);

  /// Texto para o ecrã: só as mensagens próprias; outros erros podem trazer
  /// o endereço do pedido ou a chave do serviço.
  static String describe(Object error) => error is SubtitleProviderException
      ? error.message
      : tr('Erro inesperado. Tente de novo dentro de alguns minutos.');
  final String message;
  @override
  String toString() => message;
}

/// O que procurar: título limpo, e temporada/episódio nas séries.
class SubtitleQuery {
  const SubtitleQuery({
    required this.title,
    this.year,
    this.season,
    this.episode,
    this.languages = const ['pt-pt', 'pt-br', 'en'],
    this.movieHash,
  });
  final String title;
  final int? year, season, episode;

  /// Hash do vídeo (como o VLsub): encontra legendas feitas para esta
  /// versão exata, já sincronizadas.
  final String? movieHash;

  /// Códigos ISO (pt-pt, pt-br, en, es, fr…).
  final List<String> languages;

  /// Etiquetas de idioma/país que as listas IPTV põem no nome
  /// ("EN - Gladiador", "PT-BR | Casa", "Filme - VOSTFR").
  static const languageTags = {
    'en',
    'eng',
    'pt',
    'por',
    'br',
    'ptbr',
    'pt-br',
    'pt-pt',
    'es',
    'esp',
    'spa',
    'lat',
    'latam',
    'fr',
    'fra',
    'fre',
    'it',
    'ita',
    'de',
    'ger',
    'deu',
    'nl',
    'ar',
    'arab',
    'tr',
    'ru',
    'pl',
    'ro',
    'hi',
    'in',
    'us',
    'uk',
    'gb',
    'ca',
    'cv',
    'ao',
    'mz',
    'al',
    'gr',
    'se',
    'no',
    'dk',
    'fi',
    'vo',
    'vos',
    'vost',
    'vostfr',
    'vf',
    'vff',
    'sub',
    'subs',
    'dub',
    'dual',
    'multi',
    'multisub',
    'leg',
    'dub-pt',
    'top',
    'vod',
    'tv',
    '4k',
    'uhd',
    'fhd',
    'hd',
    'sd',
  };

  static const _looseTags = {
    'ita',
    'nl',
    'ar',
    'tr',
    'ru',
    'pl',
    'ro',
    'hi',
    'us',
    'uk',
    'latam',
    'en',
    'eng',
    'pt',
    'br',
    'pt-br',
    'pt-pt',
    'es',
    'esp',
    'fr',
    'it',
    'de',
    'lat',
    'vostfr',
    'vost',
    'vos',
    'multi',
    'dual',
    'sub',
    'dub',
    'leg',
  };

  /// Siglas que também são palavras de títulos ("It", "Up", "Us").
  static const _wordTags = {'it', 'up', 'us', 'no', 'in', 'top', 'tv'};

  /// Tira as etiquetas de idioma do início e do fim do nome, quando vêm
  /// separadas por | : - – » ▎ • (não mexe em títulos como "It (2017)").
  static String stripLanguageTags(String raw) {
    final sep = r'\s*[|:\-–—»▎•/]+\s*';
    final tag = r'[A-Za-z]{2,7}(?:[-_][A-Za-z]{2,3})?|4K';
    final lead = RegExp('^\\s*\\|?\\s*($tag)$sep');
    final trail = RegExp('$sep($tag)\\s*\$');
    var text = raw;
    for (var i = 0; i < 4; i++) {
      final m = lead.firstMatch(text);
      if (m == null || !languageTags.contains(m.group(1)!.toLowerCase())) {
        break;
      }
      // "IT: Capítulo Dois": sigla que também é palavra, seguida de dois
      // pontos, faz parte do título.
      if (_wordTags.contains(m.group(1)!.toLowerCase()) &&
          m.group(0)!.trim().endsWith(':')) {
        break;
      }
      text = text.substring(m.end);
    }
    for (var i = 0; i < 4; i++) {
      final m = trail.firstMatch(text);
      if (m == null || !languageTags.contains(m.group(1)!.toLowerCase())) {
        break;
      }
      text = text.substring(0, m.start);
    }
    // Etiquetas soltas em maiúsculas no meio/fim ("Gladiador EN 1080p").
    text = text.replaceAllMapped(
      RegExp(
        r'(?<=^|\s)([A-Z]{2,3}(?:-[A-Z]{2})?|VOSTFR|MULTI|DUAL|LATAM)(?=\s|$)',
      ),
      (m) => _looseTags.contains(m.group(1)!.toLowerCase()) ? ' ' : m.group(0)!,
    );
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.isEmpty ? raw : text;
  }

  /// "Casa de Papel S02E05 (2017) [PT] 1080p" → título, ano, temporada e
  /// episódio.
  factory SubtitleQuery.fromTitle(
    String raw, {
    List<String> languages = const ['pt-pt', 'pt-br', 'en'],
    bool keepTags = false,
  }) {
    var text = keepTags ? raw : stripLanguageTags(raw);
    int? season, episode, year;
    final se = RegExp(
      r'\bS(\d{1,2})\s*E(\d{1,3})\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (se != null) {
      season = int.parse(se.group(1)!);
      episode = int.parse(se.group(2)!);
      text = text.substring(0, se.start);
    }
    final y = RegExp(r'[\(\[]?\b(19\d\d|20\d\d)\b[\)\]]?').firstMatch(text);
    if (y != null) {
      year = int.parse(y.group(1)!);
      text = text.replaceRange(y.start, y.end, ' ');
    }
    text = text
        .replaceAll(RegExp(r'\|[^|]*\|'), ' ') // |PT| no início
        .replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)'), ' ')
        .replaceAll(
          RegExp(
            r'\b(4k|2160p|1080p|720p|480p|hd|fhd|uhd|hdr|x264|x265|hevc|'
            r'web-?dl|bluray|dublado|legendado|multi)\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'[._\-:]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return SubtitleQuery(
      title: text.isEmpty ? raw.trim() : text,
      year: year,
      season: season,
      episode: episode,
      languages: languages,
    );
  }
}

/// Uma legenda encontrada num fornecedor.
class SubtitleResult {
  const SubtitleResult({
    required this.provider,
    required this.name,
    required this.language,
    required this.handle,
    this.downloads = 0,
    this.exactMatch = false,
  });

  /// Feita para esta versão do vídeo (hash igual): já vem sincronizada.
  final bool exactMatch;
  final SubtitleProvider provider;
  final String name;
  final String language;

  /// Identificador do fornecedor (file_id, caminho do zip…).
  final String handle;
  final int downloads;
}

/// "Plugin" de legendas: cada fornecedor sabe procurar e descarregar.
abstract class SubtitleProvider {
  String get id;
  String get name;

  /// Onde o cliente obtém a chave gratuita.
  String get keyHelp;
  bool get configured;
  Future<List<SubtitleResult>> search(SubtitleQuery query);
  Future<SubtitleDocument> download(SubtitleResult result);
}

/// Escolhe o ficheiro de legenda dentro de um .zip (o maior .srt/.vtt).
SubtitleDocument subtitleFromArchive(Uint8List bytes, String label) {
  final isZip = bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4b;
  if (!isZip) {
    return SubtitleDocument(
      cues: parseSubtitles(decodeSubtitleBytes(bytes)),
      label: label,
    );
  }
  final archive = ZipDecoder().decodeBytes(bytes);
  ArchiveFile? best;
  for (final file in archive.files) {
    final name = file.name.toLowerCase();
    if (!file.isFile || !(name.endsWith('.srt') || name.endsWith('.vtt'))) {
      continue;
    }
    if (best == null || file.size > best.size) best = file;
  }
  if (best == null) {
    throw SubtitleProviderException(tr('O pacote não traz legendas .srt.'));
  }
  final content = best.readBytes() ?? Uint8List(0);
  return SubtitleDocument(
    cues: parseSubtitles(decodeSubtitleBytes(content)),
    label: best.name.split('/').last,
  );
}

/// OpenSubtitles.com (API REST v1). Chave gratuita em
/// opensubtitles.com → Consumers; sem conta: 5 descargas por dia.
class OpenSubtitlesProvider extends SubtitleProvider {
  OpenSubtitlesProvider({required this.apiKey, SubtitleHttp? http})
    : _http = http ?? defaultSubtitleHttp;
  final String apiKey;
  final SubtitleHttp _http;
  static final base = Uri.parse('https://api.opensubtitles.com/api/v1/');

  @override
  String get id => 'opensubtitles';
  @override
  String get name => 'OpenSubtitles';
  @override
  String get keyHelp =>
      'Crie uma conta grátis em opensubtitles.com e gere a chave em '
      '"API consumers".';
  @override
  bool get configured => apiKey.trim().isNotEmpty;

  Map<String, String> get _headers => {
    'Api-Key': apiKey.trim(),
    'Accept': 'application/json',
  };

  void _check(SubtitleHttpReply reply) {
    if (reply.status == 401 || reply.status == 403) {
      throw SubtitleProviderException(
        tr('OpenSubtitles recusou a chave. Confirme-a nas definições.'),
      );
    }
    if (reply.status == 406 || reply.status == 429) {
      throw SubtitleProviderException(
        tr('Limite diário do OpenSubtitles atingido. Tente amanhã.'),
      );
    }
    if (reply.status != 200) {
      throw SubtitleProviderException(
        'OpenSubtitles respondeu ${reply.status}.',
      );
    }
  }

  @override
  Future<List<SubtitleResult>> search(SubtitleQuery query) async {
    final params = <String, String>{
      'query': query.title.toLowerCase(),
      'languages': (query.languages.toList()..sort()).join(','),
      if (query.year != null && query.season == null) 'year': '${query.year}',
      if (query.season != null) 'season_number': '${query.season}',
      if (query.episode != null) 'episode_number': '${query.episode}',
      if (query.movieHash != null) 'moviehash': query.movieHash!,
    };
    final keys = params.keys.toList()..sort();
    final url = base
        .resolve('subtitles')
        .replace(queryParameters: {for (final k in keys) k: params[k]!});
    final reply = await _http('GET', url, headers: _headers);
    _check(reply);
    final data = reply.json;
    final rows = data is Map && data['data'] is List
        ? data['data'] as List
        : const [];
    final results = <SubtitleResult>[];
    for (final row in rows.whereType<Map>()) {
      final a = row['attributes'];
      if (a is! Map || a['files'] is! List) continue;
      final files = (a['files'] as List).whereType<Map>();
      if (files.isEmpty) continue;
      final file = files.first;
      final release = '${a['release'] ?? ''}'.trim();
      results.add(
        SubtitleResult(
          provider: this,
          name: release.isNotEmpty ? release : '${file['file_name'] ?? ''}',
          language: '${a['language'] ?? ''}',
          handle: '${file['file_id']}',
          downloads: a['download_count'] is int ? a['download_count'] : 0,
          exactMatch: a['moviehash_match'] == true,
        ),
      );
    }
    return results;
  }

  @override
  Future<SubtitleDocument> download(SubtitleResult result) async {
    final fileId = int.tryParse(result.handle);
    if (fileId == null) {
      throw SubtitleProviderException(tr('Legenda inválida.'));
    }
    final reply = await _http(
      'POST',
      base.resolve('download'),
      headers: _headers,
      body: {'file_id': fileId},
    );
    _check(reply);
    final data = reply.json;
    final link = data is Map ? Uri.tryParse('${data['link'] ?? ''}') : null;
    if (link == null || link.scheme != 'https') {
      throw SubtitleProviderException(tr('OpenSubtitles sem ligação.'));
    }
    final file = await _http('GET', link);
    if (file.status != 200) {
      throw SubtitleProviderException('Descarga falhou (${file.status}).');
    }
    final doc = subtitleFromArchive(file.bytes, result.name);
    return SubtitleDocument(
      cues: doc.cues,
      label: '${result.name} (${result.language})',
      language: result.language,
    );
  }
}

/// SubDL.com. Chave gratuita em subdl.com → painel → API.
class SubDlProvider extends SubtitleProvider {
  SubDlProvider({required this.apiKey, SubtitleHttp? http})
    : _http = http ?? defaultSubtitleHttp;
  final String apiKey;
  final SubtitleHttp _http;

  @override
  String get id => 'subdl';
  @override
  String get name => 'SubDL';
  @override
  String get keyHelp =>
      'Crie uma conta grátis em subdl.com e copie a chave da API no painel.';
  @override
  bool get configured => apiKey.trim().isNotEmpty;

  /// Códigos ISO → códigos do SubDL.
  static String code(String iso) => switch (iso.toLowerCase()) {
    'pt-br' => 'BR_PT',
    'pt-pt' || 'pt' => 'PT',
    final other => other.split('-').first.toUpperCase(),
  };

  @override
  Future<List<SubtitleResult>> search(SubtitleQuery query) async {
    final url = Uri.https('api.subdl.com', '/api/v1/subtitles', {
      'api_key': apiKey.trim(),
      'film_name': query.title,
      'type': query.season != null ? 'tv' : 'movie',
      if (query.year != null && query.season == null) 'year': '${query.year}',
      if (query.season != null) 'season_number': '${query.season}',
      if (query.episode != null) 'episode_number': '${query.episode}',
      'languages': {for (final l in query.languages) code(l)}.join(','),
      'subs_per_page': '30',
    });
    final reply = await _http('GET', url);
    if (reply.status != 200) {
      throw SubtitleProviderException('SubDL respondeu ${reply.status}.');
    }
    final data = reply.json;
    if (data is! Map || data['status'] != true) {
      final error = data is Map ? '${data['error'] ?? ''}' : '';
      if (error.toLowerCase().contains('api')) {
        throw SubtitleProviderException(
          tr('SubDL recusou a chave. Confirme-a nas definições.'),
        );
      }
      return const [];
    }
    final rows = data['subtitles'] is List
        ? data['subtitles'] as List
        : const [];
    return [
      for (final row in rows.whereType<Map>())
        if ('${row['url'] ?? ''}'.startsWith('/'))
          SubtitleResult(
            provider: this,
            name: '${row['release_name'] ?? row['name'] ?? ''}',
            language: '${row['lang'] ?? row['language'] ?? ''}',
            handle: '${row['url']}',
          ),
    ];
  }

  /// Endereço de descarga a partir do campo "url" da pesquisa (caminho
  /// relativo "/subtitle/123-456.zip" ou endereço completo).
  static Uri downloadUrl(String handle) {
    final full = Uri.tryParse(handle);
    if (full != null && full.hasScheme && full.host.isNotEmpty) return full;
    final path = handle.startsWith('/') ? handle : '/$handle';
    return Uri.parse('https://dl.subdl.com$path');
  }

  @override
  Future<SubtitleDocument> download(SubtitleResult result) async {
    final url = downloadUrl(result.handle);
    // Sem chave primeiro (descarga anónima); se o servidor recusar, de novo
    // com a chave (contas que a exigem).
    var file = await _http('GET', url);
    if (file.status != 200 && configured) {
      file = await _http(
        'GET',
        url.replace(queryParameters: {'api_key': apiKey.trim()}),
        headers: {'x-api-key': apiKey.trim()},
      );
    }
    if (file.status != 200) {
      final head = file.bytes.length > 300
          ? file.bytes.sublist(0, 300)
          : file.bytes;
      final text = utf8.decode(head, allowMalformed: true);
      final blocked =
          file.status == 403 ||
          text.contains('cf-') ||
          text.toLowerCase().contains('cloudflare');
      throw SubtitleProviderException(
        blocked
            ? tr(
                'O SubDL bloqueou a descarga (proteção do site). Tente o OpenSubtitles ou de novo mais tarde.',
              )
            : tr('O SubDL não tem este ficheiro ({0}, {1}).', [
                file.status,
                url.path,
              ]),
      );
    }
    final doc = subtitleFromArchive(file.bytes, result.name);
    return SubtitleDocument(
      cues: doc.cues,
      label: '${result.name} (${result.language})',
      language: result.language,
    );
  }
}
