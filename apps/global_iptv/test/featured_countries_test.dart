// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/featured_prefs.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/featured_countries_dialog.dart';
import 'package:global_iptv/tv/movie_browse.dart';

XtreamItem movie(String id, String cat, String rating) => XtreamItem(
  id: id,
  name: 'Filme $id',
  kind: XtreamKind.movie,
  categoryId: cat,
  cover: 'http://img/$id.jpg',
  rating: rating,
);

void main() {
  test('destaques só das categorias escolhidas (ou todos se vazio)', () {
    final items = [
      movie('1', 'us', '9'),
      movie('2', 'us', '8.5'),
      movie('3', 'pt', '6'),
      movie('4', 'br', '7'),
    ];
    final pt = pickFeaturedList(items, preferredCategories: {'pt'});
    expect(pt.map((i) => i.id), ['3']);
    final lus = pickFeaturedList(items, preferredCategories: {'pt', 'br'});
    expect(lus.map((i) => i.id).toSet(), {'3', '4'});
    // País sem títulos: não fica sem destaques.
    final none = pickFeaturedList(items, preferredCategories: {'fr'});
    expect(none, isNotEmpty);
    expect(pickFeaturedList(items).length, 4);
  });

  test('etiqueta da escolha', () {
    expect(featuredCountriesLabel({}), startsWith('Automático'));
    expect(featuredCountriesLabel({'PT', 'BR'}), 'Brasil, Portugal');
  });

  testWidgets('escolher Portugal guarda no perfil e avisa quem ouve', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var changes = 0;
    void count() => changes++;
    featuredPrefs.addListener(count);
    addTearDown(() => featuredPrefs.removeListener(count));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => editFeaturedCountries(context),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('destaques-pesquisa')),
      'portu',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('destaques-PT')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('destaques-guardar')));
    await tester.pumpAndSettle();
    expect(featuredPrefs.countries, {'PT'});
    expect(changes, 1);

    final again = FeaturedPrefs();
    await again.load();
    expect(again.countries, {'PT'});
    await featuredPrefs.setCountries({});
  });
}
