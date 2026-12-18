import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/l10n/en.dart';
import 'package:global_iptv/l10n/language_screen.dart';
import 'package:global_iptv/l10n/strings.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    appLanguage.value = 'pt';
    appLanguageChosen.value = true;
  });
  tearDown(() {
    appLanguage.value = 'pt';
    appLanguageChosen.value = true;
  });

  test('tr devolve o português ou a tradução, com argumentos', () {
    expect(tr('Temporada {0}', [2]), 'Temporada 2');
    appLanguage.value = 'en';
    expect(tr('Temporada {0}', [2]), 'Season 2');
    expect(tr('Texto sem tradução'), 'Texto sem tradução');
  });

  test('as traduções mantêm os mesmos marcadores {n}', () {
    final marker = RegExp(r'\{\d\}');
    for (final entry in enStrings.entries) {
      final pt = marker.allMatches(entry.key).map((m) => m[0]).toSet();
      final en = marker.allMatches(entry.value).map((m) => m[0]).toSet();
      expect(en, pt, reason: entry.key);
    }
  });

  test('sem língua guardada pede a escolha; depois lembra-se', () async {
    await loadAppLanguage();
    expect(appLanguageChosen.value, isFalse);
    await setAppLanguage('en');
    appLanguage.value = 'pt';
    await loadAppLanguage();
    expect(appLanguage.value, 'en');
    expect(appLanguageChosen.value, isTrue);
  });

  test('a língua do instalador ganha uma vez à guardada', () async {
    final dir = await Directory.systemTemp.createTemp('lingua');
    final file = File('${dir.path}/language.txt')..writeAsStringSync('en\r\n');
    await setAppLanguage('pt');
    await loadAppLanguage(installerFile: file.path);
    expect(appLanguage.value, 'en');
    // O utilizador muda depois em Definições: o mesmo ficheiro já não manda.
    await setAppLanguage('pt');
    await loadAppLanguage(installerFile: file.path);
    expect(appLanguage.value, 'pt');
    await dir.delete(recursive: true);
  });

  testWidgets('1.º arranque: escolher English mostra a app em inglês', (
    tester,
  ) async {
    appLanguageChosen.value = false;
    await tester.pumpWidget(
      MaterialApp(
        home: LanguageGate(
          child: Builder(builder: (_) => Text(tr('Definições'))),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('escolher-lingua-en')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('escolher-lingua-en')));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });
}
