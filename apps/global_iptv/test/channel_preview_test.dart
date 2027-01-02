// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/parental.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/channel_preview.dart';
import 'package:global_iptv/tv/poster_grid.dart';
import 'package:global_iptv/xtream_screen.dart';

class _Client extends XtreamClient {
  _Client()
    : super(server: 'https://example.invalid', username: 'u', password: 'p');

  @override
  Future<void> authenticate() async {}

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => const [
    XtreamCategory('1', '|PT| Notícias'),
  ];

  @override
  Future<Map<String, List<XtreamItem>>> episodes(String seriesId) async => {
    '1': [
      _item('21', 'Episódio 1', XtreamKind.series),
      _item('22', 'Episódio 2', XtreamKind.series),
    ],
  };

  @override
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async =>
      [_item('10', 'Canal Um', kind), _item('11', 'Canal Dois', kind)];

  static XtreamItem _item(String id, String name, XtreamKind kind) =>
      XtreamItem(
        id: id,
        name: name,
        kind: kind,
        categoryId: '1',
        extension: 'mp4',
      );
}

void main() {
  testWidgets('sem canal escolhido mostra o convite', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: PreviewPlaceholder())),
    );
    expect(find.text('Escolha um canal para pré-visualizar'), findsOneWidget);
  });

  testWidgets('ecrã largo: 1.º toque pré-visualiza, 2.º maximiza', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final played = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: XtreamScreen(
          parental: ParentalControl(),
          onPlay: (_, title, _) => played.add(title),
          clientFactory: (_, _, _) => _Client(),
          previewVideoBuilder: (_) =>
              const ColoredBox(key: Key('video-teste'), color: Colors.blue),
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

    expect(find.text('Escolha um canal para pré-visualizar'), findsOneWidget);
    await tester.tap(find.text('Canal Dois'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('video-teste')), findsOneWidget);
    expect(find.byKey(const ValueKey('previa-maximizar')), findsOneWidget);
    expect(find.text('Ecrã inteiro'), findsNothing);
    expect(played, isEmpty);

    // Segundo toque no mesmo canal: fecha a pré-visualização e abre o leitor.
    await tester.tap(find.widgetWithText(ListTile, 'Canal Dois'));
    await tester.pumpAndSettle();
    expect(played, ['Canal Dois']);
    expect(find.byKey(const Key('video-teste')), findsNothing);

    // Cliques repetidos durante a passagem: não abre outro leitor nem
    // outra pré-visualização (som a dobrar).
    await tester.tap(find.widgetWithText(ListTile, 'Canal Dois'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Canal Dois'));
    await tester.pumpAndSettle();
    expect(played, ['Canal Dois']);
    expect(find.byKey(const Key('video-teste')), findsNothing);
  });

  testWidgets('filmes: 1.º toque pré-visualiza, 2.º maximiza', (tester) async {
    final played = <String>[];
    await _open(tester, played);
    await tester.tap(find.text('Filmes').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('|PT| Notícias').first);
    await tester.pumpAndSettle();
    // Sem filme escolhido não há painel: o mosaico usa a largura toda.
    expect(find.text('Escolha um filme para pré-visualizar'), findsNothing);
    final wideGrid = tester.getSize(find.byType(PosterGrid)).width;
    await tester.tap(find.text('Canal Um').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('video-teste')), findsOneWidget);
    expect(find.byKey(const ValueKey('previa-maximizar')), findsOneWidget);
    expect(find.text('Ecrã inteiro'), findsNothing);
    expect(find.byKey(const ValueKey('previa-info')), findsOneWidget);
    expect(tester.getSize(find.byType(PosterGrid)).width, lessThan(wideGrid));
    expect(played, isEmpty);

    // "Fechar": para o vídeo e o mosaico volta a ocupar tudo.
    await tester.tap(find.byKey(const ValueKey('previa-fechar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('video-teste')), findsNothing);
    expect(tester.getSize(find.byType(PosterGrid)).width, wideGrid);
    await tester.tap(find.text('Canal Um').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('video-teste')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('previa-maximizar')));
    await tester.pumpAndSettle();
    expect(played, ['Canal Um']);
    expect(find.byKey(const Key('video-teste')), findsNothing);
  });

  testWidgets('séries: episódio pré-visualizado ao lado da lista', (
    tester,
  ) async {
    final played = <String>[];
    await _open(tester, played);
    await tester.tap(find.text('Séries').first);
    await tester.pumpAndSettle();
    // Séries abrem com destaque e filas; a barra lateral escolhe a categoria.
    expect(find.textContaining('Em destaque'), findsOneWidget);
    await tester.tap(find.text('|PT| Notícias').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Canal Um').first);
    await tester.pumpAndSettle();

    expect(
      find.text('Escolha um episódio para pré-visualizar'),
      findsOneWidget,
    );
    await tester.tap(find.text('Episódio 2'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('video-teste')), findsOneWidget);
    expect(played, isEmpty);

    await tester.tap(find.widgetWithText(ListTile, 'Episódio 2'));
    await tester.pumpAndSettle();
    expect(played, ['Episódio 2']);
  });
}

Future<void> _open(WidgetTester tester, List<String> played) async {
  FlutterSecureStorage.setMockInitialValues({});
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: XtreamScreen(
        parental: ParentalControl(),
        onPlay: (_, title, _) => played.add(title),
        clientFactory: (_, _, _) => _Client(),
        previewVideoBuilder: (_) =>
            const ColoredBox(key: Key('video-teste'), color: Colors.blue),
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
