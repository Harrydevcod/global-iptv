import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/xtream.dart';

void main() {
  late HttpServer server;
  late XtreamClient client;
  String? lastCategory;
  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (request.uri.path.startsWith('/large/')) {
        request.response.write(
          '[{"stream_id":1,"name":"Canal grande","padding":"',
        );
        final chunk = 'x' * (1024 * 1024);
        for (var i = 0; i < 25; i++) {
          request.response.write(chunk);
        }
        request.response.write('"}]');
        await request.response.close();
        return;
      }
      final query = request.uri.queryParameters;
      final action = query['action'];
      if (action == 'get_vod_streams') lastCategory = query['category_id'];
      final Object response;
      if (query['username'] != 'a+b' || query['password'] != 'p&?') {
        response = {
          'user_info': {'auth': 0},
        };
      } else if (action == null) {
        response = {
          'user_info': {'auth': 1, 'status': 'Active'},
        };
      } else if (action == 'get_live_streams') {
        response = [
          {'stream_id': 12, 'name': 'Canal', 'category_id': '7'},
        ];
      } else if (action == 'get_live_categories') {
        response = [
          {'category_id': '7', 'category_name': '|PT| Nacionais'},
          {'category_id': '7', 'category_name': 'Duplicada'},
        ];
      } else if (action == 'get_vod_streams') {
        response = [
          {'stream_id': '34', 'name': 'Filme', 'container_extension': 'mkv'},
        ];
      } else if (action == 'get_series') {
        response = [
          {'series_id': 56, 'name': 'Série'},
        ];
      } else if (action == 'get_series_info') {
        response = {
          'episodes': {
            '1': [
              {
                'id': '78',
                'title': 'Episódio',
                'container_extension': 'mp4',
                'episode_num': '3',
                'info': {
                  'plot': 'Sinopse do episódio.',
                  'movie_image': 'https://img.example/78.jpg',
                },
              },
            ],
          },
        };
      } else {
        response = [];
      }
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });
    client = XtreamClient(
      server: 'http://127.0.0.1:${server.port}/api',
      username: 'a+b',
      password: 'p&?',
    );
  });
  tearDown(() async {
    client.close();
    await server.close(force: true);
  });

  test(
    'autentica, obtém três catálogos e abre episódios com credenciais codificadas',
    () async {
      await client.authenticate();
      final live = await client.load(XtreamKind.live);
      final films = await client.load(XtreamKind.movie);
      await client.load(XtreamKind.movie, categoryId: '42');
      expect(lastCategory, '42');
      final series = await client.load(XtreamKind.series);
      final episodes = await client.episodes(series.single.id);
      final first = episodes['1']!.single;
      expect(first.plot, 'Sinopse do episódio.');
      expect(first.cover, 'https://img.example/78.jpg');
      expect(first.episode, 3);
      expect(live.single.name, 'Canal');
      expect(live.single.categoryId, '7');
      final categories = await client.categories(XtreamKind.live);
      expect(categories.single.name, '|PT| Nacionais');
      expect(films.single.name, 'Filme');
      expect(client.stream(films.single).pathSegments, [
        'api',
        'movie',
        'a+b',
        'p&?',
        '34.mkv',
      ]);
      expect(client.stream(episodes['1']!.single).pathSegments.last, '78.mp4');
    },
  );

  test('aceita catálogo superior ao limite anterior de 24 MB', () async {
    final large = XtreamClient(
      server: 'http://127.0.0.1:${server.port}/large',
      username: 'teste',
      password: 'teste',
    );
    try {
      expect((await large.load(XtreamKind.live)).single.name, 'Canal grande');
    } finally {
      large.close();
    }
  });

  test(
    'país pelo prefixo ou pelo nome; categorias ambíguas ficam em Outros',
    () {
      expect(countryForCategory('|PT| Nacionais'), 'Portugal');
      expect(countryForCategory('BR: Esportes'), 'Brasil');
      expect(countryForCategory('PORTUGAL - Geral'), 'Portugal');
      expect(countryForCategory('Desporto Portugal'), 'Portugal');
      expect(countryForCategory('|4K| UHD'), 'Outros');
    },
  );

  test(
    'rejeita conta incorreta e endereço com credenciais embutidas',
    () async {
      final bad = XtreamClient(
        server: 'http://127.0.0.1:${server.port}',
        username: 'bad',
        password: 'bad',
      );
      await expectLater(bad.authenticate(), throwsA(isA<XtreamException>()));
      bad.close();
      expect(
        () => XtreamClient(
          server: 'https://user:pass@example.com',
          username: 'x',
          password: 'y',
        ),
        throwsA(isA<XtreamException>()),
      );
    },
  );
}
