import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'local_media.dart';
import 'local_thumbs.dart';
import 'm3u.dart';
import 'profile_scope.dart';
import 'video_probe.dart';

export 'local_media.dart';

/// Uma pasta, um disco inteiro ou um ficheiro que o utilizador juntou ao
/// "Conteúdo local".
class LocalSource {
  const LocalSource({
    required this.id,
    required this.path,
    required this.kind,
    required this.added,
  });
  final String id, path;
  final LocalKind kind;
  final DateTime added;

  String get name {
    final ctx = contextFor(path);
    final base = ctx.basename(path);
    return base.isEmpty || base == ctx.separator ? path : base;
  }

  LocalSource copyWith({LocalKind? kind}) =>
      LocalSource(id: id, path: path, kind: kind ?? this.kind, added: added);

  Map<String, Object?> toJson() => {
    'id': id,
    'path': path,
    'kind': kind.name,
    'added': added.millisecondsSinceEpoch,
  };

  static LocalSource? fromJson(Object? data) {
    if (data is! Map || data['id'] is! String || data['path'] is! String) {
      return null;
    }
    return LocalSource(
      id: data['id'] as String,
      path: data['path'] as String,
      kind: LocalKind.byName(data['kind'] as String?),
      added: DateTime.fromMillisecondsSinceEpoch(
        data['added'] is int ? data['added'] as int : 0,
      ),
    );
  }
}

/// Disco, pen ou cartão ligado ao aparelho.
class LocalVolume {
  const LocalVolume(this.path, this.label, {this.removable = false});
  final String path, label;
  final bool removable;
}

/// Varrimento em curso: ficheiros encontrados até agora.
class ScanProgress {
  const ScanProgress(this.source, this.videos, this.folders);
  final String source;
  final int videos, folders;
}

/// Percorre [root] (pasta ou ficheiro) e devolve os vídeos com as legendas.
///
/// [previous] = índice anterior: ficheiros sem mudanças não voltam a ser
/// lidos (qualidade e duração). [probe] = false salta a leitura dos
/// cabeçalhos (testes).
Future<List<LocalFile>> scanSource(
  String root, {
  void Function(int videos, int folders)? onProgress,
  bool Function()? cancelled,
  Map<String, LocalFile> previous = const {},
  bool probe = true,
}) async {
  final files = <LocalFile>[];
  var folders = 0;

  Future<LocalFile> withProbe(LocalFile f) async {
    if (!probe || f.isAudio) return f;
    final old = previous[f.path];
    if (old != null &&
        old.size == f.size &&
        old.modified == f.modified &&
        (old.probe != null || old.duration != null)) {
      return f.copyWith(probe: old.probe, duration: old.duration);
    }
    final r = await probeVideo(f.path);
    return r == null ? f : f.copyWith(probe: r.quality, duration: r.duration);
  }

  final type = await FileSystemEntity.type(root);
  if (type == FileSystemEntityType.file) {
    if (!isMediaFile(root)) return files;
    final dir = Directory(contextFor(root).dirname(root));
    final siblings = <String>[];
    try {
      await for (final e in dir.list(followLinks: false)) {
        if (e is File) siblings.add(e.path);
      }
    } catch (_) {}
    final stat = await File(root).stat();
    files.add(
      await withProbe(
        LocalFile(
          path: root,
          size: stat.size,
          modified: stat.modified,
          subtitles: subtitlesForVideo(
            root,
            siblings: siblings,
            subFolders: const {},
            onlyVideo: false,
          ),
          poster: posterForVideo(
            root,
            images: siblings.where(isImageFile).toList(),
            onlyVideo: false,
          ),
        ),
      ),
    );
    return files;
  }
  if (type != FileSystemEntityType.directory) return files;

  Future<void> walk(Directory dir, int depth, String? inherited) async {
    if (cancelled?.call() ?? false) return;
    if (depth > 12) return;
    folders++;
    final fileList = <String>[];
    final childDirs = <Directory>[];
    final subFolders = <String, List<String>>{};
    try {
      await for (final e in dir.list(followLinks: false)) {
        final name = contextFor(e.path).basename(e.path);
        if (e is File) {
          fileList.add(e.path);
        } else if (e is Directory) {
          if (subtitleFolders.contains(name.toLowerCase())) {
            await _collectSubs(e, subFolders, name);
          } else if (!isSkippedFolder(name)) {
            childDirs.add(e);
          }
        }
      }
    } catch (_) {
      return; // Sem permissão ou disco retirado: segue com o resto.
    }
    final videos = fileList.where(isMediaFile).toList()..sort();
    final images = fileList.where(isImageFile).toList();
    // Capa da pasta (poster.jpg, folder.jpg) vale para as subpastas
    // (temporadas, módulos, discos).
    final here = folderPoster(images) ?? inherited;
    for (final v in videos) {
      if (cancelled?.call() ?? false) return;
      FileStat stat;
      try {
        stat = await File(v).stat();
      } catch (_) {
        continue;
      }
      files.add(
        await withProbe(
          LocalFile(
            path: v,
            size: stat.size,
            modified: stat.modified,
            subtitles: subtitlesForVideo(
              v,
              siblings: fileList,
              subFolders: subFolders,
              onlyVideo: videos.length == 1,
            ),
            poster:
                posterForVideo(
                  v,
                  images: images,
                  onlyVideo:
                      videos.length == 1 || videos.every((x) => isAudioFile(x)),
                ) ??
                here,
          ),
        ),
      );
      if (files.length % 10 == 0) onProgress?.call(files.length, folders);
    }
    onProgress?.call(files.length, folders);
    childDirs.sort((a, b) => a.path.compareTo(b.path));
    for (final c in childDirs) {
      // Só passa a capa à pasta de baixo (temporada/módulo), não a tudo.
      await walk(c, depth + 1, depth == 0 ? null : folderPoster(images));
    }
  }

  await walk(Directory(root), 0, null);
  return files;
}

/// Pasta "Subs": legendas soltas (chave = nome da pasta) e subpastas por
/// episódio (chave = nome da subpasta).
Future<void> _collectSubs(
  Directory dir,
  Map<String, List<String>> into,
  String name,
) async {
  try {
    await for (final e in dir.list(followLinks: false)) {
      if (e is File && isSubtitleFile(e.path)) {
        (into[name] ??= []).add(e.path);
      } else if (e is Directory) {
        final sub = contextFor(e.path).basename(e.path);
        await for (final f in e.list(followLinks: false)) {
          if (f is File && isSubtitleFile(f.path)) {
            (into[sub] ??= []).add(f.path);
          }
        }
      }
    }
  } catch (_) {}
}

/// Novidades de uma leitura em segundo plano.
class LocalNews {
  const LocalNews({
    required this.source,
    required this.counts,
    required this.at,
  });
  final String source;
  final Map<LocalCategory, int> counts;
  final DateTime at;

  int get total => counts.values.fold(0, (a, b) => a + b);
}

/// Até onde se viu um ficheiro do conteúdo local.
class LocalWatch {
  const LocalWatch({
    required this.position,
    required this.duration,
    required this.at,
    this.done = false,
  });
  final Duration position, duration;
  final DateTime at;
  final bool done;

  double get fraction => duration.inMilliseconds <= 0
      ? 0
      : (position.inMilliseconds / duration.inMilliseconds).clamp(0, 1);

  Map<String, Object?> toJson() => {
    'pos': position.inSeconds,
    'dur': duration.inSeconds,
    'at': at.millisecondsSinceEpoch,
    if (done) 'done': true,
  };

  static LocalWatch? fromJson(Object? data) {
    if (data is! Map) return null;
    return LocalWatch(
      position: Duration(seconds: data['pos'] is int ? data['pos'] as int : 0),
      duration: Duration(seconds: data['dur'] is int ? data['dur'] as int : 0),
      at: DateTime.fromMillisecondsSinceEpoch(
        data['at'] is int ? data['at'] as int : 0,
      ),
      done: data['done'] == true,
    );
  }
}

/// Conteúdo local: fontes escolhidas pelo utilizador, índice guardado no
/// aparelho (abre logo) e varrimento para apanhar o que mudou.
class LocalLibrary extends ChangeNotifier {
  LocalLibrary({
    Future<Directory> Function()? directory,
    MethodChannel? channel,
    LocalThumbs? thumbs,
  }) : _directory = directory ?? getApplicationSupportDirectory,
       _channel = channel ?? const MethodChannel('global_iptv/storage'),
       thumbs = thumbs ?? localThumbs;

  /// Miniaturas tiradas dos vídeos sem capa.
  final LocalThumbs thumbs;

  /// Tirar miniaturas sozinho (só na biblioteca da app; nos testes não).
  bool autoThumbs = false;

  final Future<Directory> Function() _directory;
  final MethodChannel _channel;

  /// Ler os cabeçalhos dos vídeos (qualidade real); desligado nos testes.
  bool probeFiles = true;

  /// Correções feitas à mão (tipo, adulto) por título.
  final overrides = <String, TitleOverride>{};

  /// Regras para pastas inteiras (caminho da pasta → tipo/adulto).
  final folderRules = <String, TitleOverride>{};

  /// Separar: pasta → nome do novo título. Juntar: chave → chave destino.
  final splits = <String, String>{};
  final merges = <String, String>{};

  /// Visto/a meio por ficheiro (chave com o perfil ativo).
  final _watch = <String, LocalWatch>{};
  Timer? _watchSave;

  final sources = <LocalSource>[];
  final _files = <String, List<LocalFile>>{};
  final _scannedAt = <String, DateTime>{};
  final _available = <String, bool>{};
  LocalCatalog catalog = LocalCatalog();
  final _subtitlesByPath = <String, List<LocalSubtitle>>{};

  /// Varrimento em curso (null = parado).
  final progress = ValueNotifier<ScanProgress?>(null);

  Future<void>? _loading;
  Future<void> load() => _loading ??= _read();

  bool get hasSources => sources.isNotEmpty;
  bool isAvailable(String sourceId) => _available[sourceId] ?? false;
  DateTime? scannedAt(String sourceId) => _scannedAt[sourceId];
  int videosIn(String sourceId) => _files[sourceId]?.length ?? 0;

  /// Legendas ao lado de um vídeo do conteúdo local.
  List<LocalSubtitle> subtitlesFor(String path) =>
      _subtitlesByPath[localPathKey(path)] ?? const [];

  Future<File> _file() async => File(
    '${(await _directory()).path}${Platform.pathSeparator}local_library.json',
  );

  Future<void> _read() async {
    try {
      final file = await _file();
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString());
        if (data is Map) {
          for (final s in (data['sources'] as List? ?? const [])) {
            final source = LocalSource.fromJson(s);
            if (source != null) sources.add(source);
          }
          final files = data['files'];
          if (files is Map) {
            for (final e in files.entries) {
              _files[e.key as String] = [
                for (final f in (e.value as List? ?? const []))
                  ?LocalFile.fromJson(f),
              ];
            }
          }
          final rules = data['folders'];
          if (rules is Map) {
            for (final e in rules.entries) {
              final o = TitleOverride.fromJson(e.value);
              if (o != null) folderRules[e.key as String] = o;
            }
          }
          final sp = data['splits'];
          if (sp is Map) {
            for (final e in sp.entries) {
              if (e.value is String) {
                splits[e.key as String] = e.value as String;
              }
            }
          }
          final mg = data['merges'];
          if (mg is Map) {
            for (final e in mg.entries) {
              if (e.value is String) {
                merges[e.key as String] = e.value as String;
              }
            }
          }
          final watch = data['watch'];
          if (watch is Map) {
            for (final e in watch.entries) {
              final w = LocalWatch.fromJson(e.value);
              if (w != null && e.key is String) {
                final key = _normalizeStoredWatchKey(e.key as String);
                final old = _watch[key];
                if (old == null || w.at.isAfter(old.at)) _watch[key] = w;
              }
            }
          }
          final ov = data['overrides'];
          if (ov is Map) {
            for (final e in ov.entries) {
              final o = TitleOverride.fromJson(e.value);
              if (o != null) overrides[e.key as String] = o;
            }
          }
          final scanned = data['scanned'];
          if (scanned is Map) {
            for (final e in scanned.entries) {
              if (e.value is int) {
                _scannedAt[e.key as String] =
                    DateTime.fromMillisecondsSinceEpoch(e.value as int);
              }
            }
          }
        }
      }
    } catch (_) {
      // Ficheiro estragado: começa vazio (as fontes voltam a ser pedidas).
    }
    await _checkAvailable();
    _rebuild();
  }

  Future<void> _save() async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'sources': [for (final s in sources) s.toJson()],
          'files': {
            for (final e in _files.entries)
              e.key: [for (final f in e.value) f.toJson()],
          },
          'folders': {
            for (final e in folderRules.entries) e.key: e.value.toJson(),
          },
          'splits': splits,
          'merges': merges,
          'watch': {for (final e in _watch.entries) e.key: e.value.toJson()},
          'overrides': {
            for (final e in overrides.entries) e.key: e.value.toJson(),
          },
          'scanned': {
            for (final e in _scannedAt.entries)
              e.key: e.value.millisecondsSinceEpoch,
          },
        }),
      );
    } catch (_) {}
  }

  Future<void> _checkAvailable() async {
    for (final s in sources) {
      try {
        _available[s.id] =
            await FileSystemEntity.type(s.path) !=
            FileSystemEntityType.notFound;
      } catch (_) {
        _available[s.id] = false;
      }
    }
  }

  void _rebuild() {
    final next = LocalCatalog();
    _subtitlesByPath.clear();
    for (final s in sources) {
      if (!isAvailable(s.id)) continue;
      final files = _files[s.id] ?? const <LocalFile>[];
      for (final f in files) {
        if (f.subtitles.isNotEmpty) {
          _subtitlesByPath[localPathKey(f.path)] = f.subtitles;
        }
      }
      addToCatalog(
        next,
        sourceId: s.id,
        root: s.path,
        kind: s.kind,
        files: files,
      );
    }
    sortCatalog(next);
    next.applyGrouping(splits: splits, merges: merges);
    onCatalog?.call(next);
    next.applyOverrides(overrides, folders: folderRules);
    _applyThumbs(next);
    catalog = next;
    notifyListeners();
  }

  void _applyThumbs(LocalCatalog c) {
    for (final t in c.titles) {
      final v = t.thumbSource;
      t.thumb = v == null ? null : thumbs.pathOf(v.file);
    }
  }

  /// Miniatura de um episódio/vídeo (não adultos), se já existir.
  String? thumbOf(LocalTitle t, LocalVideo v) =>
      t.adult || v.file.isAudio ? null : thumbs.pathOf(v.file);

  /// Tira as miniaturas dos títulos que continuam sem capa (depois do TMDB).
  Future<void> makeThumbs() async {
    if (!autoThumbs) return;
    await thumbs.load();
    _applyThumbs(catalog);
    final wanted = [
      for (final t in catalog.titles)
        if (t.cover == null) ?t.thumbSource?.file,
    ];
    if (wanted.isEmpty) return;
    await thumbs.request(wanted, onEach: refreshThumbs);
  }

  /// Miniaturas dos episódios mostrados (ao abrir uma série/curso).
  Future<void> makeEpisodeThumbs(
    LocalTitle t,
    Iterable<LocalVideo> videos,
  ) async {
    if (t.adult || !autoThumbs) return;
    await thumbs.load();
    await thumbs.request([
      for (final v in videos)
        if (!v.file.isAudio) v.file,
    ], onEach: refreshThumbs);
  }

  /// Volta a ligar as miniaturas às capas sem reler o disco.
  void refreshThumbs() {
    _applyThumbs(catalog);
    notifyListeners();
  }

  /// Junta uma pasta, disco ou ficheiro e varre-o logo.
  Future<LocalSource?> addSource(String path, LocalKind kind) async {
    await load();
    final clean = path.trim();
    if (clean.isEmpty) return null;
    final existing = sources.where((s) => s.path == clean).firstOrNull;
    if (existing != null) {
      await rescan(only: existing.id);
      return existing;
    }
    final source = LocalSource(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      path: clean,
      kind: kind,
      added: DateTime.now(),
    );
    sources.add(source);
    await _save();
    await rescan(only: source.id);
    return source;
  }

  Future<void> removeSource(String id) async {
    await load();
    sources.removeWhere((s) => s.id == id);
    _files.remove(id);
    _scannedAt.remove(id);
    _available.remove(id);
    await _save();
    _rebuild();
  }

  Future<void> setKind(String id, LocalKind kind) async {
    final i = sources.indexWhere((s) => s.id == id);
    if (i < 0) return;
    sources[i] = sources[i].copyWith(kind: kind);
    await _save();
    _rebuild();
  }

  bool _cancel = false;
  Future<void>? _scanning;

  /// Volta a ler as fontes (todas, ou só [only]). Fontes desligadas
  /// (disco retirado) ficam com o último índice, marcadas indisponíveis.
  Future<void> rescan({String? only}) async {
    await load();
    while (_scanning != null) {
      await _scanning;
    }
    final done = Completer<void>();
    _scanning = done.future;
    _cancel = false;
    try {
      await _checkAvailable();
      for (final s in [...sources]) {
        if (only != null && s.id != only) continue;
        if (!isAvailable(s.id)) continue;
        progress.value = ScanProgress(s.name, 0, 0);
        final files = await scanSource(
          s.path,
          probe: probeFiles,
          previous: {
            for (final f in _files[s.id] ?? const <LocalFile>[]) f.path: f,
          },
          cancelled: () => _cancel,
          onProgress: (videos, folders) =>
              progress.value = ScanProgress(s.name, videos, folders),
        );
        if (_cancel) break;
        if (!sources.any((x) => x.id == s.id)) continue;
        final before = _files[s.id];
        if (before != null && before.isNotEmpty) {
          final known = {for (final f in before) f.path};
          final fresh = [
            for (final f in files)
              if (!known.contains(f.path)) f,
          ];
          if (fresh.isNotEmpty) {
            final summary = summarizeNew(s, fresh);
            if (summary != null) news.value = summary;
          }
        }
        _files[s.id] = files;
        _scannedAt[s.id] = DateTime.now();
        _rebuild();
      }
      await _save();
    } finally {
      progress.value = null;
      _scanning = null;
      done.complete();
      _rebuild();
    }
  }

  void cancelScan() => _cancel = true;

  /// Novidades da última leitura ("3 filmes novos em FILMES"); a app
  /// mostra e limpa.
  final news = ValueNotifier<LocalNews?>(null);

  LocalNews? summarizeNew(LocalSource s, List<LocalFile> fresh) {
    final c = LocalCatalog();
    addToCatalog(c, sourceId: s.id, root: s.path, kind: s.kind, files: fresh);
    applyFolderOnly(c);
    final counts = <LocalCategory, int>{};
    for (final t in c.titles) {
      if (t.adult) continue;
      counts[t.category] = (counts[t.category] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    return LocalNews(source: s.name, counts: counts, at: DateTime.now());
  }

  void applyFolderOnly(LocalCatalog c) =>
      c.applyOverrides(const {}, folders: folderRules);

  Timer? _auto;

  /// Lê os discos em segundo plano: agora (depois de [delay]) e a cada
  /// [every]. Os ficheiros sem mudanças não voltam a ser abertos.
  void startAutoScan({
    Duration delay = const Duration(seconds: 20),
    Duration every = const Duration(minutes: 30),
  }) {
    _auto?.cancel();
    _auto = Timer(delay, () async {
      await load();
      if (hasSources) await rescan();
      _auto = Timer.periodic(every, (_) async {
        if (_scanning == null && hasSources) await rescan();
      });
    });
  }

  /// Junta ao índice uma legenda descarregada para [video].
  Future<void> addSubtitle(String video, LocalSubtitle sub) async {
    for (final list in _files.values) {
      final i = list.indexWhere((f) => f.path == video);
      if (i < 0) continue;
      final f = list[i];
      list[i] = f.copyWith(
        subtitles: [...f.subtitles.where((x) => x.path != sub.path), sub],
      );
    }
    await _save();
    _rebuild();
  }

  /// Apaga um ficheiro do disco (com as legendas e capa com o mesmo nome)
  /// e tira-o do índice. Devolve os bytes libertados.
  Future<int> deleteVideo(String video) async {
    var freed = 0;
    final ctx = contextFor(video);
    final base = ctx.basenameWithoutExtension(video).toLowerCase();
    final file = File(video);
    if (await file.exists()) {
      freed += await file.length();
      await file.delete();
    }
    try {
      await for (final e in Directory(ctx.dirname(video)).list()) {
        if (e is! File) continue;
        final name = ctx.basename(e.path).toLowerCase();
        if ((isSubtitleFile(e.path) || isImageFile(e.path)) &&
            name.startsWith('$base.')) {
          freed += await e.length();
          await e.delete();
        }
      }
    } catch (_) {}
    for (final list in _files.values) {
      list.removeWhere((f) => f.path == video);
    }
    _watch.remove(_watchKey(video));
    await _save();
    _rebuild();
    return freed;
  }

  /// Propostas do assistente "Arrumar nomes" para os filmes indexados.
  List<RenamePlan> renamePlans() {
    final siblings = <String, List<String>>{};
    final perFolder = <String, int>{};
    for (final list in _files.values) {
      for (final f in list) {
        final ctx = contextFor(f.path);
        final dir = ctx.dirname(f.path);
        perFolder[dir] = (perFolder[dir] ?? 0) + 1;
        final into = siblings[dir] ??= [];
        into.add(f.path);
        for (final sub in f.subtitles) {
          if (ctx.dirname(sub.path) == dir) into.add(sub.path);
        }
        if (f.poster != null && ctx.dirname(f.poster!) == dir) {
          into.add(f.poster!);
        }
      }
    }
    return planRenames(
      catalog,
      siblings: {
        for (final e in siblings.entries) e.key: e.value.toSet().toList(),
      },
      videosPerFolder: perFolder,
      roots: {for (final s in sources) s.path},
    );
  }

  /// Renomeia pastas e ficheiros (assistente "Arrumar nomes") e volta a
  /// ler as fontes afetadas. Devolve os erros (vazio = tudo bem).
  Future<List<String>> applyRenames(List<RenameStep> steps) async {
    final errors = <String>[];
    // Ficheiros primeiro (o caminho da pasta ainda é o antigo).
    for (final step in steps.where((s) => !s.isFolder)) {
      try {
        if (await File(step.to).exists()) {
          errors.add(step.to);
          continue;
        }
        await File(step.from).rename(step.to);
      } catch (_) {
        errors.add(step.from);
      }
    }
    for (final step in steps.where((s) => s.isFolder)) {
      try {
        if (await Directory(step.to).exists()) {
          errors.add(step.to);
          continue;
        }
        await Directory(step.from).rename(step.to);
      } catch (_) {
        errors.add(step.from);
      }
    }
    // O visto acompanha o ficheiro.
    final moved = {
      for (final step in steps)
        if (!step.isFolder) step.from: step.to,
    };
    for (final step in steps.where((s) => s.isFolder)) {
      for (final e in [...moved.entries]) {
        final ctx = contextFor(e.value);
        if (ctx.isWithin(step.from, e.value)) {
          moved[e.key] = ctx.join(
            step.to,
            ctx.relative(e.value, from: step.from),
          );
        }
      }
    }
    for (final e in moved.entries) {
      final w = _watch.remove(_watchKey(e.key));
      if (w != null) _watch[_watchKey(e.value)] = w;
    }
    await rescan();
    return errors;
  }

  /// Chamado a cada reconstrução (ex.: aplicar capas/géneros do TMDB).
  void Function(LocalCatalog catalog)? onCatalog;

  /// Corrige à mão o tipo e/ou a marca de adulto de um título.
  Future<void> setOverride(
    String key, {
    LocalCategory? category,
    bool? adult,
  }) async {
    final old = overrides[key];
    overrides[key] = TitleOverride(
      category: category ?? old?.category,
      adult: adult ?? old?.adult,
    );
    await _save();
    _rebuild();
  }

  /// "Está certo": tira o título da fila "Por rever".
  Future<void> markReviewed(String key) async {
    final old = overrides[key];
    overrides[key] = TitleOverride(
      category: old?.category,
      adult: old?.adult,
      reviewed: true,
    );
    await _save();
    _rebuild();
  }

  /// Volta a deixar a app decidir.
  Future<void> clearOverride(String key) async {
    if (overrides.remove(key) == null) return;
    await _save();
    _rebuild();
  }

  /// Regra para uma pasta inteira (e subpastas). [rule] null apaga.
  Future<void> setFolderRule(String folder, TitleOverride? rule) async {
    if (rule == null || rule.isEmpty) {
      folderRules.remove(folder);
    } else {
      final old = folderRules[folder];
      folderRules[folder] = TitleOverride(
        category: rule.category ?? old?.category,
        adult: rule.adult ?? old?.adult,
      );
    }
    await _save();
    _rebuild();
  }

  /// Junta [from] a [into] (o mesmo filme em pastas diferentes, a mesma
  /// série partida em duas).
  Future<void> mergeTitles(String from, String into) async {
    if (from == into) return;
    // Evita voltas (A→B→A).
    merges.removeWhere((k, v) => k == into && v == from);
    merges[from] = into;
    await _save();
    _rebuild();
  }

  /// Desfaz todas as junções feitas para [key].
  Future<void> unmerge(String key) async {
    merges.removeWhere((k, v) => v == key || k == key);
    await _save();
    _rebuild();
  }

  /// Os vídeos de [folder] passam a ser um título à parte chamado [name].
  Future<void> splitFolder(String folder, String name) async {
    if (name.trim().isEmpty) return;
    splits[folder] = name.trim();
    await _save();
    _rebuild();
  }

  Future<void> unsplit(String folder) async {
    splits.remove(folder);
    merges.removeWhere((k, v) => k == 'split:$folder' || v == 'split:$folder');
    await _save();
    _rebuild();
  }

  /// Pastas de onde vêm os vídeos de um título (para "Separar").
  List<String> videoFolders(LocalTitle t) {
    final out = <String>[];
    for (final v in t.videos) {
      final dir = contextFor(v.path).dirname(v.path);
      if (!out.contains(dir)) out.add(dir);
    }
    return out;
  }

  /// Pastas acima de um ficheiro até à fonte (a mais funda primeiro).
  List<String> foldersOf(String path) {
    final ctx = contextFor(path);
    final source = sources
        .where((s) => s.path == path || ctx.isWithin(s.path, path))
        .firstOrNull;
    final out = <String>[];
    var dir = ctx.dirname(path);
    while (true) {
      out.add(dir);
      if (source == null || ctx.equals(dir, source.path)) break;
      final up = ctx.dirname(dir);
      if (up == dir) break;
      dir = up;
    }
    return out;
  }

  // --- Visto / continuar a ver ---

  String _watchKey(String path) => '${scopedKey('w')}|${localPathKey(path)}';

  /// Os índices existentes podem conter ambos os separadores. Normaliza-os
  /// ao carregar para que o histórico antigo continue acessível.
  String _normalizeStoredWatchKey(String key) {
    final separator = key.indexOf('|');
    if (separator < 0) return key;
    return '${key.substring(0, separator + 1)}${localPathKey(key.substring(separator + 1))}';
  }

  LocalWatch? watchOf(String path) => _watch[_watchKey(path)];

  bool watched(String path) => watchOf(path)?.done ?? false;

  /// Chamado pelo leitor (via watchProgress) a cada registo.
  void recordWatch(PlaylistEntry entry, Duration position, Duration duration) {
    if (entry.url.scheme != 'file') return;
    final path = entry.url.toFilePath(windows: Platform.isWindows);
    if (duration <= Duration.zero) return;
    final done = position.inMilliseconds >= duration.inMilliseconds * 0.92;
    final old = watchOf(path);
    if (position < const Duration(seconds: 20) && !(old?.done ?? false)) {
      return;
    }
    _watch[_watchKey(path)] = LocalWatch(
      position: done ? Duration.zero : position,
      duration: duration,
      at: DateTime.now(),
      done: done || (old?.done ?? false) && position < duration ~/ 20,
    );
    _scheduleWatchSave();
    notifyListeners();
  }

  /// Marca (ou desmarca) vídeos como vistos.
  Future<void> setWatched(Iterable<String> paths, bool done) async {
    for (final p in paths) {
      if (done) {
        _watch[_watchKey(p)] = LocalWatch(
          position: Duration.zero,
          duration: watchOf(p)?.duration ?? Duration.zero,
          at: DateTime.now(),
          done: true,
        );
      } else {
        _watch.remove(_watchKey(p));
      }
    }
    await _save();
    notifyListeners();
  }

  void _scheduleWatchSave() {
    _watchSave?.cancel();
    _watchSave = Timer(const Duration(seconds: 3), () => unawaited(_save()));
  }

  /// 0–1: filme = ponto onde parou (1 se visto); série/curso = parte vista.
  double progressOf(LocalTitle t) {
    if (t is LocalShow) {
      if (t.episodes.isEmpty) return 0;
      final seen = t.episodes.where((e) => watched(e.video.path)).length;
      return seen / t.episodes.length;
    }
    var best = 0.0;
    for (final v in t.videos) {
      final w = watchOf(v.path);
      if (w == null) continue;
      final f = w.done ? 1.0 : w.fraction;
      if (f > best) best = f;
    }
    return best;
  }

  DateTime? lastWatched(LocalTitle t) {
    DateTime? last;
    for (final v in t.videos) {
      final at = watchOf(v.path)?.at;
      if (at != null && (last == null || at.isAfter(last))) last = at;
    }
    return last;
  }

  /// Próximo a ver numa série/curso/livro: o que ficou a meio, senão o
  /// primeiro por ver depois do último visto.
  LocalEpisode? nextUp(LocalShow show) {
    final all = show.ordered;
    LocalEpisode? latest;
    DateTime? latestAt;
    for (final e in all) {
      final w = watchOf(e.video.path);
      if (w != null && (latestAt == null || w.at.isAfter(latestAt))) {
        latest = e;
        latestAt = w.at;
      }
    }
    if (latest == null) return null;
    if (!watched(latest.video.path)) return latest;
    final i = all.indexOf(latest);
    for (final e in all.skip(i + 1)) {
      if (!watched(e.video.path)) return e;
    }
    return null;
  }

  /// "Continuar a ver": títulos começados e não acabados, mais recentes
  /// primeiro.
  List<LocalTitle> continueWatching(Iterable<LocalTitle> titles) {
    final out = <(LocalTitle, DateTime)>[];
    for (final t in titles) {
      final at = lastWatched(t);
      if (at == null) continue;
      if (t is LocalShow ? nextUp(t) == null : progressOf(t) >= 1) continue;
      out.add((t, at));
    }
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final o in out) o.$1];
  }

  /// Reconstrói o catálogo sem varrer (depois de chegarem capas).
  void refreshCatalog() => _rebuild();

  /// Verifica de novo que discos estão ligados (ao voltar ao ecrã).
  Future<void> refreshAvailability() async {
    await load();
    final before = Map.of(_available);
    await _checkAvailable();
    if (!mapEquals(before, _available)) {
      _rebuild();
      // Disco que voltou: apanha o que mudou entretanto.
      for (final s in sources) {
        if (_available[s.id] == true && before[s.id] == false) {
          unawaited(rescan(only: s.id));
        }
      }
    }
  }

  // --- Acesso ao armazenamento (Android) ---

  /// true quando a app pode ler discos, pens e cartões SD.
  Future<bool> hasStorageAccess() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('hasAccess') ?? false;
    } catch (_) {
      return true;
    }
  }

  /// Pede acesso: no Android 11+ abre "Acesso a todos os ficheiros".
  Future<void> requestStorageAccess() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('requestAccess');
    } catch (_) {}
  }

  /// Discos, pens e cartões ligados a este aparelho.
  Future<List<LocalVolume>> volumes() async {
    if (Platform.isWindows) {
      final found = <LocalVolume>[];
      for (var c = 'C'.codeUnitAt(0); c <= 'Z'.codeUnitAt(0); c++) {
        final letter = String.fromCharCode(c);
        final path = '$letter:\\';
        try {
          if (await Directory(path).exists()) {
            found.add(
              LocalVolume(
                path,
                'Disco $letter:',
                removable: c > 'C'.codeUnitAt(0),
              ),
            );
          }
        } catch (_) {}
      }
      return found;
    }
    if (Platform.isAndroid) {
      try {
        final list = await _channel.invokeListMethod<Map<Object?, Object?>>(
          'volumes',
        );
        if (list != null && list.isNotEmpty) {
          return [
            for (final v in list)
              if (v['path'] is String)
                LocalVolume(
                  v['path'] as String,
                  (v['label'] as String?) ?? (v['path'] as String),
                  removable: v['removable'] == true,
                ),
          ];
        }
      } catch (_) {}
      final found = <LocalVolume>[
        const LocalVolume('/storage/emulated/0', 'Memória interna'),
      ];
      try {
        await for (final e in Directory('/storage').list()) {
          final name = contextFor(e.path).basename(e.path);
          if (e is Directory && name != 'emulated' && name != 'self') {
            found.add(LocalVolume(e.path, 'Disco $name', removable: true));
          }
        }
      } catch (_) {}
      return found;
    }
    final home = Platform.environment['HOME'];
    final user = Platform.environment['USER'] ?? '';
    final found = <LocalVolume>[
      if (home != null) LocalVolume(home, 'Pasta pessoal'),
    ];
    for (final base in [
      '/media/$user',
      '/run/media/$user',
      '/Volumes',
      '/mnt',
    ]) {
      try {
        await for (final e in Directory(base).list()) {
          if (e is Directory) {
            found.add(
              LocalVolume(
                e.path,
                contextFor(e.path).basename(e.path),
                removable: true,
              ),
            );
          }
        }
      } catch (_) {}
    }
    return found;
  }
}

/// Entrada para o leitor a partir de um vídeo local.
PlaylistEntry localEntry(String title, String path) => PlaylistEntry(
  title: title,
  url: Uri.file(path, windows: isWindowsPath(path)),
);

/// Global da app (carregado em main).
final localLibrary = LocalLibrary()..autoThumbs = true;
