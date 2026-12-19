import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'local_media.dart';
import 'm3u.dart';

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
Future<List<LocalFile>> scanSource(
  String root, {
  void Function(int videos, int folders)? onProgress,
  bool Function()? cancelled,
}) async {
  final files = <LocalFile>[];
  var folders = 0;
  final type = await FileSystemEntity.type(root);
  if (type == FileSystemEntityType.file) {
    if (!isVideoFile(root)) return files;
    final dir = Directory(contextFor(root).dirname(root));
    final siblings = <String>[];
    try {
      await for (final e in dir.list(followLinks: false)) {
        if (e is File) siblings.add(e.path);
      }
    } catch (_) {}
    final stat = await File(root).stat();
    files.add(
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
      ),
    );
    return files;
  }
  if (type != FileSystemEntityType.directory) return files;

  Future<void> walk(Directory dir, int depth) async {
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
    final videos = fileList.where(isVideoFile).toList()..sort();
    for (final v in videos) {
      FileStat stat;
      try {
        stat = await File(v).stat();
      } catch (_) {
        continue;
      }
      files.add(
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
        ),
      );
    }
    onProgress?.call(files.length, folders);
    childDirs.sort((a, b) => a.path.compareTo(b.path));
    for (final c in childDirs) {
      await walk(c, depth + 1);
    }
  }

  await walk(Directory(root), 0);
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

/// Conteúdo local: fontes escolhidas pelo utilizador, índice guardado no
/// aparelho (abre logo) e varrimento para apanhar o que mudou.
class LocalLibrary extends ChangeNotifier {
  LocalLibrary({
    Future<Directory> Function()? directory,
    MethodChannel? channel,
  }) : _directory = directory ?? getApplicationSupportDirectory,
       _channel = channel ?? const MethodChannel('global_iptv/storage');

  final Future<Directory> Function() _directory;
  final MethodChannel _channel;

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
      _subtitlesByPath[path] ?? const [];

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
        if (f.subtitles.isNotEmpty) _subtitlesByPath[f.path] = f.subtitles;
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
    catalog = next;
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
          cancelled: () => _cancel,
          onProgress: (videos, folders) =>
              progress.value = ScanProgress(s.name, videos, folders),
        );
        if (_cancel) break;
        if (!sources.any((x) => x.id == s.id)) continue;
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
final localLibrary = LocalLibrary();
