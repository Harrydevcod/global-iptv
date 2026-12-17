import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/source_diagnostics.dart';
import 'package:global_iptv/core/source_store.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/source_test_screen.dart';

const secretUser = 'utilizadorsecreto';
const secretPass = 'palavrasecreta';

Future<HttpServer> fakeServer() async {
  // O flutter test troca o HttpClient por um falso; aqui é rede local.
  HttpOverrides.global = null;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    final q = request.uri.queryParameters;
    final path = request.uri.path;
    Object? body;
    if (path.endsWith('player_api.php')) {
      body = switch (q['action']) {
        null => {
          'user_info': {'auth': 1, 'status': 'Active', 'max_connections': '1'},
        },
        'get_live_categories' ||
        'get_vod_categories' ||
        'get_series_categories' => [
          {'category_id': '7', 'category_name': 'Desporto'},
        ],
        'get_live_streams' || 'get_vod_streams' => [
          for (var i = 1; i <= 3; i++)
            {
              'stream_id': '$i',
              'name': 'Item $i',
              'category_id': '7',
              'container_extension': 'mp4',
            },
        ],
        'get_series' => [
          {'series_id': '9', 'name': 'Série', 'category_id': '7'},
        ],
        'get_series_info' => {
          'episodes': {
            '1': [
              {'id': '55', 'title': 'Ep 1', 'container_extension': 'mp4'},
            ],
          },
        },
        _ => null,
      };
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(body));
    } else {
      request.response.add(List.filled(200 * 1024, 7));
    }
    await request.response.close();
  });
  return server;
}

class MemoryStore extends SourceStore {
  MemoryStore(this.sources);
  final List<SavedSource> sources;
  @override
  Future<List<SavedSource>> read() async => sources;
}

void main() {
  test('mede cada passo e o relatório não leva conta nem servidor', () async {
    final server = await fakeServer();
    addTearDown(() => server.close(force: true));
    final client = XtreamClient(
      server: 'http://127.0.0.1:${server.port}',
      username: secretUser,
      password: secretPass,
    );
    addTearDown(client.close);
    final run = SourceDiagnostics(client);
    await run.run(() {});
    expect(run.steps.map((s) => s.label), [
      'Entrar na conta',
      'TV em direto: categorias',
      'TV em direto: abrir uma categoria',
      'TV em direto: catálogo completo',
      'Filmes: categorias',
      'Filmes: abrir uma categoria',
      'Filmes: catálogo completo',
      'Séries: categorias',
      'Séries: abrir uma categoria',
      'Séries: catálogo completo',
      'Séries: episódios de uma série',
      'Abrir um canal',
      'Abrir um filme',
      'Abrir um episódio',
    ]);
    expect([
      for (final s in run.steps)
        if (s.error != null) '${s.label}: ${s.error}',
    ], isEmpty);
    expect(run.steps.every((s) => s.done), isTrue);
    expect(run.steps[3].count, 3);
    expect(run.steps[3].requests, 1);
    expect(run.steps[3].bytes, greaterThan(0));
    expect(run.steps[10].count, 1);
    expect(run.steps.last.bytes, 200 * 1024);
    expect(client.onTiming, isNull);
    final report = diagnosticReport(run.steps, https: false);
    expect(report, contains('Abrir um filme'));
    expect(report, contains('Resumo:'));
    expect(report, isNot(contains(secretUser)));
    expect(report, isNot(contains(secretPass)));
    expect(report, isNot(contains('127.0.0.1')));
  });

  test('conta recusada para o teste sem mostrar credenciais', () async {
    HttpOverrides.global = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((r) async {
      r.response.write(
        jsonEncode({
          'user_info': {'auth': 0},
        }),
      );
      await r.response.close();
    });
    final client = XtreamClient(
      server: 'http://127.0.0.1:${server.port}',
      username: secretUser,
      password: secretPass,
    );
    addTearDown(client.close);
    final run = SourceDiagnostics(client);
    await run.run(() {});
    expect(run.steps, hasLength(1));
    expect(run.steps.single.error, isNotNull);
    expect(run.steps.single.error, isNot(contains(secretPass)));
  });

  test('resumo aponta o servidor quando é a maior espera', () {
    final slow = DiagnosticStep('Filmes: catálogo completo')
      ..total = const Duration(seconds: 9)
      ..server = const Duration(seconds: 8)
      ..transfer = const Duration(milliseconds: 500)
      ..bytes = 4 * 1024 * 1024
      ..done = true;
    final video = DiagnosticStep('Abrir um canal', video: true)
      ..total = const Duration(seconds: 5)
      ..server = const Duration(seconds: 4)
      ..mbps = 2
      ..done = true;
    final notes = diagnosticVerdict([slow, video]);
    expect(notes.first, contains('servidor'));
    expect(notes.any((n) => n.contains('primeiro bloco')), isTrue);
    expect(notes.any((n) => n.contains('curto para HD')), isTrue);
  });

  testWidgets('ecrã corre o teste e mostra o resumo', (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: SourceTestScreen(
          store: MemoryStore(const [
            SavedSource(
              name: 'Principal',
              server: 'http://exemplo.invalid',
              username: secretUser,
              password: secretPass,
            ),
          ]),
          clientFactory: (s) => FakeClient(),
          probe: (uri) async => const StreamProbeResult(
            headers: Duration(milliseconds: 300),
            firstByte: Duration(milliseconds: 400),
            reading: Duration(seconds: 1),
            bytes: 1024 * 1024,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('iniciar-teste')));
    await tester.pumpAndSettle();
    expect(find.text('Entrar na conta'), findsOneWidget);
    expect(find.text('Abrir um episódio'), findsOneWidget);
    expect(find.text('Resumo'), findsOneWidget);
    expect(find.byKey(const ValueKey('copiar-relatorio')), findsOneWidget);
    expect(find.textContaining(secretPass), findsNothing);
  });
}

class FakeClient extends XtreamClient {
  FakeClient()
    : super(server: 'http://exemplo.invalid', username: 'u', password: 'p');

  void _time(String action) => onTiming?.call(
    RequestTiming(
      action: action,
      server: const Duration(milliseconds: 200),
      transfer: const Duration(milliseconds: 50),
      decode: const Duration(milliseconds: 5),
      bytes: 1000,
    ),
  );

  @override
  Future<void> authenticate() async => _time('conta');

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async {
    _time('categorias');
    return const [XtreamCategory('1', 'Geral')];
  }

  @override
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async {
    _time('lista');
    return [XtreamItem(id: '1', name: 'A', kind: kind, extension: 'mp4')];
  }

  @override
  Future<Map<String, List<XtreamItem>>> episodes(String seriesId) async {
    _time('episodios');
    return {
      '1': const [
        XtreamItem(
          id: '2',
          name: 'E1',
          kind: XtreamKind.series,
          extension: 'mp4',
        ),
      ],
    };
  }
}
