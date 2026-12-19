import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'local_media.dart';

/// Tira uma imagem do vídeo na fração [at] da duração (0–1).
typedef FrameGrabber = Future<Uint8List?> Function(String path, double at);

/// Miniaturas tiradas do próprio vídeo, para os títulos sem capa nem TMDB
/// e para a lista de episódios. Ficam em cache no aparelho
/// (`local_thumbs/`), com o nome ligado ao caminho, tamanho e data do
/// ficheiro: se o vídeo mudar, a miniatura é tirada de novo.
class LocalThumbs extends ChangeNotifier {
  LocalThumbs({Directory? directory, FrameGrabber? grabber})
    : _dir = directory,
      _grab = grabber ?? grabFrame;

  Directory? _dir;
  final FrameGrabber _grab;
  final _known = <String>{};
  final _failed = <String>{};
  final _queue = <LocalFile>[];
  bool _running = false;
  bool _loaded = false;

  /// Pode ser desligado nas opções do conteúdo local.
  bool enabled = true;

  static String nameFor(LocalFile f) {
    // FNV-1a de 64 bits: estável entre arranques (ao contrário de hashCode).
    var h = 0xcbf29ce484222325;
    final key = '${f.path}|${f.size}|${f.modified.millisecondsSinceEpoch}';
    for (final c in key.codeUnits) {
      h ^= c;
      h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return '${h.toUnsigned(64).toRadixString(16)}.jpg';
  }

  Future<Directory> _directory() async {
    final d =
        _dir ??
        Directory(
          p.join((await getApplicationSupportDirectory()).path, 'local_thumbs'),
        );
    _dir = d;
    if (!_loaded) {
      _loaded = true;
      try {
        if (!d.existsSync()) d.createSync(recursive: true);
        for (final e in d.listSync()) {
          if (e is File) _known.add(p.basename(e.path));
        }
      } catch (_) {}
    }
    return d;
  }

  /// Lê a pasta da cache (uma vez).
  Future<void> load() => _directory();

  /// Miniatura já tirada deste ficheiro, se houver.
  String? pathOf(LocalFile f) {
    final d = _dir;
    if (d == null || !enabled) return null;
    final name = nameFor(f);
    return _known.contains(name) ? p.join(d.path, name) : null;
  }

  bool _wanted(LocalFile f) =>
      !_known.contains(nameFor(f)) && !_failed.contains(f.path);

  /// Põe na fila os ficheiros sem miniatura e vai tirando uma a uma.
  /// [onEach] é chamado a cada miniatura nova.
  Future<void> request(
    Iterable<LocalFile> files, {
    VoidCallback? onEach,
  }) async {
    if (!enabled) return;
    await _directory();
    for (final f in files) {
      if (_wanted(f) && !_queue.any((q) => q.path == f.path)) _queue.add(f);
    }
    if (_running) return;
    _running = true;
    try {
      while (_queue.isNotEmpty && enabled) {
        final f = _queue.removeAt(0);
        if (!_wanted(f)) continue;
        if (await _make(f)) {
          onEach?.call();
          notifyListeners();
        }
      }
    } finally {
      _running = false;
    }
  }

  Future<bool> _make(LocalFile f) async {
    try {
      // 25% evita o genérico e os logótipos do início; se sair uma imagem
      // quase vazia (preto, fundido), tenta mais à frente.
      // Áudio: a capa dentro do ficheiro (é sempre a mesma imagem).
      var bytes = await _grab(f.path, f.isAudio ? 0 : 0.25);
      if (!f.isAudio && (bytes == null || bytes.length < 6000)) {
        final other = await _grab(f.path, 0.45);
        if (other != null && other.length > (bytes?.length ?? 0)) {
          bytes = other;
        }
      }
      if (bytes == null || bytes.isEmpty) {
        _failed.add(f.path);
        return false;
      }
      final d = await _directory();
      final name = nameFor(f);
      await File(p.join(d.path, name)).writeAsBytes(bytes, flush: true);
      _known.add(name);
      return true;
    } catch (_) {
      _failed.add(f.path);
      return false;
    }
  }

  /// Apaga todas as miniaturas.
  Future<void> clear() async {
    final d = await _directory();
    _queue.clear();
    _failed.clear();
    for (final name in _known.toList()) {
      try {
        File(p.join(d.path, name)).deleteSync();
      } catch (_) {}
    }
    _known.clear();
    notifyListeners();
  }

  int get count => _known.length;
}

/// Abre o vídeo sem imagem nem som (vo/ao null), salta para [at] e tira a
/// imagem já reduzida a 480 px de largura (JPEG).
Future<Uint8List?> grabFrame(String path, double at) async {
  final player = Player(
    configuration: const PlayerConfiguration(
      vo: 'null',
      muted: true,
      bufferSize: 8 * 1024 * 1024,
    ),
  );
  try {
    final native = player.platform;
    if (native is NativePlayer) {
      await native.setProperty('ao', 'null');
      await native.setProperty('vid', 'auto');
      // libmpv não mostra a capa dos MP3/M4A por omissão.
      await native.setProperty('audio-display', 'embedded-first');
      await native.setProperty('sid', 'no');
      await native.setProperty('hwdec', 'no');
      await native.setProperty('vf', 'scale=480:-2');
      await native.setProperty('start', '${(at * 100).round()}%');
      await native.setProperty('hr-seek', 'no');
    }
    await player.open(Media(path), play: false);
    // Áudio sem capa nunca dá imagem: desiste mais cedo.
    await player.stream.width
        .firstWhere((w) => w != null && w > 0)
        .timeout(Duration(seconds: isAudioFile(path) ? 4 : 12));
    // Dá tempo ao primeiro fotograma depois do salto.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    return await player.screenshot().timeout(const Duration(seconds: 10));
  } catch (_) {
    return null;
  } finally {
    unawaited(player.dispose());
  }
}

final localThumbs = LocalThumbs();
