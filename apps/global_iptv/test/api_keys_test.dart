import 'dart:convert';

import 'package:flutter/services.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/api_keys.dart';
import 'package:global_iptv/core/error_log.dart';
import 'package:global_iptv/core/trailer_finder.dart';
import 'package:global_iptv/subtitles/subtitle_settings.dart';
import 'package:global_iptv/tv/api_keys_screen.dart';

const gemini = 'AIzaSyA1234567890abcdefghijklmnopqrstuv';
const groq = 'gsk_abcdefghijklmnopqrstuvwxyz0123456789';
const tmdb = '0123456789abcdef0123456789abcdef';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reconhece o serviço pelo formato da chave', () {
    expect(ApiKeyVault.detect(gemini), [ApiService.gemini, ApiService.youtube]);
    expect(ApiKeyVault.detect(' "$groq" '), [ApiService.groq]);
    expect(ApiKeyVault.detect('11111111-2222-3333-4444-555555555555:fx'), [
      ApiService.deepl,
    ]);
    expect(ApiKeyVault.detect(tmdb).first, ApiService.tmdb);
    expect(
      ApiKeyVault.detect('eyJhbGciOiJIUzI1NiJ9.eyJhdWQiOiIxIn0.abc_DEF-1'),
      [ApiService.tmdb],
    );
    expect(ApiKeyVault.detect('olá'), isEmpty);
  });

  test('limpa o que vem colado à volta da chave', () {
    expect(ApiKeyVault.cleanKey('  Bearer $groq\n'), groq);
    expect(ApiKeyVault.cleanKey('api_key=$tmdb'), tmdb);
    expect(ApiKeyVault.cleanKey("'$gemini'"), gemini);
  });

  test('nunca mostra a chave inteira', () {
    expect(ApiKeyVault.mask(groq), '••••••6789');
    expect(ApiKeyVault.mask('curta'), '••••••');
    expect(ApiKeyVault.mask(''), '');
  });

  test('chaves antigas passam para o cofre e saem do registo antigo', () async {
    FlutterSecureStorage.setMockInitialValues({
      'global_iptv_subtitles_v1': jsonEncode({
        'os': 'os-chave',
        'ai': 'groq',
        'aiKey': groq,
        'langs': ['pt-pt'],
      }),
      'global_iptv_trailers_v1': jsonEncode({'tmdb': tmdb, 'mode': 'full'}),
    });
    const storage = FlutterSecureStorage();
    final vault = ApiKeyVault(storage: storage);
    final subs = SubtitleSettings(storage: storage, keys: vault);
    final trailers = TrailerFinder(storage: storage, keys: vault);
    await subs.load();
    await trailers.load();
    expect(vault.key(ApiService.groq), groq);
    expect(vault.key(ApiService.openSubtitles), 'os-chave');
    expect(vault.key(ApiService.tmdb), tmdb);
    expect(subs.aiKey, groq);
    expect(trailers.mode, TrailerMode.fullscreen);
    final oldSubs = await storage.read(key: 'global_iptv_subtitles_v1');
    final oldTrailers = await storage.read(key: 'global_iptv_trailers_v1');
    expect(oldSubs, isNot(contains(groq)));
    expect(oldSubs, contains('pt-pt'));
    expect(oldTrailers, isNot(contains(tmdb)));
    // Um cofre novo lê o mesmo do armazenamento seguro.
    final again = ApiKeyVault(storage: storage);
    await again.load();
    expect(again.key(ApiService.groq), groq);
  });

  test(
    'chave da Groq colada com Gemini escolhido troca o fornecedor',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final vault = ApiKeyVault(storage: const FlutterSecureStorage());
      final subs = SubtitleSettings(keys: vault)..aiKey = groq;
      await subs.save();
      expect(subs.aiProvider, 'groq');
      expect(vault.key(ApiService.groq), groq);
      expect(vault.has(ApiService.gemini), isFalse);
    },
  );

  test('sem chave do fornecedor escolhido usa o outro', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final vault = ApiKeyVault(storage: const FlutterSecureStorage());
    await vault.set(ApiService.groq, groq);
    final subs = SubtitleSettings(keys: vault)..reloadKeys();
    expect(subs.aiProvider, 'groq');
    expect(subs.aiKey, groq);
  });

  test('teste da chave traduz a resposta do serviço', () async {
    Future<int> Function(Uri, Map<String, String>) answer(int code) =>
        (url, headers) async {
          // A chave do Gemini vai em cabeçalho, não no endereço.
          if (url.host.contains('generativelanguage')) {
            expect(url.toString(), isNot(contains(gemini)));
            expect(headers['x-goog-api-key'], gemini);
          }
          return code;
        };
    expect(await testKey(ApiService.gemini, gemini, answer(200)), KeyStatus.ok);
    expect(
      await testKey(ApiService.groq, groq, answer(401)),
      KeyStatus.invalid,
    );
    expect(
      await testKey(ApiService.tmdb, tmdb, answer(429)),
      KeyStatus.limited,
    );
    expect(
      await testKey(ApiService.subdl, 'x', (_, _) async => throw 'rede'),
      KeyStatus.offline,
    );
  });

  test(
    'o resultado do teste fica guardado; chave nova volta a por testar',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final vault = ApiKeyVault(
        storage: const FlutterSecureStorage(),
        probe: (_, _) async => 200,
      );
      await vault.set(ApiService.tmdb, tmdb);
      expect(vault.status(ApiService.tmdb), KeyStatus.untested);
      await vault.check(ApiService.tmdb);
      expect(vault.status(ApiService.tmdb), KeyStatus.ok);
      final again = ApiKeyVault(storage: const FlutterSecureStorage());
      await again.load();
      expect(again.status(ApiService.tmdb), KeyStatus.ok);
      await vault.set(ApiService.tmdb, 'outra$tmdb');
      expect(vault.status(ApiService.tmdb), KeyStatus.untested);
    },
  );

  test('o registo de erros não mostra chaves', () {
    final text = scrubSecrets(
      'falhou $gemini e $groq com x-goog-api-key: $gemini e Api-Key: abc123',
    );
    expect(text, isNot(contains(gemini)));
    expect(text, isNot(contains(groq)));
    expect(text, isNot(contains('abc123')));
  });

  testWidgets('colar chave: reconhece, testa, guarda e limpa a área', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    String? clipboard = groq;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') return {'text': clipboard};
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    final vault = ApiKeyVault(
      storage: const FlutterSecureStorage(),
      probe: (_, _) async => 200,
    );
    final subs = SubtitleSettings(keys: vault);
    await tester.pumpWidget(
      MaterialApp(
        home: ApiKeysScreen(
          vault: vault,
          subtitles: subs,
          trailers: TrailerFinder(keys: vault),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('colar-chave')));
    await tester.pumpAndSettle();
    // Confirmação: guardada, mascarada e testada.
    expect(find.byKey(const ValueKey('chaves-guardadas')), findsOneWidget);
    expect(find.text('Chaves guardadas'), findsOneWidget);
    expect(find.textContaining('a funcionar'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('ok-chaves')));
    await tester.pumpAndSettle();
    expect(vault.key(ApiService.groq), groq);
    expect(vault.status(ApiService.groq), KeyStatus.ok);
    expect(subs.aiKey, groq);
    expect(clipboard, '');
    expect(find.textContaining(groq), findsNothing);
    expect(find.textContaining('6789'), findsOneWidget);

    // Chave do Google: pergunta se é Gemini ou YouTube.
    clipboard = gemini;
    await tester.tap(find.byKey(const ValueKey('colar-chave')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('servico-youtube')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ok-chaves')));
    await tester.pumpAndSettle();
    expect(vault.key(ApiService.youtube), gemini);
    expect(vault.has(ApiService.gemini), isFalse);

    // Apagar pede confirmação.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('apagar-youtube')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('apagar-youtube')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(vault.has(ApiService.youtube), isTrue);
    await tester.tap(find.byKey(const ValueKey('apagar-youtube')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirmar-apagar')));
    await tester.pumpAndSettle();
    expect(vault.has(ApiService.youtube), isFalse);
  });
}
