// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/parental.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/xtream_screen.dart';

class _Client extends XtreamClient {
  _Client()
    : super(server: 'https://example.invalid', username: 'u', password: 'p');
  final requested = <String?>[];

  @override
  Future<void> authenticate() async {}

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => const [
    XtreamCategory('7', '|PT| Ação'),
    XtreamCategory('8', '|PT| Comédia'),
  ];

  @override
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async {
    requested.add(categoryId);
    return [
      XtreamItem(
        id: categoryId == '8' ? '2' : '1',
        name: categoryId == '8' ? 'Filme cómico' : 'Filme de ação',
        kind: kind,
        categoryId: categoryId ?? '7',
        cover: '',
        rating: '6.5',
      ),
    ];
  }
}

Future<void> _login(WidgetTester tester, _Client client) async {
  await tester.pumpWidget(
    MaterialApp(
      home: XtreamScreen(
        parental: ParentalControl(),
        onPlay: (_, _, _) {},
        clientFactory: (_, _, _) => client,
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
}

void main() {
  testWidgets('ecrã largo: categorias na barra lateral e filmes em mosaico', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Client();
    await _login(tester, client);
    await tester.tap(find.text('Filmes'));
    await tester.pumpAndSettle();

    // Barra lateral em vez do menu "Categoria".
    expect(find.text('Todas as categorias'), findsOneWidget);
    expect(find.text('|PT| Comédia'), findsOneWidget);
    expect(
      find.widgetWithText(DropdownButtonFormField<String>, 'Categoria'),
      findsNothing,
    );

    await tester.tap(find.text('|PT| Comédia'));
    await tester.pumpAndSettle();
    expect(client.requested.last, '8');
    // Mosaico por defeito: capa de reserva com as iniciais e a nota.
    expect(find.text('Filme cómico'), findsOneWidget);
    expect(find.text('FC'), findsOneWidget);
    expect(find.text('★ 6.5'), findsOneWidget);

    await tester.tap(find.text('Lista'));
    await tester.pumpAndSettle();
    expect(find.text('FC'), findsNothing);
    expect(find.widgetWithText(ListTile, 'Filme cómico'), findsOneWidget);
  });

  testWidgets('barra lateral: países abrem as categorias e pesquisa', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _TwoCountries();
    await _login(tester, client);
    await tester.tap(find.text('Filmes'));
    await tester.pumpAndSettle();

    // Países fechados: as categorias só aparecem ao abrir.
    expect(find.text('Brasil (1)'), findsOneWidget);
    expect(find.text('Portugal (2)'), findsOneWidget);
    expect(find.text('Novelas'), findsNothing);
    await tester.tap(find.text('Brasil (1)'));
    await tester.pumpAndSettle();
    // Dentro do país aparece sem o código.
    await tester.tap(find.text('Novelas'));
    await tester.pumpAndSettle();
    expect(client.requested.last, '9');
    expect(find.text('1 filme'), findsOneWidget);

    // Pesquisa no topo da barra lateral.
    expect(find.text('Pesquisar filmes'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'nada');
    await tester.pumpAndSettle();
    expect(find.text('0 filmes com "nada"'), findsOneWidget);
  });
}

class _TwoCountries extends _Client {
  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => const [
    XtreamCategory('7', '|PT| Ação'),
    XtreamCategory('8', '|PT| Comédia'),
    XtreamCategory('9', '|BR| Novelas'),
  ];
}
