// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/channel_preview.dart';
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
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async =>
      [
        XtreamItem(id: '10', name: 'Canal Um', kind: kind, categoryId: '1'),
        XtreamItem(id: '11', name: 'Canal Dois', kind: kind, categoryId: '1'),
      ];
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
    expect(find.text('Ecrã inteiro'), findsOneWidget);
    expect(played, isEmpty);

    // Segundo toque no mesmo canal: fecha a pré-visualização e abre o leitor.
    await tester.tap(find.widgetWithText(ListTile, 'Canal Dois'));
    await tester.pumpAndSettle();
    expect(played, ['Canal Dois']);
    expect(find.byKey(const Key('video-teste')), findsNothing);
  });
}
