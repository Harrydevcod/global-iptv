// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/tv/monitor_window.dart';
import 'package:global_iptv/tv/multiview.dart';

void main() {
  final channels = [
    for (final name in ['Desporto 1', 'Desporto 2', 'Desporto 3', 'Notícias'])
      PlaylistEntry(
        title: name,
        url: Uri.parse('http://exemplo.test/live/u/p/${name.length}.ts'),
      ),
  ];

  /// Vídeo falso: mostra o canal e se está sem som.
  Widget fakeVideo(PlaylistEntry c, bool muted) =>
      Text('video ${c.title} ${muted ? 'mudo' : 'som'}');

  Future<void> pump(
    WidgetTester tester, {
    List<int> initial = const [0, 1],
    int? max,
    void Function(int)? full,
    void Function(int)? other,
  }) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MultiViewScreen(
          channels: channels,
          initial: initial,
          maxConnections: max,
          onFullScreen: full,
          onOtherMonitor: other,
          videoBuilder: fakeVideo,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('só avisa quando passa das ligações da conta', () {
    expect(multiViewOverLimit(null, 4), isNull);
    expect(multiViewOverLimit(0, 4), isNull);
    expect(multiViewOverLimit(1, 1), isNull);
    expect(multiViewOverLimit(1, 2), 1);
    expect(multiViewOverLimit(2, 4), 2);
    expect(multiViewOverLimit(10, 4), isNull);
  });

  testWidgets('dois canais lado a lado, som só no primeiro', (tester) async {
    await pump(tester);
    expect(find.text('video Desporto 1 som'), findsOneWidget);
    expect(find.text('video Desporto 2 mudo'), findsOneWidget);

    // Tocar no 2.º quadro passa-lhe o som.
    await tester.tap(find.text('video Desporto 2 mudo'));
    await tester.pumpAndSettle();
    expect(find.text('video Desporto 1 mudo'), findsOneWidget);
    expect(find.text('video Desporto 2 som'), findsOneWidget);
  });

  testWidgets('4 canais: escolher canal num quadro vazio', (tester) async {
    await pump(tester);
    await tester.tap(find.text('4 canais'));
    await tester.pumpAndSettle();
    expect(find.text('Adicionar canal'), findsNWidgets(2));

    await tester.tap(find.text('Adicionar canal').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'not');
    await tester.pumpAndSettle();
    expect(find.text('Desporto 3'), findsNothing);
    await tester.tap(find.text('Notícias'));
    await tester.pumpAndSettle();
    expect(find.text('video Notícias mudo'), findsOneWidget);
    expect(find.text('Adicionar canal'), findsOneWidget);
  });

  testWidgets('conta com 1 ligação: abre os 2 canais e só avisa', (
    tester,
  ) async {
    await pump(tester, max: 1);
    expect(find.byKey(const Key('aviso-ligacoes')), findsOneWidget);
    expect(find.text('video Desporto 1 som'), findsOneWidget);
    expect(find.text('video Desporto 2 mudo'), findsOneWidget);
    expect(find.text('4 canais'), findsOneWidget);
  });

  testWidgets('dentro do limite não mostra aviso', (tester) async {
    await pump(tester, max: 4);
    expect(find.byKey(const Key('aviso-ligacoes')), findsNothing);
  });

  testWidgets('ecrã inteiro, noutro monitor e fechar', (tester) async {
    int? fullIndex, otherIndex;
    await pump(
      tester,
      full: (i) => fullIndex = i,
      other: (i) => otherIndex = i,
    );
    await tester.tap(find.text('Ecrã inteiro'));
    expect(fullIndex, 0);

    await tester.tap(find.text('Noutro monitor'));
    await tester.pumpAndSettle();
    expect(otherIndex, 0);
    // O canal sai do multiview (passa a ter a sua janela).
    expect(find.textContaining('video Desporto 1'), findsNothing);
    // O som passa para o canal que ficou.
    expect(find.text('video Desporto 2 som'), findsOneWidget);
  });

  group('janela noutro monitor', () {
    test('pedido vai e volta pelo ficheiro (só http/https)', () {
      final request = ChannelWindowRequest(
        channels: channels,
        index: 2,
        bounds: const Rect.fromLTWH(1920, 0, 1920, 1040),
      );
      final back = ChannelWindowRequest.fromJson(request.toJson())!;
      expect(back.index, 2);
      expect(back.channels.map((c) => c.title), channels.map((c) => c.title));
      expect(back.bounds, const Rect.fromLTWH(1920, 0, 1920, 1040));

      expect(
        ChannelWindowRequest.fromJson({
          'index': 0,
          'channels': [
            {'title': 'x', 'url': 'file:///c:/segredo'},
          ],
        }),
        isNull,
      );
    });

    test('escolhe o monitor onde a janela não está', () {
      const left = Rect.fromLTWH(0, 0, 1920, 1080);
      const right = Rect.fromLTWH(1920, 0, 1920, 1080);
      const window = Rect.fromLTWH(100, 100, 1200, 700);
      expect(pickOtherDisplay([left], window), isNull);
      expect(pickOtherDisplay([left, right], window), right);
      expect(
        pickOtherDisplay([left, right], window.shift(const Offset(1920, 0))),
        left,
      );
    });
  });
}
