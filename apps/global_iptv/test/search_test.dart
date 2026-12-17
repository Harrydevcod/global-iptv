// ignore: deprecated_member_use
import 'package:flutter/material.dart';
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
}
