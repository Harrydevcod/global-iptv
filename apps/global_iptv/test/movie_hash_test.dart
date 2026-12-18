import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/subtitles/movie_hash.dart';

void main() {
  final data = Uint8List.fromList(
    List.generate(200000, (i) => (i * 7 + 3) % 256),
  );
  // Valor de referência calculado com o algoritmo original (Python).
  const expected = '60a0df1f5fa2cd40';

  test('hash do OpenSubtitles (VLsub): ficheiro e servidor', () async {
    expect(
      osdbHash(
        data.length,
        data.sublist(0, osdbChunk),
        data.sublist(data.length - osdbChunk),
      ),
      expected,
    );
    final dir = await Directory.systemTemp.createTemp('gi_hash');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/v.mkv')..writeAsBytesSync(data);
    expect(await osdbHashOfFile(file.path), expected);

    HttpOverrides.global = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final m = RegExp(
        r'bytes=(\d+)-(\d+)',
      ).firstMatch(request.headers.value(HttpHeaders.rangeHeader) ?? '');
      final res = request.response;
      if (m == null || request.uri.path.contains('sem-range')) {
        res.add(data);
      } else {
        final from = int.parse(m[1]!), to = int.parse(m[2]!);
        res.statusCode = HttpStatus.partialContent;
        res.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $from-$to/${data.length}',
        );
        res.add(data.sublist(from, to + 1));
      }
      await res.close();
    });
    final base = 'http://127.0.0.1:${server.port}';
    expect(await osdbHashOfUrl(Uri.parse('$base/movie/1.mkv')), expected);
    expect(await osdbHashOfUrl(Uri.parse('$base/sem-range.mkv')), isNull);
  });
}
