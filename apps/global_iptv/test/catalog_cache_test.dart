import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/catalog_cache.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/catalog_loading.dart';

void main() {
  late HttpServer server;
  late Directory dir;
  var requests = 0;
  var names = ['Antigo'];

  setUp(() async {
    // O flutter test troca o HttpClient por um falso; aqui é rede local.
    HttpOverrides.global = null;
    requests = 0;
    names = ['Antigo'];
    dir = await Directory.systemTemp.createTemp('gi_cache_test');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests++;
      request.response.write(
        jsonEncode([
          for (var i = 0; i < names.length; i++)
            {'stream_id': '${i + 1}', 'name': names[i], 'category_id': '1'},
        ]),
      );
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  XtreamClient newClient() => XtreamClient(
    server: 'http://127.0.0.1:${server.port}',
    username: 'cliente',
    password: 'segredo',
  )..cache = CatalogDiskCache(dir: dir);

  test('segunda visita abre da cópia local sem ir ao servidor', () async {
    final first = newClient();
    expect((await first.load(XtreamKind.live)).single.name, 'Antigo');
    first.close();
    expect(requests, 1);
    final second = newClient();
    addTearDown(second.close);
    expect((await second.load(XtreamKind.live)).single.name, 'Antigo');
    expect(requests, 1);
    expect(second.updatedAt(XtreamKind.live), isNotNull);
    final files = dir.listSync().map((f) => f.path).join();
    expect(files, isNot(contains('segredo')));
    expect(files, isNot(contains('cliente')));
  });

  test('cópia antiga abre já e atualiza em segundo plano', () async {
    final first = newClient();
    await first.load(XtreamKind.movie);
    first.close();
    for (final file in dir.listSync().whereType<File>()) {
      file.setLastModifiedSync(
        DateTime.now().subtract(const Duration(hours: 2)),
      );
    }
    names = ['Antigo', 'Novo'];
    final second = newClient();
    addTearDown(second.close);
    final changed = second.refreshed.first;
    expect(await second.load(XtreamKind.movie), hasLength(1));
    expect(await changed, 'get_vod_streams');
    expect(await second.load(XtreamKind.movie), hasLength(2));
    expect(requests, 2);
  });

  test('lista grande é tratada noutro isolate e fica igual', () async {
    names = [for (var i = 0; i < 6000; i++) 'Canal número $i com nome longo'];
    final client = newClient();
    addTearDown(client.close);
    final items = await client.load(XtreamKind.live);
    expect(items, hasLength(6000));
    expect(items.last.name, 'Canal número 5999 com nome longo');
    expect(items.last.id, '6000');
  });

  test('sem cópia local vai sempre ao servidor', () async {
    final client = newClient()..cache = null;
    addTearDown(client.close);
    await client.load(XtreamKind.live);
    await client.load(XtreamKind.live);
    expect(requests, 2);
  });

  testWidgets('indicador mostra os MB recebidos', (tester) async {
    final client = XtreamClient(
      server: 'http://exemplo.invalid',
      username: 'u',
      password: 'p',
    );
    addTearDown(client.close);
    await tester.pumpWidget(MaterialApp(home: CatalogLoading(client: client)));
    expect(find.byKey(const ValueKey('catalogo-recebido')), findsNothing);
    client.received.value = 3 * 1024 * 1024;
    await tester.pump();
    expect(find.textContaining('3.0 MB'), findsOneWidget);
  });
}
