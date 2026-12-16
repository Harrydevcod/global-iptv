// Mesma biblioteca Material usada pela aplicaÃ§Ã£o durante a migraÃ§Ã£o.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:global_iptv/main.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets('valida os dados de login Xtream', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.tap(find.text('Ligar Xtream'));
    await tester.pumpAndSettle();
    expect(find.text('Nome da fonte (opcional)'), findsOneWidget);
    expect(find.text('Servidor'), findsOneWidget);
    expect(find.text('Utilizador'), findsOneWidget);
    expect(find.text('Palavra-passe'), findsOneWidget);
    await tester.ensureVisible(find.text('Ligar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    expect(
      find.text('Preencha o servidor, o utilizador e a palavra-passe.'),
      findsOneWidget,
    );
  });
  testWidgets('permite adicionar uma lista M3U', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.tap(find.text('Adicionar lista'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      '#EXTM3U\n#EXTINF:-1,Canal teste\nhttps://example.invalid/live',
    );
    await tester.tap(find.text('Adicionar'));
    await tester.pumpAndSettle();
    expect(find.text('Canal teste'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'nÃ£o existe');
    await tester.pumpAndSettle();
    expect(find.text('Nenhum canal encontrado.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'TESTE');
    await tester.pumpAndSettle();
    expect(find.text('Canal teste'), findsOneWidget);
  });
}
