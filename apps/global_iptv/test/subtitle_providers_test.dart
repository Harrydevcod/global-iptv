import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/subtitles/subtitle_providers.dart';

const _srt = '1\n00:00:01,000 --> 00:00:02,000\nOlá\n';

SubtitleHttpReply _json(Object data) =>
    SubtitleHttpReply(200, Uint8List.fromList(utf8.encode(jsonEncode(data))));

void main() {
  test('título do catálogo → pesquisa limpa', () {
    final movie = SubtitleQuery.fromTitle('|PT| O Gladiador (2000) [1080p]');
    expect(movie.title, 'O Gladiador');
    expect(movie.year, 2000);
    expect(movie.season, isNull);

    for (final (raw, title) in [
      ('EN - Gladiator (2000)', 'Gladiator'),
      ('PT-BR | O Gladiador', 'O Gladiador'),
      ('|EN| Gladiator', 'Gladiator'),
      ('EN: Gladiator', 'Gladiator'),
      ('4K-EN - Dune', 'Dune'),
      ('Gladiator - VOSTFR', 'Gladiator'),
      ('Gladiator EN 1080p', 'Gladiator'),
      ('FR | MULTI - Amélie', 'Amélie'),
      ('IT - Gomorra (2008)', 'Gomorra'),
      ('IT Gomorra', 'Gomorra'),
      ('IT: Capítulo Dois (2019)', 'IT Capítulo Dois'),
      ('La vita è bella IT', 'La vita è bella'),
      ('Up: Altamente', 'Up Altamente'),
    ]) {
      expect(SubtitleQuery.fromTitle(raw).title, title, reason: raw);
    }
    final ep = SubtitleQuery.fromTitle('La.Casa.de.Papel.S02E05.720p');
    expect(ep.title, 'La Casa de Papel');
    expect(ep.season, 2);
    expect(ep.episode, 5);
  });

  test('OpenSubtitles: procura e descarrega com a chave', () async {
    final calls = <String>[];
    Future<SubtitleHttpReply> http(
      String method,
      Uri url, {
      Map<String, String> headers = const {},
      Object? body,
    }) async {
      calls.add('$method ${url.host}${url.path}');
      if (url.path.endsWith('/subtitles')) {
        expect(headers['Api-Key'], 'k1');
        expect(url.queryParameters['query'], 'o gladiador');
        expect(url.queryParameters['languages'], 'en,pt-pt');
        return _json({
          'data': [
            {
              'attributes': {
                'language': 'pt-PT',
                'release': 'Gladiator.2000.BluRay',
                'download_count': 900,
                'files': [
                  {'file_id': 77, 'file_name': 'g.srt'},
                ],
              },
            },
          ],
        });
      }
      if (url.path.endsWith('/download')) {
        expect(body, {'file_id': 77});
        return _json({'link': 'https://dl.example.org/g.srt', 'remaining': 4});
      }
      return SubtitleHttpReply(200, Uint8List.fromList(utf8.encode(_srt)));
    }

    final provider = OpenSubtitlesProvider(apiKey: 'k1', http: http);
    final results = await provider.search(
      const SubtitleQuery(title: 'O Gladiador', languages: ['pt-pt', 'en']),
    );
    expect(results.single.name, 'Gladiator.2000.BluRay');
    expect(results.single.downloads, 900);
    final doc = await provider.download(results.single);
    expect(doc.cues.single.text, 'Olá');
    expect(doc.language, 'pt-PT');
    expect(calls.last, 'GET dl.example.org/g.srt');
  });

  test('OpenSubtitles: chave recusada dá mensagem clara', () async {
    final provider = OpenSubtitlesProvider(
      apiKey: 'x',
      http: (m, u, {headers = const {}, body}) async =>
          SubtitleHttpReply(401, Uint8List(0)),
    );
    expect(
      () => provider.search(const SubtitleQuery(title: 'a')),
      throwsA(
        isA<SubtitleProviderException>().having(
          (e) => e.message,
          'message',
          contains('chave'),
        ),
      ),
    );
  });

  test('SubDL: série, idiomas e .zip descompactado', () async {
    final zip = ZipEncoder().encode(
      Archive()
        ..addFile(ArchiveFile.bytes('leia.txt', utf8.encode('x')))
        ..addFile(ArchiveFile.bytes('pasta/ep5.pt.srt', utf8.encode(_srt))),
    );
    Future<SubtitleHttpReply> http(
      String method,
      Uri url, {
      Map<String, String> headers = const {},
      Object? body,
    }) async {
      if (url.host == 'api.subdl.com') {
        expect(url.queryParameters['type'], 'tv');
        expect(url.queryParameters['season_number'], '2');
        expect(url.queryParameters['languages'], 'BR_PT,EN');
        return _json({
          'status': true,
          'subtitles': [
            {
              'release_name': 'Casa.S02E05',
              'lang': 'portuguese',
              'url': '/subtitle/1-2.zip',
            },
          ],
        });
      }
      expect(url.toString(), 'https://dl.subdl.com/subtitle/1-2.zip');
      return SubtitleHttpReply(200, Uint8List.fromList(zip));
    }

    final provider = SubDlProvider(apiKey: 'k', http: http);
    final results = await provider.search(
      const SubtitleQuery(
        title: 'Casa',
        season: 2,
        episode: 5,
        languages: ['pt-br', 'en'],
      ),
    );
    final doc = await provider.download(results.single);
    expect(doc.cues.single.text, 'Olá');
    expect(doc.label, 'Casa.S02E05 (portuguese)');
  });
}
