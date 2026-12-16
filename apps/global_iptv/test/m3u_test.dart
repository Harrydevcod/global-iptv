import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/m3u.dart';

void main() {
  test('interpreta atributos com vírgulas e títulos com vírgulas', () {
    final result = parseM3u(
      '\uFEFF#EXTM3U\r\n#EXTINF:-1 group-title="TV, Filmes",Canal, HD\r\nhttps://example.invalid/live\r\n',
    );
    expect(result.single.title, 'Canal, HD');
    expect(result.single.url.host, 'example.invalid');
  });

  test('ignora URLs isoladas, incompletas ou de esquemas não suportados', () {
    final result = parseM3u(
      'https://example.invalid/orphan\n#EXTINF:-1,A\nfile:///secret\n#EXTINF:-1,B',
    );
    expect(result, isEmpty);
  });
}
