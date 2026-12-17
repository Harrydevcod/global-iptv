import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/search.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/search_screen.dart';

XtreamItem _i(String id, String name, [XtreamKind kind = XtreamKind.live]) =>
    XtreamItem(id: id, name: name, kind: kind);

void main() {
  test('sem acentos, todas as palavras, melhores primeiro', () {
    expect(normalizeForSearch('Notícias  CV|HD'), 'noticias cv hd');
    final items = [
      _i('1', 'TVI Notícias'),
      _i('2', 'Notícias CV'),
      _i('3', 'Desporto'),
      _i('4', 'RTP Noticias HD'),
    ];
    expect(searchItems(items, 'noticias').map((i) => i.id), ['2', '1', '4']);
    expect(searchItems(items, 'notic hd').map((i) => i.id), ['4']);
    expect(searchItems(items, '  '), isEmpty);
  });

  testWidgets('pesquisa única junta canais, filmes e séries', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(
          load: (kind) async => switch (kind) {
            XtreamKind.live => [_i('1', 'Canal Ação')],
            XtreamKind.movie => [_i('2', 'Ação Total', XtreamKind.movie)],
            XtreamKind.series => throw const XtreamException('falhou'),
          },
          onOpen: (_, item, same) => opened.add('${item.id}/${same.length}'),
        ),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'acao');
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Canais (1)'), findsOneWidget);
    expect(find.text('Filmes (1)'), findsOneWidget);
    expect(find.text('Séries: indisponível'), findsOneWidget);
    await tester.tap(find.text('Ação Total'));
    expect(opened, ['2/1']);

    await tester.enterText(find.byType(TextField), 'xyz');
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Nada encontrado para "xyz".'), findsOneWidget);
  });

  testWidgets('mostra o que falta carregar; OK salta para o 1.º resultado', (
    tester,
  ) async {
    final movies = Completer<List<XtreamItem>>();
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(
          load: (kind) => switch (kind) {
            XtreamKind.live => Future.value([
              _i('1', 'Canal Ação'),
              _i('3', 'Ação Mais'),
            ]),
            XtreamKind.movie => movies.future,
            XtreamKind.series => Future.value(<XtreamItem>[]),
          },
          onOpen: (_, item, _) => opened.add(item.id),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('pesquisa-a-carregar')), findsOneWidget);
    expect(find.textContaining('Filmes a carregar'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'acao');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus;
    expect(focused?.debugLabel, 'primeiro-resultado');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    // 'Ação Mais' começa pela palavra pesquisada: vem primeiro.
    expect(opened, ['3']);

    movies.complete(const []);
    await tester.pump();
    expect(find.byKey(const ValueKey('pesquisa-a-carregar')), findsNothing);
  });
}
