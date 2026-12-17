// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/touch_gestures.dart';
import 'package:global_iptv/tv/tv_player_keys.dart';

void main() {
  testWidgets('clique direito do rato abre as opções', (tester) async {
    var options = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerGestures(
          onSecondaryClick: () => options++,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.tapAt(
      tester.getCenter(find.byType(PlayerGestures)),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(options, 1);
  });

  testWidgets('PC: setas saltam 10 s; tecla Menu abre as opções', (
    tester,
  ) async {
    final seeks = <int>[];
    var options = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TvPlayerKeys(
          onToggle: () {},
          onSeek: seeks.add,
          onOptions: () => options++,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(seeks, [1, -1]);
    expect(options, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    expect(options, 1);
  });

  testWidgets('TV (sem onSeek): seta direita continua a abrir as opções', (
    tester,
  ) async {
    var options = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TvPlayerKeys(
          onToggle: () {},
          onOptions: () => options++,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(options, 1);
  });
}
