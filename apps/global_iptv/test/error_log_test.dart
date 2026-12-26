import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/error_log.dart';

void main() {
  test('tira credenciais', () {
    final text = scrubSecrets(
      'GET http://srv:80/live/ana/segredo/12.ts '
      'http://srv/player_api.php?username=ana&password=segredo '
      'https://u:p@host/x Bearer abc.def',
    );
    expect(text, isNot(contains('segredo')));
    expect(text, isNot(contains('ana')));
    expect(text, contains('/live/***/***/12.ts'));
    expect(text, contains('Bearer ***'));
  });

  test('tira credenciais da forma curta das listas M3U', () {
    final text = scrubSecrets(
      'abrir http://srv.example:8080/ana/segredo/12345.ts falhou; '
      'http://srv.example/ana/segredo/77',
    );
    expect(text, isNot(contains('segredo')));
    expect(text, contains('http://srv.example:8080/***/***/12345.ts'));
    expect(text, contains('http://srv.example/***/***/77'));
    // Caminhos normais sem números no fim ficam iguais.
    expect(
      scrubSecrets('https://site.example/a/b/c.png'),
      contains('/a/b/c.png'),
    );
  });

  test('guarda, lê e apaga; não cresce sem fim', () async {
    final dir = await Directory.systemTemp.createTemp('erros');
    final log = ErrorLog(directory: () async => dir, maxBytes: 600);
    for (var i = 0; i < 10; i++) {
      await log.record(StateError('falha $i password=x'), null);
    }
    final text = await log.read();
    expect(text, contains('falha 9'));
    expect(text, isNot(contains('password=x')));
    expect(text.length, lessThan(1200));
    await log.clear();
    expect(await log.read(), isEmpty);
    await dir.delete(recursive: true);
  });
}
