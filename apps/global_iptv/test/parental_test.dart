// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/channel_library.dart';
import 'package:global_iptv/core/parental.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/group_organizer.dart';
import 'package:global_iptv/tv/pin_dialog.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('grupos adultos ficam bloqueados quando há PIN', () async {
    expect(looksAdult('XXX | Adultos'), isTrue);
    expect(looksAdult('PT | Desporto'), isFalse);
    final parental = ParentalControl();
    expect(parental.hides('g1', 'Adultos'), isFalse); // sem PIN, nada
    await parental.setPin('1234');
    expect(parental.hides('g1', 'Adultos'), isTrue);
    await parental.setLocked('g2', 'Filmes de terror', true);

    final reopened = ParentalControl();
    await reopened.load();
    expect(reopened.hides('g2', 'Filmes de terror'), isTrue);
    expect(reopened.unlock('0000'), isFalse);
    expect(reopened.unlock('1234'), isTrue);
    expect(reopened.hides('g2', 'Filmes de terror'), isFalse);

    // Libertar um grupo "adulto" fica guardado.
    await reopened.setLocked('g1', 'Adultos', false);
    reopened.lockAgain();
    expect(reopened.hides('g1', 'Adultos'), isFalse);
    expect(() => reopened.setPin('12'), throwsArgumentError);
  });

  testWidgets('teclado do PIN aceita as teclas numéricas do comando', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await askPin(context),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad2);
    await tester.tap(find.text('⌫'));
    await tester.pump();
    for (final d in ['7', '0', '1']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(result, '4701');
  });

  testWidgets('organizar grupos: definir PIN e bloquear um grupo', (
    tester,
  ) async {
    final parental = ParentalControl();
    await tester.pumpWidget(
      MaterialApp(
        home: OrganizeGroupsScreen(
          groups: const [XtreamCategory('1', 'Infantil')],
          keyOf: (id) => 'k|$id',
          library: ChannelLibrary(),
          parental: parental,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Definir PIN'));
    await tester.pumpAndSettle();
    for (var round = 0; round < 2; round++) {
      for (final d in ['2', '5', '8', '0']) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }
    expect(parental.check('2580'), isTrue);
    await tester.tap(find.byTooltip('Bloquear com PIN'));
    await tester.pumpAndSettle();
    expect(parental.isLocked('k|1', 'Infantil'), isTrue);
  });
}
