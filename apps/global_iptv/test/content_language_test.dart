import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/content_language.dart';
import 'package:global_iptv/core/trailer_finder.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/subtitles/subtitle_providers.dart';
import 'package:global_iptv/subtitles/subtitle_settings.dart';

const film = XtreamItem(
  id: '7',
  name: '|EN| The Long Road (2021) [4K]',
  kind: XtreamKind.movie,
  categoryId: '1',
  cover: '',
  rating: '7',
);

Future<VodInfo> base(XtreamItem _) async => VodInfo.fromJson({
  'info': {'plot': 'A long journey home.', 'genre': 'Drama'},
});

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('TMDB: título, descrição e géneros na língua escolhida', () async {
    final asked = <Uri>[];
    final lang = ContentLanguage(
      keys: TrailerFinder()..tmdbKey = 'k',
      ai: SubtitleSettings(),
      http: (url) async {
        asked.add(url);
        if (url.path.contains('/search/')) {
          return jsonEncode({
            'results': [
              {'id': 42},
            ],
          });
        }
        return jsonEncode({
          'title': 'O Longo Caminho',
          'overview': 'Uma longa viagem para casa.',
          'genres': [
            {'name': 'Drama'},
            {'name': 'Aventura'},
          ],
        });
      },
    );
    final info = await lang.wrap(base)(film);
    expect(info.title, 'O Longo Caminho');
    expect(info.plot, 'Uma longa viagem para casa.');
    expect(info.genre, 'Drama, Aventura');
    expect(asked.first.queryParameters['query'], 'The Long Road');
    expect(asked.first.queryParameters['language'], 'pt-PT');
    expect(asked.last.path, '/3/movie/42');
  });

  test('sem TMDB: a IA traduz a descrição; o título fica', () async {
    final ai = SubtitleSettings()..aiKey = 'x';
    final lang = ContentLanguage(
      keys: TrailerFinder(),
      ai: ai,
      aiHttp: (method, url, {headers = const {}, body}) async =>
          SubtitleHttpReply(
            200,
            Uint8List.fromList(
              utf8.encode(
                jsonEncode({
                  'choices': [
                    {
                      'message': {'content': '["Une longue route."]'},
                    },
                  ],
                }),
              ),
            ),
          ),
    )..code = 'fr-FR';
    final info = await lang.wrap(base)(film);
    expect(info.plot, 'Une longue route.');
    expect(info.title, isEmpty);
  });

  test('Original ou sem chaves: fica como vem do fornecedor', () async {
    final none = ContentLanguage(keys: TrailerFinder(), ai: SubtitleSettings());
    expect((await none.wrap(base)(film)).plot, 'A long journey home.');
    final original = ContentLanguage(
      keys: TrailerFinder()..tmdbKey = 'k',
      ai: SubtitleSettings(),
      http: (_) async => throw StateError('não devia pedir'),
    )..code = '';
    expect((await original.wrap(base)(film)).plot, 'A long journey home.');
  });
}
