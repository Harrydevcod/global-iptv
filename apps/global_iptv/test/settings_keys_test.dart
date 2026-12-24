// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/api_keys.dart';
import 'package:global_iptv/tv/settings_screen.dart';

void main() {
  testWidgets('sair com uma chave escrita e não guardada pergunta', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    apiKeys.reset();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }
    final field = find.widgetWithText(TextField, 'Chave OpenSubtitles');
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(field, 'nova-chave-123');
    await tester.pump();
    final NavigatorState nav = tester.state(find.byType(Navigator));
    nav.maybePop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('chaves-por-guardar')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('descartar-chaves')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('abrir'), findsOneWidget);
    expect(apiKeys.has(ApiService.openSubtitles), isFalse);
  });
}
