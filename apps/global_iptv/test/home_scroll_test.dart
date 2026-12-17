// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/focus_visuals.dart';

void main() {
  testWidgets('roda do rato sobre uma fila desliza a página inicial', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final page = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            controller: page,
            slivers: [
              SliverList.list(
                children: [
                  for (var r = 0; r < 6; r++)
                    ScrollRow(
                      title: 'Fila $r',
                      itemCount: 30,
                      height: 150,
                      itemBuilder: (_, i) => SizedBox(
                        width: 200,
                        child: Card(child: Text('item $r-$i')),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final over = tester.getCenter(find.text('item 0-1'));
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(over));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
    await tester.pumpAndSettle();
    expect(page.offset, greaterThan(0));
  });
}
