// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/movie_browse.dart';

XtreamItem _movie(
  String id,
  String name,
  String rating,
  int added, {
  String category = '7',
  String cover = '',
}) => XtreamItem(
  id: id,
  name: name,
  kind: XtreamKind.movie,
  categoryId: category,
  cover: cover,
  rating: rating,
  added: added,
  extension: 'mp4',
);

void main() {
  final items = [
    _movie('1', 'Filme antigo', '8.0', 100),
    _movie('2', 'Filme novo', '7.5', 300),
    _movie('3', 'Filme fraco', '3.0', 400),
    _movie('4', 'Filme quatro', '6.1', 50),
    _movie('5', 'Filme cinco', '6.8', 60),
  ];

  test('destaque: recente e bem avaliado', () {
    expect(
      pickFeatured(items, now: DateTime(2026))?.name,
      isNot('Filme fraco'),
    );
    expect(pickFeatured(const []), isNull);
  });

  test('VodInfo lê o get_vod_info do Xtream', () {
    final info = VodInfo.fromJson({
      'info': {
        'plot': 'Uma história.',
        'genre': 'Drama',
        'youtube_trailer': 'abc123',
        'backdrop_path': ['https://img.example.invalid/b.jpg'],
      },
    });
    expect(info.plot, 'Uma história.');
    expect(info.genre, 'Drama');
    expect(info.trailerUrl.toString(), contains('abc123'));
  });

  testWidgets('filas: Novidades, Mais bem avaliados e por categoria', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final played = <String>[];
    final details = <String>[];
    final categories = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MovieBrowse(
            items: Future.value(items),
            groups: const [XtreamCategory('7', '|PT| Drama')],
            onPlay: (i) => played.add(i.name),
            onDetails: (i) => details.add(i.name),
            onCategory: categories.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('EM DESTAQUE'), findsOneWidget);
    expect(find.text('Novidades'), findsOneWidget);
    expect(find.text('Mais bem avaliados'), findsOneWidget);
    expect(find.text('|PT| Drama'), findsOneWidget);

    await tester.tap(find.text('Ver').first);
    await tester.pump();
    expect(played, hasLength(1));
    await tester.tap(find.text('Mais informações'));
    await tester.pump();
    expect(details, hasLength(1));
  });

  test('destaques: com capa, categorias diferentes, gosto conta', () {
    const img = 'https://img.example.invalid/c.jpg';
    final pool = [
      _movie('a', 'Ação 1', '8.0', 900, category: '1', cover: img),
      _movie('b', 'Ação 2', '8.1', 950, category: '1', cover: img),
      _movie('c', 'Drama', '7.0', 800, category: '2', cover: img),
      _movie('d', 'Comédia', '6.5', 700, category: '3', cover: img),
      _movie('e', 'Sem capa', '9.9', 999, category: '4'),
      _movie('f', 'Fraco', '2.0', 990, category: '5', cover: img),
    ];
    final picks = pickFeaturedList(pool, now: DateTime(2026), count: 3);
    expect(picks, hasLength(3));
    expect(picks.map((i) => i.categoryId).toSet(), hasLength(3));
    expect(picks.map((i) => i.name), isNot(contains('Sem capa')));
    expect(picks.map((i) => i.name), isNot(contains('Fraco')));
    // Quem vê comédias tem a comédia entre os destaques, mesmo com nota
    // mais baixa.
    final liked = pickFeaturedList(
      pool,
      now: DateTime(2026),
      count: 2,
      likedCategories: {'3'},
    );
    expect(liked.map((i) => i.name), contains('Comédia'));
    // Já visto quase todo: sai dos destaques.
    final seen = pickFeaturedList(
      pool,
      now: DateTime(2026),
      count: 4,
      progressOf: (i) => i.id == 'c' ? 0.95 : null,
    );
    expect(seen.map((i) => i.name), isNot(contains('Drama')));
  });

  testWidgets('destaque roda, tem trailer e mantém o foco ao trocar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const img = 'https://img.example.invalid/c.jpg';
    final trailers = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MovieBrowse(
            items: Future.value([
              _movie('a', 'Primeiro', '8.0', 900, category: '1', cover: img),
              _movie('b', 'Segundo', '7.9', 800, category: '2', cover: img),
            ]),
            groups: const [],
            rotate: const Duration(seconds: 5),
            // O início dos destaques roda por dia: os dois têm trailer
            // para o teste não depender da data.
            loadInfo: (item) async => VodInfo(trailer: 'abc123'),
            openTrailer: (url) async => trailers.add(url),
            onPlay: (_) {},
            onDetails: (_) {},
            onCategory: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('1 / 2'), findsOneWidget);
    final heroTitles = ['Primeiro', 'Segundo'].where(
      (t) => find
          .descendant(of: find.byType(FeaturedHero), matching: find.text(t))
          .evaluate()
          .isNotEmpty,
    );
    expect(heroTitles, hasLength(1));
    await tester.tap(find.byKey(const ValueKey('destaque-trailer')));
    expect(trailers.single.toString(), contains('abc'));

    // Passa sozinho ao seguinte.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 / 2'), findsOneWidget);
    // Sem trailer no catálogo o botão continua (procura no TMDB/YouTube).
    expect(find.byKey(const ValueKey('destaque-trailer')), findsOneWidget);

    // Com o comando no botão "seguinte": troca, o foco fica lá e deixa de
    // rodar sozinho enquanto escolhe.
    final next = find.byKey(const ValueKey('destaque-seguinte'));
    Focus.of(
      tester.element(find.descendant(of: next, matching: find.byType(Icon))),
    ).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.textContaining('1 / 2'), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(
      find.ancestor(
        of: find.byElementPredicate((e) => identical(e, focused)),
        matching: next,
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 / 2'), findsOneWidget);
  });
}
