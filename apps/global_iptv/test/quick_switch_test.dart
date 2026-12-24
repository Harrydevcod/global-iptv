// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/tv/quick_switch.dart';

PlaylistEntry _e(int i) =>
    PlaylistEntry(title: 'Canal $i', url: Uri.parse('http://x/$i.ts'));

void main() {
  test('duas pressões rápidas contam como dupla', () {
    final d = DoublePress();
    final t = DateTime(2026);
    expect(d.press(t), isFalse);
    expect(d.press(t.add(const Duration(milliseconds: 300))), isTrue);
    expect(d.press(t.add(const Duration(milliseconds: 400))), isFalse);
    expect(d.press(t.add(const Duration(seconds: 2))), isFalse);
  });

  test('janela à volta do filme aberto', () {
    final items = List.generate(1000, (i) => i);
    final (near, at) = windowAround(items, 990, max: 100);
    expect(near.length, 100);
    expect(near[at], 990);
    expect(windowAround([1, 2, 3], 1).$1, [1, 2, 3]);
  });

  test('o leitor só fica com a lista se o filme estiver nela', () {
    offerSwitchList(SwitchList(title: 'Filmes', entries: [_e(1), _e(2)]));
    expect(takeSwitchList(_e(3).url), isNull);
    offerSwitchList(SwitchList(title: 'Filmes', entries: [_e(1), _e(2)]));
    expect(takeSwitchList(_e(2).url)?.entries.length, 2);
    expect(takeSwitchList(_e(2).url), isNull);
  });

  testWidgets('lista por cima do vídeo: escolher e fechar', (tester) async {
    int? picked;
    var closed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickSwitchPanel(
            title: 'Canais',
            entries: List.generate(30, _e),
            current: 12,
            onPick: (_, i) => picked = i,
            onClose: () => closed++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lista-rapida')), findsOneWidget);
    // O atual tem o foco: seta abaixo + OK escolhe o seguinte.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(picked, 13);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(closed, 1);
  });

  testWidgets('seta esquerda sobe para categorias e países', (tester) async {
    List<PlaylistEntry>? pickedList;
    int? picked;
    final sports = [_e(100), _e(101)];
    final catalog = SwitchCatalog(
      groups: const [
        SwitchGroup(id: '1', name: 'PT | GERAL'),
        SwitchGroup(id: '2', name: 'PT | DESPORTO'),
        SwitchGroup(id: '3', name: 'FR | SPORT'),
      ],
      currentGroupId: '1',
      load: (id) async => id == '2' ? sports : [_e(200)],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickSwitchPanel(
            title: 'Canais',
            entries: List.generate(5, _e),
            current: 2,
            catalog: catalog,
            onPick: (list, i) {
              pickedList = list;
              picked = i;
            },
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    String heading() => tester
        .widget<Text>(find.byKey(const ValueKey('lista-rapida-titulo')))
        .data!;
    expect(heading(), contains('GERAL'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lista-grupo-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('lista-grupo-2')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lista-pais-1')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    // Grupos do país: desce para Desporto e abre.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(heading(), contains('DESPORTO'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(identical(pickedList, sports), isTrue);
    expect(picked, 1);
  });
}
