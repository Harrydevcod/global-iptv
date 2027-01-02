import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/trailer_finder.dart';
import 'package:global_iptv/core/trailer_source.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/trailer_screen.dart';

void main() {
  test('id do YouTube em vários formatos', () {
    const id = 'dQw4w9WgXcQ';
    for (final raw in [
      id,
      'https://www.youtube.com/watch?v=$id',
      'https://youtu.be/$id',
      'https://www.youtube.com/embed/$id',
      'https://m.youtube.com/shorts/$id',
    ]) {
      expect(youtubeIdOf(raw), id, reason: raw);
    }
    expect(youtubeIdOf('https://vimeo.com/123'), isNull);
    expect(youtubeIdOf('<script>'), isNull);
  });

  test('página do leitor leva o id e recusa ids estranhos', () {
    expect(trailerEmbedHtml('dQw4w9WgXcQ'), contains("videoId: 'dQw4w9WgXcQ'"));
    expect(() => trailerEmbedHtml("x'); alert(1); //"), throwsArgumentError);
  });

  test('nome limpo e pesquisa do YouTube', () {
    expect(trailerSearchName('|PT| Duna (2021) [4K]'), 'Duna');
    expect(trailerSearchName('EN - Oppenheimer - 2023'), 'Oppenheimer');
    final url = youtubeSearchUrl(
      const XtreamItem(
        id: '1',
        name: '|PT| Duna (2021)',
        kind: XtreamKind.movie,
        year: 2021,
      ),
    );
    expect(url.host, 'm.youtube.com');
    expect(url.queryParameters['search_query'], 'Duna 2021 trailer');
  });

  test(
    'TMDB: escolhe o trailer oficial em português; sem chave, nada',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final asked = <Uri>[];
      final finder = TrailerFinder(
        http: (url) async {
          asked.add(url);
          if (url.path.startsWith('/3/search/movie')) {
            return jsonEncode({
              'results': [
                {'id': 438631},
              ],
            });
          }
          return jsonEncode({
            'results': [
              {'site': 'YouTube', 'key': 'teaserEN001', 'type': 'Teaser'},
              {
                'site': 'YouTube',
                'key': 'trailerPT01',
                'type': 'Trailer',
                'official': true,
                'iso_639_1': 'pt',
              },
              {'site': 'Vimeo', 'key': 'x', 'type': 'Trailer'},
            ],
          });
        },
      );
      await finder.load();
      const item = XtreamItem(
        id: '1',
        name: 'Duna (2021)',
        kind: XtreamKind.movie,
        year: 2021,
      );
      expect(await finder.find(item), isNull);
      expect(asked, isEmpty);

      finder.tmdbKey = 'chave';
      await finder.save();
      final url = await finder.find(item);
      expect(youtubeIdOf(url.toString()), 'trailerPT01');
      expect(asked.first.queryParameters['query'], 'Duna');
      expect(asked.first.queryParameters['year'], '2021');
    },
  );

  Widget app(Future<void> Function(BuildContext) open) => MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => open(context),
          child: const Text('abrir'),
        ),
      ),
    ),
  );

  testWidgets('recolhido por defeito; pode passar a ecrã inteiro', (
    tester,
  ) async {
    final sent = <String>[];
    Widget view(
      TrailerContent content,
      void Function(String) onError,
      void Function(TrailerCommand) onReady,
    ) {
      onReady(sent.add);
      return Placeholder(key: ValueKey('leitor-${content.html != null}'));
    }

    await tester.pumpWidget(
      app(
        (context) => showTrailer(
          context,
          Uri.parse('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
          title: 'Maré Alta',
          mode: TrailerMode.compact,
          viewBuilder: view,
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trailer-recolhido')), findsOneWidget);
    expect(find.byKey(const ValueKey('leitor-true')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(sent, ['toggle()', 'jump(10)']);

    await tester.tap(find.byKey(const ValueKey('trailer-tamanho')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trailer-recolhido')), findsNothing);
    expect(find.text('Trailer   Maré Alta'), findsOneWidget);
    expect(find.byType(Scaffold), findsWidgets);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('sem trailer: pesquisa do YouTube dentro da app', (tester) async {
    TrailerContent? shown;
    await tester.pumpWidget(
      app(
        (context) => showTrailer(
          context,
          Uri.parse('https://m.youtube.com/results?search_query=Duna+trailer'),
          title: 'Duna',
          mode: TrailerMode.fullscreen,
          viewBuilder: (content, onError, onReady) {
            shown = content;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(shown?.page?.host, 'm.youtube.com');
    expect(shown?.html, isNull);
    expect(find.textContaining('pesquisa no YouTube'), findsOneWidget);
  });

  testWidgets('se o YouTube recusar, oferece abrir fora', (tester) async {
    late void Function(String) error;
    await tester.pumpWidget(
      app(
        (context) => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => TrailerScreen(
              url: Uri.parse('https://youtu.be/dQw4w9WgXcQ'),
              viewBuilder: (content, onError, onReady) {
                error = onError;
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    error('O dono deste trailer não deixa vê-lo fora do YouTube.');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trailer-youtube')), findsOneWidget);
  });

  testWidgets('endereço que não é do YouTube mostra o aviso', (tester) async {
    await tester.pumpWidget(
      app(
        (context) => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) =>
                TrailerScreen(url: Uri.parse('https://vimeo.com/1')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trailer-erro')), findsOneWidget);
  });

  testWidgets('botões por cima do vídeo escondem-se e voltam ao mexer', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        (context) => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => TrailerScreen(
              url: Uri.parse('https://youtu.be/dQw4w9WgXcQ'),
              onToggleSize: () {},
              viewBuilder: (_, _, _) => const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    double opacity() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.byKey(const ValueKey('trailer-fechar')),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;
    expect(opacity(), 1);
    expect(find.byKey(const ValueKey('trailer-tamanho')), findsOneWidget);
    expect(find.byKey(const ValueKey('trailer-fechar-canto')), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(opacity(), 0);
    await tester.tapAt(const Offset(400, 300));
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });
}
