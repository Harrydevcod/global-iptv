// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/focus_visuals.dart';
import 'package:global_iptv/tv/home_widgets.dart';

Future<void> _pump(WidgetTester tester, {int count = 12}) async {
  tester.view.physicalSize = const Size(900, 500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: HomeRow(
          title: 'Canais',
          children: [
            for (var i = 0; i < count; i++)
              HomeTile(title: 'Canal $i', onPressed: () {}),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

double _offset(WidgetTester tester) =>
    tester.state<ScrollRowState>(find.byType(ScrollRow)).controller.offset;

void main() {
  testWidgets('fila comprida: seta direita avança e aparece a esquerda', (
    tester,
  ) async {
    await _pump(tester);
    final state = tester.state<ScrollRowState>(find.byType(ScrollRow));
    expect(state.canLeft, isFalse);
    expect(state.canRight, isTrue);

    await tester.tap(find.byKey(const ValueKey('seta-Canais-1')));
    await tester.pumpAndSettle();
    expect(_offset(tester), greaterThan(0));
    expect(state.canLeft, isTrue);
  });

  testWidgets('fila curta: sem setas', (tester) async {
    await _pump(tester, count: 2);
    final state = tester.state<ScrollRowState>(find.byType(ScrollRow));
    expect(state.canLeft, isFalse);
    expect(state.canRight, isFalse);
  });

  testWidgets('comando: contador "n / total" e fila desliza com o foco', (
    tester,
  ) async {
    await _pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.text('1 / 12'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
    }
    expect(find.text('7 / 12'), findsOneWidget);
    expect(_offset(tester), greaterThan(0));
  });

  testWidgets('barra lateral: escolhido e focado', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 280,
            child: Column(
              children: [
                SideNavItem(
                  label: 'Desporto',
                  selected: true,
                  icon: Icons.sports_soccer,
                  onTap: () => taps++,
                ),
                SideNavItem(label: 'Filmes', selected: false, onTap: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Desporto'));
    await tester.pump();
    expect(taps, 1);
    final text = tester.widget<Text>(find.text('Desporto'));
    expect(text.style?.fontWeight, FontWeight.w800);
  });
}
