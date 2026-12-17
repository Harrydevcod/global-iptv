// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/mini_window.dart';

void main() {
  Widget frame(VoidCallback onRestore) => MaterialApp(
    home: Scaffold(
      body: MiniPlayerFrame(
        draggable: false,
        onRestore: onRestore,
        child: const ColoredBox(color: Colors.black, child: SizedBox.expand()),
      ),
    ),
  );

  test('fora do PC o mini-leitor não faz nada', () async {
    final mini = MiniWindow(enabled: false);
    await mini.enter();
    expect(mini.active.value, isFalse);
  });

  testWidgets('botão, Esc e duplo clique voltam ao tamanho normal', (
    tester,
  ) async {
    var restores = 0;
    await tester.pumpWidget(frame(() => restores++));

    await tester.tap(find.byTooltip('Voltar ao tamanho normal'));
    expect(restores, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(restores, 2);

    final video = find.byType(ColoredBox).last;
    await tester.tap(video);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(video);
    await tester.pumpAndSettle();
    expect(restores, 3);
  });
}
