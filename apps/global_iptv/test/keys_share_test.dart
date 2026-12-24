import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/api_keys.dart';
import 'package:global_iptv/core/keys_share.dart';

Future<(int, String)> _get(Uri url) async {
  final client = HttpClient();
  try {
    final res = await (await client.getUrl(url)).close();
    return (res.statusCode, await res.transform(utf8.decoder).join());
  } finally {
    client.close(force: true);
  }
}

void main() {
  test('envia as chaves uma vez, só com o código certo', () async {
    final share = await KeyShareServer.start(
      {
        ApiService.groq: 'gsk_x',
        ApiService.deepl: 'd:fx',
        ApiService.subdl: '',
      },
      extra: {'translate': 'deepl'},
      address: '127.0.0.1',
      listenPort: 0,
    );
    Uri url(String pin) => Uri.parse(
      'http://127.0.0.1:${share.listenPort}${KeyShareServer.path}?pin=$pin',
    );
    final wrong = share.pin == '000000' ? '111111' : '000000';
    expect((await _get(url(wrong))).$1, 403);
    final (code, body) = await _get(url(share.pin));
    expect(code, 200);
    final data = jsonDecode(body) as Map;
    expect(data['kind'], 'keys');
    expect(data['keys'], {'groq': 'gsk_x', 'deepl': 'd:fx'});
    expect(data['translate'], 'deepl');
    expect(await share.sent, isTrue);
    // Fechou: segundo pedido já não chega.
    await expectLater(_get(url(share.pin)), throwsA(anything));
  });

  test('código errado 5 vezes fecha', () async {
    final share = await KeyShareServer.start(
      {ApiService.groq: 'gsk_x'},
      address: '127.0.0.1',
      listenPort: 0,
    );
    final wrong = share.pin == '000000' ? '111111' : '000000';
    for (var i = 0; i < 5; i++) {
      await _get(
        Uri.parse(
          'http://127.0.0.1:${share.listenPort}${KeyShareServer.path}?pin=$wrong',
        ),
      );
    }
    expect(await share.sent, isFalse);
  });
}
