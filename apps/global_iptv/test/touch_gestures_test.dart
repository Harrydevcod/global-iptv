// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/touch_gestures.dart';

void main() {
  group('classifySwipe', () {
    test('usa o eixo dominante e a direção', () {
      expect(
        classifySwipe(const Offset(5, -120), Offset.zero),
        SwipeDirection.up,
      );
      expect(
        classifySwipe(const Offset(-10, 90), Offset.zero),
        SwipeDirection.down,
      );
      expect(
        classifySwipe(const Offset(150, 20), Offset.zero),
        SwipeDirection.right,
      );
      expect(
        classifySwipe(const Offset(-80, 10), Offset.zero),
        SwipeDirection.left,
      );
    });

    test('ignora toques tremidos, aceita gestos curtos mas rápidos', () {
      expect(classifySwipe(const Offset(10, 20), Offset.zero), isNull);
      expect(
        classifySwipe(const Offset(0, -30), const Offset(0, -1200)),
        SwipeDirection.up,
      );
    });
  });

  testWidgets('deslizar, toque duplo e toque longo chamam os callbacks', (
    tester,
  ) async {
    final swipes = <SwipeDirection>[];
    final doubleTaps = <bool>[];
    var longPresses = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerGestures(
          onSwipe: swipes.add,
          onDoubleTap: doubleTaps.add,
          onLongPress: () => longPresses++,
          child: const SizedBox.expand(),
        ),
      ),
    );
    final area = find.byType(PlayerGestures);
    await tester.drag(area, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.drag(area, const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(swipes, [SwipeDirection.up, SwipeDirection.down]);

    final size = tester.getSize(area);
    final right = Offset(size.width * 0.8, size.height / 2);
    await tester.tapAt(right);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(right);
    await tester.pumpAndSettle();
    final left = Offset(size.width * 0.2, size.height / 2);
    await tester.tapAt(left);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(left);
    await tester.pumpAndSettle();
    expect(doubleTaps, [true, false]);

    await tester.longPress(area);
    await tester.pumpAndSettle();
    expect(longPresses, 1);
  });
}
