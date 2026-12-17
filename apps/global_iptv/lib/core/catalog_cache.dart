import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Cópia local (comprimida) das respostas de catálogo do servidor, para as
/// secções abrirem logo e se atualizarem em segundo plano.
///
/// O nome do ficheiro é um resumo da conta e do pedido: nunca guarda a
/// palavra-passe nem o endereço em claro.
class CatalogDiskCache {
  CatalogDiskCache({Directory? dir})
    : dir =
          dir ?? Directory('${Directory.systemTemp.path}/global_iptv_catalog');
  final Directory dir;

  /// Cópia com menos do que isto não é atualizada ao abrir.
  static const fresh = Duration(minutes: 15);

  static String keyFor(
    String account,
    String action,
    Map<String, String> extra,
  ) {
    final params = (extra.keys.toList()..sort())
        .map((k) => '$k=${extra[k]}')
        .join('&');
    return '${hashKey(account)}-${hashKey('$action|$params')}';
  }

  /// FNV-1a de 64 bits em hexadecimal (estável entre versões).
  static String hashKey(String value) {
    var hash = 0xcbf29ce484222325;
    const prime = 0x100000001b3;
    for (final byte in utf8.encode(value)) {
      hash ^= byte;
      hash *= prime; // Os int do Dart nativo dão a volta aos 64 bits.
    }
    return hash.toUnsigned(64).toRadixString(16).padLeft(16, '0');
  }

  File _file(String key) => File('${dir.path}/$key.json.gz');

  Future<CachedResponse?> read(String key) async {
    try {
      final file = _file(key);
      if (!await file.exists()) return null;
      final saved = await file.lastModified();
      final bytes = gzip.decode(await file.readAsBytes());
      return CachedResponse(Uint8List.fromList(bytes), saved);
    } catch (_) {
      return null;
    }
  }

  Future<void> write(String key, Uint8List bytes) async {
    try {
      await dir.create(recursive: true);
      final file = _file(key);
      final temp = File('${file.path}.tmp');
      await temp.writeAsBytes(gzip.encode(bytes), flush: true);
      await temp.rename(file.path);
    } catch (_) {
      // Sem espaço ou sem permissão: continua sem cópia local.
    }
  }

  /// Apaga só as cópias de uma conta (ao remover a fonte).
  Future<void> clearAccount(String account) async {
    final prefix = '${hashKey(account)}-';
    try {
      if (!await dir.exists()) return;
      await for (final entry in dir.list()) {
        final name = entry.uri.pathSegments.last;
        if (entry is File && name.startsWith(prefix)) await entry.delete();
      }
    } catch (_) {}
  }

  /// Apaga todas as cópias (Definições > Privacidade ou trocar de conta).
  Future<void> clear() async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}

class CachedResponse {
  const CachedResponse(this.bytes, this.savedAt);
  final Uint8List bytes;
  final DateTime savedAt;
}
