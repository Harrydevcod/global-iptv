// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/category_info.dart';
import 'package:global_iptv/core/parental.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/xtream_screen.dart';

void main() {
  test('muitos formatos de país', () {
    const cases = {
      '|PT| Desporto': 'Portugal',
      '[BR] Filmes': 'Brasil',
      'UK ┃ Sky Sports': 'Reino Unido',
      'FR - Info': 'França',
      'DE: Bundesliga': 'Alemanha',
      'EX-YU | Sport': 'Balcãs (ex-Jugoslávia)',
      'AR | MBC': 'Mundo árabe',
      'ARG: Futbol': 'Argentina',
      'LATINO | Novelas': 'América Latina',
      'Canais (ES)': 'Espanha',
      'FRANCE SPORTS': 'França',
      'Cabo Verde - TCV': 'Cabo Verde',
      '🇳🇬 Nollywood': 'Nigéria',
      'Africa Movies': 'África',
      'South Africa | News': 'África do Sul',
      'IN | Hindi': 'Índia',
      'Arabic News': 'Mundo árabe',
      'TR | Ulusal': 'Turquia',
      '|4K| UHD': 'Outros',
      'VIP | Eventos': 'Outros',
      '24/7 Séries': 'Outros',
    };
    for (final entry in cases.entries) {
      expect(countryForCategory(entry.key), entry.value, reason: entry.key);
    }
  });

  test('nome limpo e ordem dos países', () {
    expect(cleanCategoryName('|PT| Desporto'), 'Desporto');
    expect(cleanCategoryName('UK ┃ Sky Sports'), 'Sky Sports');
    expect(cleanCategoryName('Desporto Portugal'), 'Desporto Portugal');
    final names = [
      'França',
      'Outros',
      'Brasil',
      'Angola',
      'Cabo Verde',
      'Japão',
    ]..sort(compareCountries);
    expect(names, [
      'Cabo Verde',
      'Brasil',
      'Angola',
      'França',
      'Japão',
      'Outros',
    ]);
  });

  test('tipo de conteúdo', () {
    expect(categoryGenre('|PT| Desporto'), CategoryGenre.sports);
    expect(categoryGenre('UK | Sky Sports'), CategoryGenre.sports);
    expect(categoryGenre('BR: Notícias'), CategoryGenre.news);
    expect(categoryGenre('FR | Enfants'), CategoryGenre.kids);
    expect(categoryGenre('|BR| Novelas'), CategoryGenre.series);
    expect(categoryGenre('ES | Cine'), CategoryGenre.movies);
    expect(categoryGenre('|PT| Nacionais'), CategoryGenre.general);
    expect(categoryGenre('XXX Adultos'), CategoryGenre.adult);
    expect(categoryGenre('Serie A'), CategoryGenre.sports);
    expect(categoryGenre('Miscelânea'), CategoryGenre.other);
  });

  testWidgets('barra lateral: regiões e agrupar por tipo', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1600, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: XtreamScreen(
          parental: ParentalControl(),
          onPlay: (_, _, _) {},
          clientFactory: (_, _, _) => _ManyCountries(),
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
    await tester.tap(find.text('TV em direto').first);
    await tester.pumpAndSettle();

    // Mais de 8 países: títulos de região e selos.
    expect(find.text('LUSÓFONOS'), findsOneWidget);
    expect(find.text('EUROPA'), findsOneWidget);
    expect(find.text('Cabo Verde (1)'), findsOneWidget);
    await tester.tap(find.text('Portugal (2)'));
    await tester.pumpAndSettle();
    // Dentro do país, sem o código repetido.
    expect(find.text('Desporto'), findsOneWidget);

    await tester.tap(find.text('Tipos'));
    await tester.pumpAndSettle();
    expect(find.text('Desporto (4)'), findsOneWidget);
    await tester.tap(find.text('Desporto (4)'));
    await tester.pumpAndSettle();
    expect(find.text('UK | Sky Sports'), findsOneWidget);
  });
}

class _ManyCountries extends XtreamClient {
  _ManyCountries()
    : super(server: 'https://example.invalid', username: 'u', password: 'p');

  @override
  Future<void> authenticate() async {}

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => const [
    XtreamCategory('1', '|PT| Desporto'),
    XtreamCategory('2', '|PT| Notícias'),
    XtreamCategory('3', 'CV | Nacionais'),
    XtreamCategory('4', 'BR: Esportes'),
    XtreamCategory('5', 'UK | Sky Sports'),
    XtreamCategory('6', 'FR | Info'),
    XtreamCategory('7', 'DE | Bundesliga'),
    XtreamCategory('8', 'ES | Cine'),
    XtreamCategory('9', 'IT | Notizie'),
    XtreamCategory('10', 'NG | Nollywood'),
    XtreamCategory('11', 'AR | MBC'),
  ];

  @override
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async =>
      [];
}
