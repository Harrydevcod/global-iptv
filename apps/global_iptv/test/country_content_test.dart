// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/featured_prefs.dart';
import 'package:global_iptv/core/parental.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/xtream_screen.dart';

class _Client extends XtreamClient {
  _Client()
    : super(server: 'https://example.invalid', username: 'u', password: 'p');

  @override
  Future<void> authenticate() async {}

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => const [
    XtreamCategory('7', '|PT| Ação'),
    XtreamCategory('8', '|US| Action'),
  ];

  @override
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async =>
      [
        XtreamItem(id: '1', name: 'Filme PT', kind: kind, categoryId: '7'),
        XtreamItem(id: '2', name: 'Movie US', kind: kind, categoryId: '8'),
      ];
}

void main() {
  testWidgets('países de Definições limitam Filmes; chip mostra todos', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.runAsync(
      () => featuredPrefs.setCountries({'PT'}, limitContent: true),
    );
    addTearDown(() => featuredPrefs.setCountries({}));
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: XtreamScreen(
          parental: ParentalControl(),
          onPlay: (_, _, _) {},
          clientFactory: (_, _, _) => _Client(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).at(1),
      'https://example.invalid',
    );
    await tester.enterText(find.byType(TextField).at(2), 'u');
    await tester.enterText(find.byType(TextField).at(3), 'p');
    await tester.ensureVisible(find.text('Ligar'));
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filmes'));
    await tester.pumpAndSettle();

    expect(find.text('|PT| Ação'), findsWidgets);
    expect(find.text('|US| Action'), findsNothing);
    await tester.tap(find.text('Todas as categorias').first);
    await tester.pumpAndSettle();
    expect(find.text('Filme PT'), findsWidgets);
    expect(find.text('Movie US'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('meus-paises')).first);
    await tester.pumpAndSettle();
    expect(find.text('Todos os países'), findsWidgets);
    // Os dois países voltam à barra lateral e à contagem.
    expect(find.text('Estados Unidos (1)'), findsOneWidget);
    expect(find.text('2 filmes'), findsOneWidget);
  });
}
