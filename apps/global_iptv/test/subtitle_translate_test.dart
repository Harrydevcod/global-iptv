import 'dart:convert';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/subtitles/subtitle_file.dart';
import 'package:global_iptv/subtitles/subtitle_providers.dart';
import 'package:global_iptv/subtitles/subtitle_settings.dart';
import 'package:global_iptv/subtitles/subtitle_translate.dart';
import 'package:global_iptv/subtitles/subtitle_translate_dialog.dart';

SubtitleDocument _doc(int n) => SubtitleDocument(
  cues: [
    for (var i = 0; i < n; i++)
      SubtitleCue(Duration(seconds: i), Duration(seconds: i + 1), 'Hello $i'),
  ],
  label: 'film.en.srt',
);

/// IA falsa: traduz "Hello n" → "Olá n"; [broken] devolve lixo para lotes
/// maiores que 1 (força a divisão).
SubtitleHttp _ai({
  bool broken = false,
  List<int>? sizes,
  int status = 200,
}) => (method, url, {headers = const {}, body}) async {
  if (status != 200) return SubtitleHttpReply(status, Uint8List(0));
  expect(headers['Authorization'], 'Bearer chave');
  final messages = (body as Map)['messages'] as List;
  final lines = (jsonDecode(messages.last['content'] as String) as List)
      .cast<String>();
  sizes?.add(lines.length);
  final content = broken && lines.length > 1
      ? 'não sei'
      : '```json\n${jsonEncode([for (final l in lines) l.replaceAll('Hello', 'Olá')])}\n```';
  return SubtitleHttpReply(
    200,
    Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'choices': [
            {
              'message': {'content': content},
            },
          ],
        }),
      ),
    ),
  );
};

void main() {
  test('traduz em lotes e mantém os tempos', () async {
    final sizes = <int>[];
    final progress = <int>[];
    final t = SubtitleTranslator(
      engine: AiEngine.groq,
      apiKey: 'chave',
      http: _ai(sizes: sizes),
      batchSize: 4,
    );
    final out = await t.translate(
      _doc(10),
      onProgress: (d, _) => progress.add(d),
    );
    expect(sizes, [4, 4, 2]);
    expect(progress, [4, 8, 10]);
    expect(out.cues[9].text, 'Olá 9');
    expect(out.cues[9].start, const Duration(seconds: 9));
    expect(out.label, 'film.en.srt (traduzida pt-PT)');
  });

  test('resposta estragada: divide o lote até conseguir', () async {
    final t = SubtitleTranslator(
      engine: AiEngine.gemini,
      apiKey: 'chave',
      http: _ai(broken: true),
      batchSize: 4,
    );
    final out = await t.translate(_doc(4));
    expect(
      [for (final c in out.cues) c.text],
      ['Olá 0', 'Olá 1', 'Olá 2', 'Olá 3'],
    );
  });

  test('chave recusada', () async {
    final t = SubtitleTranslator(
      engine: AiEngine.gemini,
      apiKey: 'x',
      http: _ai(status: 401),
    );
    expect(
      () => t.translate(_doc(1)),
      throwsA(isA<SubtitleProviderException>()),
    );
  });

  testWidgets('janela: pede a chave, traduz e devolve', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final settings = SubtitleSettings();
    SubtitleDocument? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showTranslateDialog(
              context,
              _doc(3),
              settings: settings,
              http: _ai(),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Groq'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'chave');
    await tester.tap(find.text('Traduzir'));
    await tester.pumpAndSettle();
    expect(result?.cues.first.text, 'Olá 0');
    expect(settings.aiProvider, 'groq');
    expect(settings.aiKey, 'chave');
  });

  test('modelo retirado (404): passa ao seguinte da lista', () async {
    final models = <String>[];
    final ok = _ai();
    final t = SubtitleTranslator(
      engine: AiEngine.gemini,
      apiKey: 'chave',
      http: (method, url, {headers = const {}, body}) async {
        final model = (body as Map)['model'] as String;
        models.add(model);
        if (model == 'gemini-2.5-flash') {
          return SubtitleHttpReply(
            404,
            Uint8List.fromList(
              utf8.encode(
                jsonEncode([
                  {
                    'error': {
                      'message': 'models/gemini-2.5-flash is not found',
                    },
                  },
                ]),
              ),
            ),
          );
        }
        return ok(method, url, headers: headers, body: body);
      },
    );
    final out = await t.translate(_doc(2));
    expect(models.take(2), ['gemini-2.5-flash', 'gemini-flash-latest']);
    expect(out.cues.first.text, 'Olá 0');
    expect(t.model, 'gemini-flash-latest');
  });

  test('Gemini: chave inválida vem como 400', () async {
    final t = SubtitleTranslator(
      engine: AiEngine.gemini,
      apiKey: 'chave',
      http: (method, url, {headers = const {}, body}) async =>
          SubtitleHttpReply(
            400,
            Uint8List.fromList(
              utf8.encode(
                jsonEncode([
                  {
                    'error': {
                      'message':
                          'API key not valid. Please pass a valid API key.',
                    },
                  },
                ]),
              ),
            ),
          ),
    );
    await expectLater(
      t.translate(_doc(1)),
      throwsA(
        predicate(
          (e) => e is SubtitleProviderException && '$e'.contains('recusou'),
        ),
      ),
    );
  });

  test(
    'bloco que demora parte em dois e Gemini pede menos raciocínio',
    () async {
      final sizes = <int>[];
      var calls = 0;
      final translator = SubtitleTranslator(
        engine: AiEngine.gemini,
        apiKey: 'k',
        batchSize: 4,
        http: (method, url, {headers = const {}, body}) async {
          calls++;
          final map = body! as Map;
          expect(map['reasoning_effort'], 'low');
          final lines =
              jsonDecode((map['messages'] as List).last['content'] as String)
                  as List;
          sizes.add(lines.length);
          if (lines.length > 2) {
            throw const SubtitleTimeoutException('lento');
          }
          return SubtitleHttpReply(
            200,
            utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'content': jsonEncode([for (final l in lines) 'T$l']),
                    },
                  },
                ],
              }),
            ),
          );
        },
      );
      final out = await translator.translate(_doc(4));
      expect(out.cues.every((c) => c.text.startsWith('T')), isTrue);
      expect(sizes.first, 4);
      expect(calls, 3);
    },
  );
}
