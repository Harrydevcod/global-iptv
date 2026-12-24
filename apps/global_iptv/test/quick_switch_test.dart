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
            onPick: (i) => picked = i,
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
}
