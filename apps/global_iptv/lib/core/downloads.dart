import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'channel_library.dart' show channelKey;
import 'm3u.dart';
import 'watch_progress.dart' show vodKey;
import '../l10n/strings.dart';

/// Pedido para descarregar um filme ou episódio.
class DownloadRequest {
  const DownloadRequest({
    required this.entry,
    this.cover = '',
    this.series,
    this.season,
    this.order = 0,
  });
  final PlaylistEntry entry;
  final String cover;

  /// Série e temporada (episódios); null nos filmes.
  final String? series, season;

  /// Ordem dentro da série (para tocar os episódios seguidos).
  final int order;
}

enum DownloadState { queued, running, paused, done, failed }

class DownloadItem {
  DownloadItem({
    required this.key,
    required this.title,
    required this.url,
    required this.file,
    this.cover = '',
    this.series,
    this.season,
    this.order = 0,
    this.received = 0,
    this.total = 0,
    this.state = DownloadState.queued,
    this.error,
    int? added,
    this.start,
    this.end,
    this.channel,
  }) : added = added ?? DateTime.now().millisecondsSinceEpoch;

  final String key, title, cover;

  /// Caminho relativo à pasta da app, com "/" (ex.: "Filmes/x.mkv").
  String file;

  /// Gravação de TV em direto: de [start] a [end] (ms desde 1970).
  final int? start, end;

  /// Nome do canal gravado.
  final String? channel;
  bool get isRecording => end != null;
  final Uri url;
  final String? series, season;
  final int order, added;
  int received, total;
  DownloadState state;
  String? error;

  PlaylistEntry get entry => PlaylistEntry(title: title, url: url);

  double? get fraction {
    final from = start, to = end;
    if (from != null && to != null) {
      if (state == DownloadState.done) return 1;
      if (state == DownloadState.queued) return null;
      final now = DateTime.now().millisecondsSinceEpoch;
      return ((now - from) / (to - from)).clamp(0, 1).toDouble();
    }
    return total > 0 ? (received / total).clamp(0, 1).toDouble() : null;
  }

  Map<String, Object?> toJson() => {
    'k': key,
    't': title,
    'u': '$url',
    'f': file,
    if (cover.isNotEmpty) 'c': cover,
    if (series != null) 's': series,
    if (season != null) 'se': season,
    'o': order,
    'r': received,
    'n': total,
    // A meio de descarregar ao fechar a app: fica na fila para retomar.
    'st': (state == DownloadState.running ? DownloadState.queued : state).name,
    if (error != null) 'e': error,
    'a': added,
    if (start != null) 'rs': start,
    if (end != null) 're': end,
    if (channel != null) 'ch': channel,
  };

  static DownloadItem? fromJson(Object? data) {
    if (data is! Map) return null;
    final url = Uri.tryParse('${data['u']}');
    final key = data['k'], title = data['t'], file = data['f'];
    if (url == null || key is! String || title is! String || file is! String) {
      return null;
    }
    return DownloadItem(
      key: key,
      title: title,
      url: url,
      file: file,
      cover: data['c'] is String ? data['c'] as String : '',
      series: data['s'] is String ? data['s'] as String : null,
      season: data['se'] is String ? data['se'] as String : null,
      order: data['o'] is int ? data['o'] as int : 0,
      received: data['r'] is int ? data['r'] as int : 0,
      total: data['n'] is int ? data['n'] as int : 0,
      state: DownloadState.values.firstWhere(
        (s) => s.name == data['st'],
        orElse: () => DownloadState.queued,
      ),
      error: data['e'] is String ? data['e'] as String : null,
      added: data['a'] is int ? data['a'] as int : null,
      start: data['rs'] is int ? data['rs'] as int : null,
      end: data['re'] is int ? data['re'] as int : null,
      channel: data['ch'] is String ? data['ch'] as String : null,
    );
  }
}

/// Nome de ficheiro seguro (sem caracteres proibidos no Windows/Android).
String safeFileName(String title, String key, Uri url) {
  var name = title
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (name.length > 80) name = name.substring(0, 80).trim();
  if (name.isEmpty) name = 'video';
  final path = url.path.toLowerCase();
  final dot = path.lastIndexOf('.');
  final ext = dot >= 0 && path.length - dot <= 5 ? path.substring(dot) : '.mp4';
  final hash = key.hashCode.toUnsigned(32).toRadixString(16);
  return '$name [$hash]$ext';
}

/// Nome de pasta seguro (série, temporada).
String safeFolderName(String name) {
  final clean = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'[. ]+$'), '');
  if (clean.isEmpty) return tr('Sem nome');
  return clean.length > 80 ? clean.substring(0, 80).trim() : clean;
}

/// Pasta (relativa, com "/") onde fica cada tipo de conteúdo:
/// `Filmes/`, `Séries/<série>/<temporada>/`, `Gravações/`.
String folderFor({String? series, String? season, bool recording = false}) {
  if (recording) return 'Gravações';
  if (series == null) return 'Filmes';
  final base = 'Séries/${safeFolderName(series)}';
  return season == null ? base : '$base/${safeFolderName(season)}';
}

/// Nome da pasta dos vídeos. Antes era "GLOBAL IPTV", que no PC coincidia
/// com a pasta do código da app em Transferências.
const downloadsFolderName = 'GLOBAL IPTV - Vídeos';
const legacyDownloadsFolderName = 'GLOBAL IPTV';

/// Pasta das transferências: Transferências\GLOBAL IPTV - Vídeos no PC;
/// pasta da app no Android (não precisa de autorização e sai ao
/// desinstalar).
Future<Directory> defaultDownloadsDir() => _downloadsBase(downloadsFolderName);

/// Pasta usada até à 0.14.1 (os vídeos que lá estão passam para a nova).
Future<Directory> legacyDownloadsDir() =>
    _downloadsBase(legacyDownloadsFolderName);

Future<Directory> _downloadsBase(String name) async {
  Directory? base;
  try {
    if (Platform.isAndroid) {
      base = await getExternalStorageDirectory();
    } else {
      base = await getDownloadsDirectory();
    }
  } catch (_) {
    base = null;
  }
  base ??= await getApplicationDocumentsDirectory();
  return Directory('${base.path}${Platform.pathSeparator}$name');
}

/// Descarrega filmes e episódios um de cada vez (contas Xtream costumam
/// permitir 1–2 ligações), retoma de onde parou e guarda a lista no
/// armazenamento seguro (os URLs têm credenciais).
class DownloadManager extends ChangeNotifier {
  DownloadManager({
    FlutterSecureStorage? storage,
    Future<Directory> Function()? directory,
    Future<Directory> Function()? legacyDirectory,
    this.retryDelay = const Duration(seconds: 5),
    this.idleTimeout = const Duration(seconds: 30),
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _directory = directory ?? defaultDownloadsDir,
       // Com pasta própria (testes) não mexe na pasta antiga verdadeira.
       _legacy =
           legacyDirectory ?? (directory == null ? legacyDownloadsDir : null);

  final FlutterSecureStorage _storage;
  final Future<Directory> Function() _directory;
  final Future<Directory> Function()? _legacy;
  final Duration retryDelay, idleTimeout;
  static const _key = 'global_iptv_downloads_v1';
  static const maxAttempts = 4;

  final _items = <String, DownloadItem>{};
  Future<void>? _loading;
  Directory? _dir;
  DownloadItem? _active;
  HttpClient? _client;
  StreamSubscription<List<int>>? _subscription;
  Completer<void>? _finished;
  int _suspended = 0;

  List<DownloadItem> get items => _items.values.toList()
    ..sort((a, b) {
      final bySeries = (a.series ?? '').compareTo(b.series ?? '');
      if (bySeries != 0) return bySeries;
      return a.order != b.order
          ? a.order.compareTo(b.order)
          : a.added.compareTo(b.added);
    });

  Future<void> load() => _loading ??= _read();

  Future<Directory> directory() async {
    final known = _dir;
    if (known != null) return known;
    final dir = await (await _directory()).create(recursive: true);
    return _dir = dir;
  }

  Future<void> _read() async {
    try {
      final raw = await _storage.read(key: _key);
      final data = raw == null ? null : jsonDecode(raw);
      if (data is List) {
        for (final row in data) {
          final item = DownloadItem.fromJson(row);
          if (item != null) _items[item.key] = item;
        }
      }
    } catch (_) {
      // Lista ilegível: começa vazia (os ficheiros ficam na pasta).
    }
    try {
      final dir = await directory();
      await _moveFromLegacy(dir);
      await _organize(dir);
    } catch (_) {
      // Sem pasta (ex.: testes): só falha ao descarregar.
    }
    notifyListeners();
    _pump();
  }

  /// Traz os ficheiros desta lista da pasta antiga para a nova (só os da
  /// lista: o resto da pasta antiga, como código, não é tocado).
  Future<void> _moveFromLegacy(Directory dir) async {
    final legacy = _legacy == null ? null : await _legacy();
    if (legacy == null || legacy.path == dir.path) return;
    if (!await legacy.exists()) return;
    for (final item in _items.values) {
      for (final suffix in ['', '.part']) {
        final old = File(pathIn(legacy, '${item.file}$suffix'));
        if (!await old.exists()) continue;
        final dest = File(pathIn(dir, '${item.file}$suffix'));
        if (await dest.exists()) continue;
        await dest.parent.create(recursive: true);
        try {
          await old.rename(dest.path);
        } catch (_) {
          // Outro disco: copia e apaga.
          try {
            await old.copy(dest.path);
            await old.delete();
          } catch (_) {}
        }
      }
    }
    // Pastas que ficaram vazias (Filmes, Séries/…, Gravações).
    for (final name in ['Gravações', 'Filmes', 'Séries']) {
      final sub = Directory(pathIn(legacy, name));
      try {
        if (await sub.exists() && await _isEmptyTree(sub)) {
          await sub.delete(recursive: true);
        }
      } catch (_) {}
    }
  }

  static Future<bool> _isEmptyTree(Directory dir) async {
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) return false;
    }
    return true;
  }

  /// Versões antigas guardavam tudo solto na pasta: arruma em
  /// `Filmes/`, `Séries/<série>/<temporada>/` e `Gravações/`.
  Future<void> _organize(Directory dir) async {
    var moved = false;
    for (final item in _items.values) {
      if (item.file.contains('/')) continue;
      final target =
          '${folderFor(series: item.series, season: item.season, recording: item.isRecording)}'
          '/${item.file}';
      for (final suffix in ['', '.part']) {
        final old = File(pathIn(dir, '${item.file}$suffix'));
        if (!await old.exists()) continue;
        final dest = File(pathIn(dir, '$target$suffix'));
        await dest.parent.create(recursive: true);
        try {
          await old.rename(dest.path);
        } catch (_) {
          continue;
        }
      }
      item.file = target;
      moved = true;
    }
    if (moved) await _save();
  }

  Future<void> _save() async {
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode([for (final i in _items.values) i.toJson()]),
      );
    } catch (_) {}
  }

  static String keyOf(PlaylistEntry entry) => vodKey(entry);

  /// Caminho no disco de um nome relativo ("Séries/X/Temporada 1/ep.mkv").
  static String pathIn(Directory dir, String relative) =>
      [dir.path, ...relative.split('/')].join(Platform.pathSeparator);

  /// Caminho do ficheiro final de [item] (se a pasta já é conhecida).
  String? pathOf(DownloadItem item) {
    final dir = _dir;
    return dir == null ? null : pathIn(dir, item.file);
  }

  DownloadItem? itemFor(PlaylistEntry entry) => _items[keyOf(entry)];

  /// Caminho do ficheiro já descarregado (para ver sem internet).
  String? localPathFor(PlaylistEntry entry) {
    final item = itemFor(entry);
    final dir = _dir;
    if (item == null || item.state != DownloadState.done || dir == null) {
      return null;
    }
    final path = pathIn(dir, item.file);
    return File(path).existsSync() ? path : null;
  }

  /// Acrescenta à fila (os que já estão na lista ficam como estão).
  Future<int> add(List<DownloadRequest> requests) async {
    await load();
    await directory();
    var added = 0;
    for (final r in requests) {
      final key = keyOf(r.entry);
      final existing = _items[key];
      if (existing != null) {
        if (existing.state == DownloadState.failed ||
            existing.state == DownloadState.paused) {
          existing
            ..state = DownloadState.queued
            ..error = null;
        }
        continue;
      }
      _items[key] = DownloadItem(
        key: key,
        title: r.entry.title,
        url: r.entry.url,
        file:
            '${folderFor(series: r.series, season: r.season)}/'
            '${safeFileName(r.entry.title, key, r.entry.url)}',
        cover: r.cover,
        series: r.series,
        season: r.season,
        order: r.order,
      );
      added++;
    }
    await _save();
    notifyListeners();
    _pump();
    return added;
  }

  Future<void> pause(String key) async {
    final item = _items[key];
    if (item == null || item.state == DownloadState.done) return;
    if (identical(item, _active)) _stopActive();
    item.state = DownloadState.paused;
    await _save();
    notifyListeners();
    _pump();
  }

  Future<void> resume(String key) async {
    final item = _items[key];
    if (item == null || item.state == DownloadState.done) return;
    item
      ..state = DownloadState.queued
      ..error = null;
    await _save();
    notifyListeners();
    _pump();
  }

  /// Tira da lista e apaga o ficheiro (ou a parte já descarregada).
  Future<void> remove(String key) async {
    final item = _items.remove(key);
    if (item == null) return;
    if (identical(item, _active)) _stopActive();
    final dir = await directory();
    for (final name in [item.file, '${item.file}.part']) {
      try {
        await File(pathIn(dir, name)).delete();
      } catch (_) {}
    }
    await _save();
    notifyListeners();
    _pump();
  }

  /// Conta de 1 ligação: pára enquanto se vê outra coisa do fornecedor.
  void suspend() {
    _suspended++;
    final active = _active;
    // Gravações continuam (foram pedidas para aquela hora).
    if (active != null && !active.isRecording) {
      _stopActive();
      active.state = DownloadState.queued;
      notifyListeners();
    }
  }

  void unsuspend() {
    if (_suspended > 0) _suspended--;
    _pump();
  }

  bool get suspended => _suspended > 0;

  void _stopActive() {
    final finished = _finished;
    if (finished != null && !finished.isCompleted) {
      finished.completeError(const SocketException('parado'));
    }
    _finished = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _client?.close(force: true);
    _client = null;
    _active = null;
  }

  Timer? _wake;

  void _pump() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _expireMissed(now);
    DownloadItem? due;
    for (final i in _items.values) {
      if (!i.isRecording || i.state != DownloadState.queued) continue;
      if (i.start! <= now && i.end! > now) {
        if (due == null || i.start! < due.start!) due = i;
      }
    }
    final active = _active;
    if (due != null) {
      if (active == null) {
        unawaited(_run(due));
      } else if (!active.isRecording) {
        // A gravação tem prioridade: o filme volta à fila e retoma depois.
        _stopActive();
        active.state = DownloadState.queued;
        unawaited(_run(due));
      }
    } else if (active == null && _suspended == 0) {
      DownloadItem? next;
      for (final i in _items.values) {
        if (i.isRecording || i.state != DownloadState.queued) continue;
        if (next == null || i.added < next.added) next = i;
      }
      if (next != null) unawaited(_run(next));
    }
    _schedule(now);
  }

  /// Acorda à hora da próxima gravação agendada.
  void _schedule(int now) {
    _wake?.cancel();
    int? next;
    for (final i in _items.values) {
      if (i.isRecording && i.state == DownloadState.queued && i.start! > now) {
        if (next == null || i.start! < next) next = i.start;
      }
    }
    if (next == null) return;
    _wake = Timer(Duration(milliseconds: next - now + 50), _pump);
  }

  void _expireMissed(int now) {
    var changed = false;
    for (final i in _items.values) {
      if (i.isRecording && i.state == DownloadState.queued && i.end! <= now) {
        i
          ..state = DownloadState.failed
          ..error = tr('A app estava fechada à hora da gravação.');
        changed = true;
      }
    }
    if (changed) {
      unawaited(_save());
      notifyListeners();
    }
  }

  /// Agenda (ou começa já) a gravação de [channel] entre [start] e [end].
  /// Devolve uma mensagem de erro, ou null se ficou agendada.
  Future<String?> addRecording({
    required PlaylistEntry channel,
    required DateTime start,
    required DateTime end,
    String? programme,
  }) async {
    if (!end.isAfter(DateTime.now())) return tr('Esse programa já acabou.');
    if (channel.url.path.toLowerCase().endsWith('.m3u8')) {
      return tr('Este canal só tem emissão HLS: não dá para gravar.');
    }
    await load();
    await directory();
    final key = 'rec|${channelKey(channel)}|${start.millisecondsSinceEpoch}';
    if (_items.containsKey(key)) return null;
    final when =
        '${start.day.toString().padLeft(2, '0')}-'
        '${start.month.toString().padLeft(2, '0')} '
        '${start.hour.toString().padLeft(2, '0')}h'
        '${start.minute.toString().padLeft(2, '0')}';
    final title = programme == null || programme.trim().isEmpty
        ? '${channel.title} $when'
        : '${programme.trim()} (${channel.title} $when)';
    final url = channel.url.path.toLowerCase().endsWith('.ts')
        ? channel.url
        : channel.url.replace(path: '${channel.url.path}.ts');
    _items[key] = DownloadItem(
      key: key,
      title: title,
      url: channel.url,
      file: '${folderFor(recording: true)}/${safeFileName(title, key, url)}',
      cover: channel.logo,
      start: start.millisecondsSinceEpoch,
      end: end.millisecondsSinceEpoch,
      channel: channel.title,
    );
    await _save();
    notifyListeners();
    _pump();
    return null;
  }

  /// Gravações por fazer ou a decorrer de um canal (para o guia).
  bool isRecordingScheduled(PlaylistEntry channel, DateTime start) =>
      _items.containsKey(
        'rec|${channelKey(channel)}|${start.millisecondsSinceEpoch}',
      );

  /// Gravação (agendada ou a decorrer) do canal que apanha [start]–[end].
  DownloadItem? recordingFor(
    PlaylistEntry channel,
    DateTime start,
    DateTime end,
  ) {
    final prefix = 'rec|${channelKey(channel)}|';
    for (final i in _items.values) {
      if (!i.key.startsWith(prefix)) continue;
      if (i.state == DownloadState.done || i.state == DownloadState.failed) {
        continue;
      }
      if (i.start! < end.millisecondsSinceEpoch &&
          i.end! > start.millisecondsSinceEpoch) {
        return i;
      }
    }
    return null;
  }

  /// Termina já uma gravação a decorrer (guarda o que já gravou).
  Future<void> stopRecording(String key) async {
    final item = _items[key];
    if (item == null || !item.isRecording) return;
    if (identical(item, _active)) {
      _recordEnd?.complete();
      return;
    }
    await remove(key);
  }

  Completer<void>? _recordEnd;

  Future<void> _run(DownloadItem item) async {
    _active = item;
    item
      ..state = DownloadState.running
      ..error = null;
    notifyListeners();
    final dir = await directory();
    final part = File(pathIn(dir, '${item.file}.part'));
    await part.parent.create(recursive: true);
    if (item.isRecording) return _runRecording(item, dir, part);
    var attempts = 0;
    while (identical(_active, item)) {
      attempts++;
      try {
        final done = await _transfer(item, part);
        if (!identical(_active, item)) return;
        if (done) {
          await part.rename(pathIn(dir, item.file));
          item.state = DownloadState.done;
          _active = null;
          await _save();
          notifyListeners();
          _pump();
          return;
        }
      } on FileSystemException catch (e) {
        if (!identical(_active, item)) return;
        final full =
            (e.osError?.errorCode ?? 0) == 112 || // Windows
            (e.osError?.errorCode ?? 0) == 28; // ENOSPC
        _fail(
          item,
          full
              ? tr('Sem espaço no disco.')
              : tr('Não foi possível gravar o ficheiro.'),
        );
        return;
      } on _HttpStatus catch (e) {
        if (!identical(_active, item)) return;
        if (e.code == 401 || e.code == 403 || e.code == 404) {
          _fail(
            item,
            e.code == 404
                ? tr('O fornecedor já não tem este título.')
                : tr('O fornecedor recusou (conta ou ligações em uso).'),
          );
          return;
        }
      } catch (_) {
        if (!identical(_active, item)) return;
      }
      if (attempts >= maxAttempts) {
        _fail(item, tr('A ligação falhou. Tenta outra vez mais tarde.'));
        return;
      }
      await Future<void>.delayed(retryDelay * attempts);
    }
  }

  Future<void> _runRecording(
    DownloadItem item,
    Directory dir,
    File part,
  ) async {
    final stop = _recordEnd = Completer<void>();
    final endTimer = Timer(
      Duration(milliseconds: item.end! - DateTime.now().millisecondsSinceEpoch),
      () {
        if (!stop.isCompleted) stop.complete();
      },
    );
    try {
      while (identical(_active, item) && !stop.isCompleted) {
        try {
          await _record(item, part, stop.future);
        } catch (_) {
          // Canal caiu: volta a ligar e continua a acrescentar.
        }
        if (!identical(_active, item) || stop.isCompleted) break;
        await Future.any([Future<void>.delayed(retryDelay), stop.future]);
      }
    } finally {
      endTimer.cancel();
      if (identical(_recordEnd, stop)) _recordEnd = null;
    }
    if (!identical(_active, item)) return;
    _active = null;
    final size = await part.exists() ? await part.length() : 0;
    if (size > 0) {
      await part.rename(pathIn(dir, item.file));
      item
        ..received = size
        ..total = size
        ..state = DownloadState.done;
      await _save();
      notifyListeners();
      _pump();
    } else {
      _fail(item, tr('O canal não enviou imagem durante a gravação.'));
    }
  }

  /// Uma ligação ao canal: acrescenta ao ficheiro até [stop].
  Future<void> _record(DownloadItem item, File part, Future<void> stop) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..autoUncompress = false;
    _client = client;
    try {
      final request = await client.getUrl(item.url);
      request.followRedirects = true;
      final response = await request.close();
      if (response.statusCode >= 400) throw _HttpStatus(response.statusCode);
      final sink = part.openWrite(mode: FileMode.append);
      var lastNotify = DateTime.now();
      final finished = _finished = Completer<void>();
      unawaited(
        stop.then((_) {
          if (!finished.isCompleted) finished.complete();
        }),
      );
      _subscription = response
          .timeout(idleTimeout)
          .listen(
            (chunk) {
              sink.add(chunk);
              item.received += chunk.length;
              final now = DateTime.now();
              if (now.difference(lastNotify) >
                  const Duration(milliseconds: 800)) {
                lastNotify = now;
                notifyListeners();
              }
            },
            onError: (Object e) {
              if (!finished.isCompleted) finished.completeError(e);
            },
            onDone: () {
              if (!finished.isCompleted) {
                finished.completeError(const SocketException('fim'));
              }
            },
            cancelOnError: true,
          );
      try {
        await finished.future;
      } finally {
        await _subscription?.cancel();
        _subscription = null;
        await sink.flush().catchError((Object _) {});
        await sink.close().catchError((Object _) {});
      }
    } finally {
      if (identical(_client, client)) _client = null;
      client.close(force: true);
    }
  }

  void _fail(DownloadItem item, String message) {
    item
      ..state = DownloadState.failed
      ..error = message;
    _active = null;
    unawaited(_save());
    notifyListeners();
    _pump();
  }

  /// Uma tentativa: continua do tamanho já gravado. true = terminou.
  Future<bool> _transfer(DownloadItem item, File part) async {
    final have = await part.exists() ? await part.length() : 0;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..autoUncompress = false;
    _client = client;
    try {
      final request = await client.getUrl(item.url);
      request.followRedirects = true;
      if (have > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
      }
      final response = await request.close();
      if (response.statusCode >= 400) throw _HttpStatus(response.statusCode);
      final resumed = response.statusCode == HttpStatus.partialContent;
      final start = resumed ? have : 0;
      if (response.contentLength > 0) {
        item.total = start + response.contentLength;
      }
      item.received = start;
      final sink = part.openWrite(
        mode: resumed ? FileMode.append : FileMode.write,
      );
      var lastNotify = DateTime.now(), lastSave = DateTime.now();
      final finished = _finished = Completer<void>();
      // Sem dados durante 30 s: conta como ligação caída (tenta de novo).
      _subscription = response
          .timeout(idleTimeout)
          .listen(
            (chunk) {
              sink.add(chunk);
              item.received += chunk.length;
              final now = DateTime.now();
              if (now.difference(lastNotify) >
                  const Duration(milliseconds: 400)) {
                lastNotify = now;
                notifyListeners();
              }
              if (now.difference(lastSave) > const Duration(seconds: 10)) {
                lastSave = now;
                unawaited(_save());
              }
            },
            onError: (Object e) {
              if (!finished.isCompleted) finished.completeError(e);
            },
            onDone: () {
              if (!finished.isCompleted) finished.complete();
            },
            cancelOnError: true,
          );
      try {
        await finished.future;
      } finally {
        await sink.flush().catchError((Object _) {});
        await sink.close().catchError((Object _) {});
      }
      if (item.total > 0 && item.received < item.total) {
        throw const SocketException('incompleto');
      }
      if (item.total <= 0) item.total = item.received;
      return true;
    } finally {
      if (identical(_client, client)) _client = null;
      client.close(force: true);
    }
  }

  /// Espaço ocupado pelos ficheiros (bytes recebidos).
  int get usedBytes => _items.values.fold(0, (sum, i) => sum + i.received);
}

class _HttpStatus implements Exception {
  const _HttpStatus(this.code);
  final int code;
}

/// "1,2 GB", "350 MB".
String formatBytes(int bytes) {
  if (bytes >= 1 << 30) {
    return '${(bytes / (1 << 30)).toStringAsFixed(1).replaceAll('.', ',')} GB';
  }
  if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).round()} MB';
  if (bytes >= 1 << 10) return '${(bytes / (1 << 10)).round()} KB';
  return '$bytes B';
}

/// Transferências partilhadas pela app.
final downloads = DownloadManager();
