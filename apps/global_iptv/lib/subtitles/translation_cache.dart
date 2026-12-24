import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'subtitle_file.dart';

/// Traduções de legendas guardadas no aparelho: a mesma legenda traduzida
/// outra vez sai daqui logo, e uma tradução interrompida continua de onde
/// ficou.
class TranslationCache {
  TranslationCache({Future<Directory> Function()? base})
    : _base = base ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _base;

  /// Chave da legenda original + língua de destino (FNV-1a de 64 bits).
  static String keyFor(SubtitleDocument doc, String targetCode) {
    var hash = 0xcbf29ce484222325;
    const prime = 0x100000001b3;
    for (final unit in utf8.encode('${doc.toSrt()}|$targetCode')) {
      hash ^= unit;
      hash = (hash * prime) & 0xFFFFFFFFFFFFFFFF;
    }
    return hash.toUnsigned(64).toRadixString(16).padLeft(16, '0');
  }

  Future<File> _file(String key) async {
    final dir = Directory(
      '${(await _base()).path}${Platform.pathSeparator}legendas-traduzidas',
    );
    await dir.create(recursive: true);
    return File('${dir.path}${Platform.pathSeparator}$key.json');
  }

  /// Falas traduzidas guardadas (null nas que faltam), ou null.
  Future<List<String?>?> load(String key) async {
    try {
      final file = await _file(key);
      if (!await file.exists()) return null;
      final data = jsonDecode(await file.readAsString());
      final texts = (data as Map)['texts'] as List;
      return [for (final t in texts) t is String ? t : null];
    } catch (_) {
      return null;
    }
  }

  Future<void> save(String key, List<String?> texts) async {
    try {
      final file = await _file(key);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode({'texts': texts}), flush: true);
      await tmp.rename(file.path);
    } catch (_) {}
  }
}

final translationCache = TranslationCache();
