import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/tv_navigation.dart';

void main() {
  testWidgets('PC: Esc fecha a janela e depois volta atrás', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        builder: (context, child) => TvNavigation(child: child!),
        home: const Scaffold(body: Text('lista')),
      ),
    );
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<void>(
          builder: (context) => Scaffold(
            body: TextButton(
              autofocus: true,
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const AlertDialog(content: Text('janela')),
              ),
              child: const Text('leitor'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('leitor'));
    await tester.pumpAndSettle();
    expect(find.text('janela'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('janela'), findsNothing);
    expect(find.text('leitor'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('leitor'), findsNothing);
    expect(find.text('lista'), findsOneWidget);
    // No Início pergunta; Esc outra vez fecha a pergunta e fica.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Sair da app?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Sair da app?'), findsNothing);
    expect(find.text('lista'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
