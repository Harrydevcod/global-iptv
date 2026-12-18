import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'catalog_cache.dart';
import 'catchup.dart';
import 'epg.dart';
import 'vod_info.dart';
import '../l10n/strings.dart';

export 'category_info.dart' show countryForCategory;
export 'vod_info.dart';

enum XtreamKind { live, movie, series }

class XtreamItem {
  const XtreamItem({
    required this.id,
    required this.name,
    required this.kind,
    this.extension = '',
    this.categoryId = '',
    this.epgChannelId = '',
    this.archiveDays = 0,
    this.cover = '',
    this.rating = '',
    this.added = 0,
    this.year = 0,
    this.plot = '',
    this.episode = 0,
  });

  /// Episódios: sinopse do painel (vazia se não vier).
  final String plot;

  /// Episódios: n.º do episódio na temporada (0 se o painel não diz).
  final int episode;

  /// Quando entrou no catálogo (segundos Unix; 0 se o painel não diz).
  final int added;

  /// Ano de lançamento (campo do painel ou "(2023)" no nome; 0 = não se sabe).
  final int year;
  final String id;
  final String name;
  final XtreamKind kind;
  final String extension;
  final String categoryId;

  /// `channel id` do canal no guia XMLTV (vazio se o fornecedor não o der).
  final String epgChannelId;

  /// Dias de arquivo para "Ver de novo" (0 = o servidor não guarda).
  final int archiveDays;

  /// Capa (filmes: stream_icon; séries: cover) ou logótipo do canal.
  final String cover;

  /// Classificação do painel (ex.: "7.4"), vazia se não vier.
  final String rating;
}

final _yearField = RegExp(r'(?<!\d)((?:19|20)\d\d)(?!\d)');
final _yearInName = RegExp(
  r'(?:[\(\[]\s*((?:19|20)\d\d)\s*[\)\]])|(?:[-–|:]\s*((?:19|20)\d\d)\s*$)',
);

/// Ano de lançamento de um filme/série: campos `year`, `releaseDate`,
/// `release_date`, `releasedate` ou o ano no nome ("Título (2023)",
/// "Título - 2023"). 0 se não houver ou for estranho.
int releaseYearOf(Map<dynamic, dynamic> row, String name) {
  final now = DateTime.now().year + 1;
  int? valid(String? text) {
    if (text == null) return null;
    final m = _yearField.firstMatch(text);
    final y = m == null ? null : int.parse(m.group(1)!);
    return y != null && y >= 1900 && y <= now ? y : null;
  }

  for (final key in ['year', 'releaseDate', 'release_date', 'releasedate']) {
    final y = valid(row[key]?.toString());
    if (y != null) return y;
  }
  final m = _yearInName.firstMatch(name);
  if (m != null) {
    final y = int.parse(m.group(1) ?? m.group(2)!);
    if (y >= 1900 && y <= now) return y;
  }
  return 0;
}

class XtreamCategory {
  const XtreamCategory(this.id, this.name);
  final String id;
  final String name;
}

class XtreamException implements Exception {
  const XtreamException(this.message);
  final String message;
}

/// Estado da conta Xtream (`user_info`), mostrado em "Fonte ativa".
class AccountStatus {
  const AccountStatus({
    this.expiresAt,
    this.maxConnections,
    this.activeConnections,
    this.trial = false,
  });

  factory AccountStatus.fromJson(Map<dynamic, dynamic> info) {
    int? number(Object? v) => int.tryParse(v?.toString().trim() ?? '');
    final exp = number(info['exp_date']);
    return AccountStatus(
      expiresAt: exp == null || exp <= 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(exp * 1000),
      maxConnections: number(info['max_connections']),
      activeConnections: number(info['active_cons']),
      trial: info['is_trial']?.toString() == '1',
    );
  }

  final DateTime? expiresAt;
  final int? maxConnections, activeConnections;
  final bool trial;

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';

  /// Faltam menos de 7 dias para a conta terminar.
  bool expiresSoon(DateTime now) =>
      expiresAt != null &&
      expiresAt!.isAfter(now) &&
      expiresAt!.difference(now) < const Duration(days: 7);

  List<String> describe(DateTime now) => [
    if (expiresAt == null)
      tr('conta sem data de fim')
    else if (!expiresAt!.isAfter(now))
      tr('conta terminou a {0}', [_date(expiresAt!)])
    else
      tr('conta ativa até {0}', [_date(expiresAt!)]),
    if (maxConnections != null && maxConnections! > 0)
      tr('{0} de {1} {2} em uso', [
        activeConnections ?? 0,
        maxConnections,
        maxConnections == 1 ? tr('ligação') : tr('ligações'),
      ]),
    if (trial) tr('conta de teste'),
  ];
}

/// Tempos de um pedido ao servidor, separados por fase.
class RequestTiming {
  const RequestTiming({
    required this.action,
    required this.server,
    required this.transfer,
    required this.decode,
    required this.bytes,
  });

  /// Nome da ação Xtream (ex.: `get_live_streams`); nunca o URL.
  final String action;

  /// Desde o pedido até chegarem os cabeçalhos da resposta.
  final Duration server;

  /// Receção do corpo da resposta.
  final Duration transfer;

  /// Leitura do JSON.
  final Duration decode;
  final int bytes;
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
      throw XtreamException(
        tr('Introduza um endereço de servidor HTTP ou HTTPS válido.'),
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
  }) => _api(action, extra, _identity);

  static dynamic _identity(dynamic data) => data;

  /// Cópia local dos catálogos (null = sempre ao servidor).
  CatalogDiskCache? cache = defaultCatalogCache;

  /// Recebe a medição de cada pedido ao `player_api.php` (diagnóstico).
  /// Nunca inclui o endereço nem as credenciais.
  void Function(RequestTiming timing)? onTiming;

  final _refreshed = StreamController<String>.broadcast();
  final _refreshing = <String>{};
  final _savedAt = <String, DateTime>{};
  bool _closed = false;

  /// Bytes a chegar agora em pedidos em primeiro plano (indicador).
  final received = ValueNotifier<int>(0);

  /// Ação (ex.: `get_vod_streams`) cuja cópia local mudou depois de uma
  /// atualização em segundo plano: o ecrã deve pedir os dados de novo.
  Stream<String> get refreshed => _refreshed.stream;

  /// Quando a cópia usada por último para [kind] veio do servidor.
  DateTime? updatedAt(XtreamKind kind) => _savedAt[_listAction(kind)];

  static String _listAction(XtreamKind kind) => switch (kind) {
    XtreamKind.live => 'get_live_streams',
    XtreamKind.movie => 'get_vod_streams',
    XtreamKind.series => 'get_series',
  };

  Uri _apiUri(String? action, Map<String, String> extra) => _uri(
    ['player_api.php'],
    {'username': username, 'password': password, 'action': ?action, ...extra},
  );

  /// Pede uma ação ao servidor, ou à cópia local se [cached] e existir
  /// (atualizada em segundo plano quando tem mais de 15 minutos).
  Future<T> _api<T>(
    String? action,
    Map<String, String> extra,
    T Function(dynamic data) parse, {
    bool cached = false,
    bool refresh = false,
  }) async {
    final store = cached && action != null ? cache : null;
    final key = store == null
        ? null
        : CatalogDiskCache.keyFor(accountKey, action!, extra);
    if (store != null && key != null && !refresh) {
      final copy = await store.read(key);
      if (copy != null) {
        try {
          final value = await _parse(copy.bytes, parse);
          _savedAt[action!] = copy.savedAt;
          final age = DateTime.now().difference(copy.savedAt);
          if (age > CatalogDiskCache.fresh) {
            unawaited(_refresh(store, key, action, extra, copy.bytes));
          }
          return value;
        } on XtreamException {
          // Cópia estragada: segue para o servidor.
        }
      }
    }
    final watch = Stopwatch()..start();
    final (bytes, server) = await _downloadTimed(
      _apiUri(action, extra),
      progress: true,
    );
    final arrived = watch.elapsed;
    final value = await _parse(bytes, parse);
    onTiming?.call(
      RequestTiming(
        action: action ?? 'conta',
        server: server,
        transfer: arrived - server,
        decode: watch.elapsed - arrived,
        bytes: bytes.length,
      ),
    );
    if (store != null && key != null) {
      await store.write(key, bytes);
      _savedAt[action!] = DateTime.now();
    }
    return value;
  }

  Future<void> _refresh(
    CatalogDiskCache store,
    String key,
    String action,
    Map<String, String> extra,
    Uint8List old,
  ) async {
    if (!_refreshing.add(key)) return;
    try {
      final (bytes, _) = await _downloadTimed(_apiUri(action, extra));
      jsonDecode(utf8.decode(bytes)); // Só guarda respostas válidas.
      if (_closed) return;
      await store.write(key, bytes);
      _savedAt[action] = DateTime.now();
      if (!_sameBytes(old, bytes) && !_closed) _refreshed.add(action);
    } catch (_) {
      // Sem rede: fica a cópia que já havia.
    } finally {
      _refreshing.remove(key);
    }
  }

  static bool _sameBytes(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Lê o JSON (e monta as listas) fora do ecrã principal quando é grande.
  static Future<T> _parse<T>(
    Uint8List bytes,
    T Function(dynamic data) parse,
  ) async {
    T work() => parse(jsonDecode(utf8.decode(bytes)));
    try {
      if (bytes.length > 256 * 1024) return await Isolate.run(work);
      return work();
    } on XtreamException {
      rethrow;
    } catch (_) {
      throw XtreamException(
        tr(
          'Não foi possível comunicar com o servidor. Verifique o endereço e a ligação.',
        ),
      );
    }
  }

  Future<Uint8List> _download(Uri uri) async => (await _downloadTimed(uri)).$1;

  /// Corpo da resposta e o tempo até chegarem os cabeçalhos.
  Future<(Uint8List, Duration)> _downloadTimed(
    Uri uri, {
    bool progress = false,
  }) async {
    var byteCount = 0;
    try {
      final watch = Stopwatch()..start();
      final request = await _http.getUrl(uri).timeout(_timeout);
      request.followRedirects = false;
      final response = await request.close().timeout(_timeout);
      final server = watch.elapsed;
      if (response.statusCode != 200) {
        throw XtreamException(
          tr(
            'O servidor recusou o pedido. Confirme a conta em Definições > Contas Xtream.',
          ),
        );
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(_timeout)) {
        byteCount += chunk.length;
        if (byteCount > _maxBytes) {
          throw XtreamException(
            tr('A resposta do servidor é demasiado grande.'),
          );
        }
        bytes.add(chunk);
        if (progress) received.value += chunk.length;
      }
      return (bytes.takeBytes(), server);
    } on XtreamException {
      rethrow;
    } catch (_) {
      throw XtreamException(
        tr(
          'Não foi possível comunicar com o servidor. Verifique o endereço e a ligação.',
        ),
      );
    } finally {
      if (progress && !_closed) received.value -= byteCount;
    }
  }

  Future<void> authenticate() async {
    final data = await _get();
    final info = data is Map ? data['user_info'] : null;
    if (info is! Map ||
        info['auth']?.toString() != '1' ||
        (info['status'] != null &&
            info['status'].toString().toLowerCase() != 'active')) {
      throw XtreamException(
        tr(
          'A conta não foi aceite ou não está ativa. Confirme o utilizador e a palavra-passe, ou fale com o fornecedor.',
        ),
      );
    }
    xtreamMaxConnections = int.tryParse(
      info['max_connections']?.toString() ?? '',
    );
    account = AccountStatus.fromJson(info);
  }

  /// Estado da conta na última validação (null antes de validar).
  AccountStatus? account;

  /// Guia curto de um canal em direto (agora e os próximos programas).
  Future<List<EpgProgram>> shortEpg(String streamId, {int limit = 4}) async {
    if (!_validId(streamId)) return const [];
    final data = await _get(
      action: 'get_short_epg',
      extra: {'stream_id': streamId, 'limit': '$limit'},
    );
    return parseShortEpg(data);
  }

  /// Guia completo em XMLTV (`xmltv.php`). Pode ter dezenas de MB.
  Future<String> xmltv() async {
    final bytes = await _download(
      _uri(['xmltv.php'], {'username': username, 'password': password}),
    );
    return utf8.decode(bytes, allowMalformed: true);
  }

  Duration? _serverOffset;

  /// Fuso do servidor (para o timeshift), lido uma vez de `server_info`.
  Future<Duration> serverOffset() async {
    final cached = _serverOffset;
    if (cached != null) return cached;
    final data = await _get();
    final info = data is Map ? data['server_info'] : null;
    return _serverOffset = serverOffsetFrom(info is Map ? info : null);
  }

  /// URL para ver de novo [program] de um canal com arquivo.
  Future<Uri> catchup(XtreamItem item, EpgProgram program) async {
    if (!_validId(item.id) || item.archiveDays <= 0) {
      throw XtreamException(tr('Este canal não tem arquivo.'));
    }
    final offset = await serverOffset();
    return _uri([
      'timeshift',
      username,
      password,
      '${timeshiftMinutes(program)}',
      formatTimeshiftStart(program.start, offset),
      '${item.id}.ts',
    ]);
  }

  /// Identifica o servidor e a conta sem a palavra-passe (chave de cache).
  String get accountKey => accountKeyFor(base, username);

  /// Mesma chave a partir dos dados guardados (para apagar a cache de uma
  /// fonte sem a ligar).
  static String accountKeyFor(Uri base, String username) =>
      '${base.host}:${base.port}|$username';

  static String? savedAccountKey(String server, String username) {
    try {
      return accountKeyFor(_parseServer(server), username);
    } on XtreamException {
      return null;
    }
  }

  /// Lista de uma categoria (ou o catálogo todo). Usa a cópia local quando
  /// existe e atualiza-a em segundo plano (ver [refreshed]).
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) => _api(
    _listAction(kind),
    {'category_id': ?categoryId},
    _itemsParser(kind),
    cached: true,
  );

  // Criado num contexto estático para poder correr noutro isolate.
  static List<XtreamItem> Function(dynamic) _itemsParser(XtreamKind kind) =>
      (data) => _parseItems(data, kind);

  static List<XtreamItem> _parseItems(dynamic data, XtreamKind kind) {
    if (data is! List) {
      throw XtreamException(
        tr(
          'O servidor enviou um catálogo inválido. Tente de novo dentro de alguns minutos.',
        ),
      );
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
              epgChannelId: row['epg_channel_id']?.toString().trim() ?? '',
              archiveDays: kind == XtreamKind.live ? archiveDaysOf(row) : 0,
              cover:
                  (kind == XtreamKind.series
                          ? row['cover']
                          : row['stream_icon'])
                      ?.toString()
                      .trim() ??
                  '',
              rating: row['rating']?.toString().trim() ?? '',
              added:
                  int.tryParse(
                    '${row['added'] ?? row['last_modified'] ?? ''}',
                  ) ??
                  0,
              year: kind == XtreamKind.live ? 0 : releaseYearOf(row, name),
            );
          })
          .where((item) => _validId(item.id) && item.name.isNotEmpty),
    );
  }

  Future<List<XtreamCategory>> categories(XtreamKind kind) =>
      _api(_groupsAction(kind), const {}, _parseCategories, cached: true);

  static String _groupsAction(XtreamKind kind) => switch (kind) {
    XtreamKind.live => 'get_live_categories',
    XtreamKind.movie => 'get_vod_categories',
    XtreamKind.series => 'get_series_categories',
  };

  static Object? _ignore(dynamic _) => null;

  /// "Atualizar agora": vai ao servidor buscar as categorias e a lista
  /// (de [categoryId] ou toda) e avisa em [refreshed].
  Future<void> refreshNow(XtreamKind kind, {String? categoryId}) async {
    final groups = _groupsAction(kind), list = _listAction(kind);
    await _api(groups, const {}, _ignore, cached: true, refresh: true);
    await _api(
      list,
      {'category_id': ?categoryId},
      _ignore,
      cached: true,
      refresh: true,
    );
    if (_closed) return;
    _refreshed
      ..add(groups)
      ..add(list);
  }

  static List<XtreamCategory> _parseCategories(dynamic data) {
    if (data is! List) {
      throw XtreamException(
        tr(
          'O servidor não enviou as categorias. Tente de novo dentro de alguns minutos.',
        ),
      );
    }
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

  /// Sinopse, elenco, trailer e imagens de um filme ou série.
  Future<VodInfo> vodInfo(XtreamItem item) async {
    if (!_validId(item.id)) throw XtreamException(tr('Conteúdo inválido.'));
    final series = item.kind == XtreamKind.series;
    return _api(
      series ? 'get_series_info' : 'get_vod_info',
      {series ? 'series_id' : 'vod_id': item.id},
      VodInfo.fromJson,
      cached: true,
    );
  }

  Future<Map<String, List<XtreamItem>>> episodes(String seriesId) async {
    if (!_validId(seriesId)) throw XtreamException(tr('Série inválida.'));
    return _api(
      'get_series_info',
      {'series_id': seriesId},
      _parseEpisodes,
      cached: true,
    );
  }

  static Map<String, List<XtreamItem>> _parseEpisodes(dynamic data) {
    final groups = data is Map ? data['episodes'] : null;
    if (groups is! Map) {
      throw XtreamException(
        tr(
          'O servidor enviou os episódios com erros. Tente de novo mais tarde.',
        ),
      );
    }
    final result = <String, List<XtreamItem>>{};
    for (final group in groups.entries) {
      if (group.value is! List) continue;
      final items = (group.value as List)
          .whereType<Map>()
          .map((row) {
            final info = row['info'] is Map ? row['info'] as Map : const {};
            final image = '${info['movie_image'] ?? ''}'.trim();
            return XtreamItem(
              id: row['id']?.toString() ?? '',
              name: row['title']?.toString().trim() ?? '',
              kind: XtreamKind.series,
              extension: row['container_extension']?.toString() ?? '',
              cover: image.startsWith('http') ? image : '',
              plot: '${info['plot'] ?? ''}'.trim(),
              episode: int.tryParse('${row['episode_num'] ?? ''}') ?? 0,
            );
          })
          .where((item) => _validId(item.id) && item.name.isNotEmpty)
          .toList(growable: false);
      if (items.isNotEmpty) result[group.key.toString()] = items;
    }
    return result;
  }

  static bool _validId(String id) => RegExp(r'^\d+$').hasMatch(id);
  Uri stream(XtreamItem item) {
    if (!_validId(item.id)) throw XtreamException(tr('Conteúdo inválido.'));
    final ext = item.kind == XtreamKind.live
        ? 'ts'
        : item.extension.toLowerCase();
    if (!RegExp(r'^[a-z0-9]{1,8}$').hasMatch(ext)) {
      throw XtreamException(
        tr(
          'O fornecedor não indica o formato deste vídeo. Escolha outro conteúdo.',
        ),
      );
    }
    final directory = switch (item.kind) {
      XtreamKind.live => 'live',
      XtreamKind.movie => 'movie',
      XtreamKind.series => 'series',
    };
    return _uri([directory, username, password, '${item.id}.$ext']);
  }

  void close() {
    _closed = true;
    unawaited(_refreshed.close());
    _http.close(force: true);
  }
}

/// Cópia local usada pelos clientes novos (a app liga-a no arranque; nos
/// testes fica desligada).
CatalogDiskCache? defaultCatalogCache;

/// Ligações simultâneas da última conta Xtream que entrou
/// (user_info.max_connections). Null = desconhecido. Usado no multiview.
int? xtreamMaxConnections;
