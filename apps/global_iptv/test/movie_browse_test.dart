// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/movie_browse.dart';

XtreamItem _movie(String id, String name, String rating, int added) =>
    XtreamItem(
      id: id,
      name: name,
      kind: XtreamKind.movie,
      categoryId: '7',
      cover: '',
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
    expect(find.text('EM DESTAQUE'), findsOneWidget);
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
}
