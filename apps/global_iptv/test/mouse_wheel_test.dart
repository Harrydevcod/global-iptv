// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/touch_gestures.dart';

void main() {
  testWidgets('roda do rato no leitor: direção e Ctrl', (tester) async {
    final wheel = <(double, bool)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerGestures(
          onWheel: (dy, ctrl) => wheel.add((dy, ctrl)),
          child: const SizedBox.expand(),
        ),
      ),
    );
    final centre = tester.getCenter(find.byType(PlayerGestures));
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(centre));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(wheel, [(-100.0, false), (100.0, true)]);
  });
}
