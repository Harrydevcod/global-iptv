// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/poster_grid.dart';

void main() {
  test('capas: só HTTP/HTTPS e iniciais de reserva', () {
    expect(posterUrl('https://img.example.invalid/a.jpg'), isNotNull);
    expect(posterUrl('  http://img.example.invalid/a.jpg '), isNotNull);
    expect(posterUrl(''), isNull);
    expect(posterUrl('javascript:alert(1)'), isNull);
    expect(posterUrl('/img/a.jpg'), isNull);
    expect(posterInitials('Casa de Papel'), 'CD');
    expect(posterInitials('|PT| Ária'), 'PÁ');
    expect(posterInitials('---'), '?');
  });

  test('mosaico por defeito; a escolha fica guardada', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = CatalogViewPrefs();
    await prefs.load();
    expect(prefs.mosaic, isTrue);
    await prefs.setMosaic(false);
    final again = CatalogViewPrefs();
    await again.load();
    expect(again.mosaic, isFalse);
  });

  testWidgets('mosaico mostra títulos, nota e abre ao tocar', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final titles = ['Filme A', 'Filme B', 'Série C'];
    int? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PosterGrid(
            count: titles.length,
            titleOf: (i) => titles[i],
            imageOf: (i) => '', // sem capa: usa as iniciais
            ratingOf: (i) => i == 0 ? '7.4' : '',
            onOpen: (i) => opened = i,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Filme B'), findsOneWidget);
    expect(find.text('★ 7.4'), findsOneWidget);
    expect(find.text('SC'), findsOneWidget);
    await tester.tap(find.text('Série C'));
    await tester.pumpAndSettle();
    expect(opened, 2);
  });
}
