import 'dart:io';
import 'dart:typed_data';
import '../l10n/strings.dart';

/// "Hash" do OpenSubtitles (o mesmo do VLsub do VLC): tamanho do ficheiro
/// + soma dos números de 64 bits dos primeiros e últimos 64 KB. Identifica
/// a versão exata do vídeo, por isso a legenda encontrada vem sincronizada.
const osdbChunk = 65536;

String osdbHash(int size, Uint8List head, Uint8List tail) {
  var hash = size;
  for (final part in [head, tail]) {
    final data = ByteData.sublistView(part);
    for (var i = 0; i + 8 <= part.length; i += 8) {
      // Soma com transbordo em 64 bits (como o original em C).
      hash += data.getUint64(i, Endian.little);
    }
  }
  return BigInt.from(hash).toUnsigned(64).toRadixString(16).padLeft(16, '0');
}

/// Hash de um ficheiro no aparelho (transferências).
Future<String?> osdbHashOfFile(String path) async {
  RandomAccessFile? file;
  try {
    file = await File(path).open();
    final size = await file.length();
    if (size < osdbChunk) return null;
    final head = await file.read(osdbChunk);
    await file.setPosition(size - osdbChunk);
    final tail = await file.read(osdbChunk);
    return osdbHash(size, head, tail);
  } catch (_) {
    return null;
  } finally {
    await file?.close();
  }
}

/// Hash de um vídeo no servidor, com 2 pedidos pequenos (início e fim).
/// null se o servidor não deixar pedir partes (Range).
Future<String?> osdbHashOfUrl(Uri url, {HttpClient? client}) async {
  final http = client ?? HttpClient()
    ..connectionTimeout = const Duration(seconds: 8);
  Future<(Uint8List, int?)> range(int from, int to) async {
    final request = await http.getUrl(url);
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=$from-$to');
    final response = await request.close().timeout(const Duration(seconds: 15));
    if (response.statusCode != HttpStatus.partialContent) {
      await response.drain<void>().catchError((Object _) {});
      throw HttpException(tr('sem Range'));
    }
    final total = int.tryParse(
      response.headers.value(HttpHeaders.contentRangeHeader)?.split('/').last ??
          '',
    );
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(const Duration(seconds: 15))) {
      builder.add(chunk);
    }
    return (builder.takeBytes(), total);
  }

  try {
    final (head, size) = await range(0, osdbChunk - 1);
    if (size == null || size < osdbChunk || head.length != osdbChunk) {
      return null;
    }
    final (tail, _) = await range(size - osdbChunk, size - 1);
    if (tail.length != osdbChunk) return null;
    return osdbHash(size, head, tail);
  } catch (_) {
    return null;
  } finally {
    if (client == null) http.close(force: true);
  }
}
