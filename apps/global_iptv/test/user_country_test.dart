// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/category_info.dart';
import 'package:global_iptv/core/user_country.dart';
import 'package:global_iptv/tv/country_settings.dart';

class FakeLocator implements CountryLocator {
  FakeLocator(this.result, [this.code]);
  final LocationResult result;
  final String? code;
  int calls = 0;
  @override
  Future<(LocationResult, String?)> locate() async {
    calls++;
    return (result, code);
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  tearDown(() => preferredCountry = '');

  test('país pelo fuso horário, sem pedir nada', () async {
    expect(countryForTimezone('Atlantic/Cape_Verde'), 'CV');
    expect(countryForTimezone('Europe/Lisbon'), 'PT');
    expect(countryForTimezone('America/Sao_Paulo'), 'BR');
    expect(countryForTimezone('Nada/Disto'), isNull);
    final c = UserCountry(
      locator: FakeLocator(LocationResult.denied),
      timezone: () async => 'Atlantic/Cape_Verde',
    );
    await c.load();
    expect(c.code, 'CV');
    expect(c.source, CountrySource.timezone);
    expect(c.asked, isFalse);
    expect(c.ready, isTrue);
  });

  test('localização autorizada ganha ao fuso e fica guardada', () async {
    final c = UserCountry(
      locator: FakeLocator(LocationResult.ok, 'BR'),
      timezone: () async => 'Atlantic/Cape_Verde',
    );
    await c.load();
    expect(await c.useLocation(), LocationResult.ok);
    expect(c.code, 'BR');
    expect(c.source, CountrySource.location);
    // Ao reabrir: lê o guardado e não volta ao fuso nem pergunta.
    final again = UserCountry(
      locator: FakeLocator(LocationResult.failed),
      timezone: () async => 'Atlantic/Cape_Verde',
    );
    await again.load();
    expect(again.code, 'BR');
    expect(again.asked, isTrue);
  });

  test('recusa mantém o fuso; escolha manual', () async {
    final c = UserCountry(
      locator: FakeLocator(LocationResult.denied),
      timezone: () async => 'Europe/Lisbon',
    );
    await c.load();
    expect(await c.useLocation(), LocationResult.denied);
    expect(c.code, 'PT');
    expect(c.asked, isTrue);
    await c.choose('fr');
    expect(c.code, 'FR');
    expect(c.source, CountrySource.manual);
    expect(c.or('CV'), 'FR');
  });

  test('línguas sugeridas pelo país', () {
    expect(appLanguageForCountry('CV'), 'pt');
    expect(appLanguageForCountry('US'), 'en');
    expect(contentLanguageForCountry('BR'), 'pt-BR');
    expect(contentLanguageForCountry('AO'), 'pt-PT');
    expect(contentLanguageForCountry('SN'), 'fr-FR');
    expect(contentLanguageForCountry('AR'), 'es-ES');
    expect(contentLanguageForCountry('DE'), 'en-US');
  });

  test('os canais do país do utilizador aparecem primeiro', () {
    final names = ['Portugal', 'Cabo Verde', 'França', 'Outros'];
    expect((List.of(names)..sort(compareCountries)).first, 'Cabo Verde');
    preferredCountry = 'FR';
    final sorted = List.of(names)..sort(compareCountries);
    expect(sorted.first, countryByCode('FR')!.name);
    expect(sorted.last, 'Outros');
  });

  testWidgets('1.º arranque pergunta e usa a localização', (tester) async {
    final locator = FakeLocator(LocationResult.ok, 'PT');
    final c = UserCountry(locator: locator, timezone: () async => 'X/Y');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => askForCountry(context, prefs: c),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pais-usar-localizacao')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pais-usar-localizacao')));
    await tester.pumpAndSettle();
    expect(locator.calls, 1);
    expect(c.code, 'PT');
    expect(c.asked, isTrue);
  });

  testWidgets('Definições > País: escolher à mão', (tester) async {
    final c = UserCountry(
      locator: FakeLocator(LocationResult.off),
      timezone: () async => 'Atlantic/Cape_Verde',
    );
    await tester.runAsync(c.load);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: CountryPanel(prefs: c)),
        ),
      ),
    );
    expect(find.text('Cabo Verde'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pais-escolher')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('pais-opcao-BR')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('pais-opcao-BR')));
    await tester.pumpAndSettle();
    expect(c.code, 'BR');
    expect(find.text('Brasil'), findsOneWidget);
  });
}
