// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/main.dart';
import 'package:global_iptv/tv/tv_navigation.dart';
import 'package:global_iptv/tv/tv_player_keys.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('seta para baixo sai de um campo de texto', (tester) async {
    final first = FocusNode(), second = FocusNode();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => TvNavigation(child: child!),
        home: Scaffold(
          body: Column(
            children: [
              TextField(focusNode: first, autofocus: true),
              TextField(focusNode: second),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(first.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(second.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(first.hasFocus, isTrue);
  });

  testWidgets('OK do comando abre "Ligar Xtream" logo ao arrancar', (
    tester,
  ) async {
    await tester.pumpWidget(const GlobalIptv());
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('Servidor'), findsOneWidget);
  });

  testWidgets('teclas do comando controlam o leitor', (tester) async {
    var toggles = 0, plays = 0, pauses = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TvPlayerKeys(
          onToggle: () => toggles++,
          onPlay: () => plays++,
          onPause: () => pauses++,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPause);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlay);
    expect(toggles, 2);
    expect(pauses, 1);
    expect(plays, 1);
  });

  test('botões focados ganham contorno visível', () {
    final theme = tvTheme(ThemeData.dark(useMaterial3: true));
    final side = theme.filledButtonTheme.style!.side!;
    expect(side.resolve({WidgetState.focused})?.width, 3);
    expect(side.resolve({}), isNull);
    final outlined = theme.outlinedButtonTheme.style!.side!;
    expect(outlined.resolve({}), isNotNull);
    expect(outlined.resolve({WidgetState.focused})?.color, tvFocusColor);
  });
}
