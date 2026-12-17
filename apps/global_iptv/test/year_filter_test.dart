// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/parental.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/year_filter.dart';
import 'package:global_iptv/xtream_screen.dart';

class _Client extends XtreamClient {
  _Client()
    : super(server: 'https://example.invalid', username: 'u', password: 'p');

  @override
  Future<void> authenticate() async {}

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => const [
    XtreamCategory('7', '|PT| Documentários'),
  ];

  @override
  Future<List<XtreamItem>> load(
    XtreamKind kind, {
    String? categoryId,
  }) async => [
    for (final (id, name, year) in [
      ('1', 'Oceanos', 2024),
      ('2', 'Vulcões', 2012),
      ('3', 'Savana', 1985),
    ])
      XtreamItem(id: id, name: name, kind: kind, categoryId: '7', year: year),
  ];
}

void main() {
  test('ano de lançamento: campos do painel ou nome', () {
    expect(releaseYearOf({'year': '2021'}, 'X'), 2021);
    expect(releaseYearOf({'releaseDate': '2019-05-02'}, 'X'), 2019);
    expect(releaseYearOf({'release_date': '03/11/2008'}, 'X'), 2008);
    expect(releaseYearOf({}, 'Duna (2021)'), 2021);
    expect(releaseYearOf({}, '|PT| Tubarão - 1975'), 1975);
    expect(releaseYearOf({}, 'Blade Runner 2049'), 0);
    expect(releaseYearOf({'year': '0'}, 'Sem ano'), 0);
    expect(releaseYearOf({'year': '3021'}, 'X'), 0);
  });

  test('opções: últimos 6 anos e depois décadas', () {
    final r = yearRanges(DateTime(2026, 12, 17));
    expect(r.take(7).map((e) => e.label), [
      '2026',
      '2025',
      '2024',
      '2023',
      '2022',
      '2021',
      '2020',
    ]);
    expect(r.map((e) => e.label), containsAll(['2010–2019', '1990–1999']));
    expect(r.last.label, 'Antes de 1990');
    expect(r.where((e) => e.matches(2015)).length, 1);
  });

  testWidgets('filtro de ano mostra só os títulos desse ano', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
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
    await tester.tap(find.text('|PT| Documentários').first);
    await tester.pumpAndSettle();
    expect(find.text('Vulcões'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('filtro-ano')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ano-2024')));
    await tester.pumpAndSettle();
    expect(find.text('Oceanos'), findsOneWidget);
    expect(find.text('Vulcões'), findsNothing);
    expect(find.text('Ano: 2024'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('filtro-ano')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ano-Antes de 1990')));
    await tester.pumpAndSettle();
    expect(find.text('Savana'), findsOneWidget);
    expect(find.text('Oceanos'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filtro-ano')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ano-todos')));
    await tester.pumpAndSettle();
    expect(find.text('Ano: Todos'), findsOneWidget);
    expect(find.text('Vulcões'), findsOneWidget);
  });
}
