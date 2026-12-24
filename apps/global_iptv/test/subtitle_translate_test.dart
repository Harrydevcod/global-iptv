import 'dart:convert';
import 'dart:io';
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
import 'package:global_iptv/subtitles/translation_cache.dart';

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
    SubtitleTranslationJob? result;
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
    final out = await result!.translator.translate(
      _doc(3),
      targetCode: result!.targetCode,
    );
    expect(out.cues.first.text, 'Olá 0');
    expect(result!.targetCode, 'pt-PT');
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
        if (model == 'gemini-3.5-flash-lite') {
          return SubtitleHttpReply(
            404,
            Uint8List.fromList(
              utf8.encode(
                jsonEncode([
                  {
                    'error': {
                      'message':
                          'This model models/gemini-3.5-flash-lite is no longer available to new users. Please update your code to use models/gemini-9-lite for the latest features.',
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
    // Segue o modelo que o próprio serviço sugere.
    expect(models.take(2), ['gemini-3.5-flash-lite', 'gemini-9-lite']);
    expect(out.cues.first.text, 'Olá 0');
    expect(t.model, 'gemini-9-lite');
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

  test('bloco que demora parte em dois', () async {
    final sizes = <int>[];
    var calls = 0;
    final translator = SubtitleTranslator(
      engine: AiEngine.gemini,
      apiKey: 'k',
      batchSize: 4,
      http: (method, url, {headers = const {}, body}) async {
        calls++;
        final map = body! as Map;
        // O modelo lite não pensa: sem reasoning_effort.
        expect(map.containsKey('reasoning_effort'), isFalse);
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
  });

  test('continua de onde ficou e mostra o que já está traduzido', () async {
    final sizes = <int>[];
    final partials = <int>[];
    final t = SubtitleTranslator(
      engine: AiEngine.groq,
      apiKey: 'chave',
      http: _ai(sizes: sizes),
      batchSize: 2,
    );
    final out = await t.translate(
      _doc(6),
      previous: ['já 0', 'já 1', null, null, 'já 4', 'já 5'],
      onPartial: (texts) => partials.add(texts.where((x) => x != null).length),
    );
    expect(sizes, [2]);
    expect(partials, [6]);
    expect(
      [for (final c in out.cues) c.text],
      ['já 0', 'já 1', 'Olá 2', 'Olá 3', 'já 4', 'já 5'],
    );
  });

  test('guarda e lê a tradução no aparelho', () async {
    final dir = await Directory.systemTemp.createTemp('trad');
    final cache = TranslationCache(base: () async => dir);
    final key = TranslationCache.keyFor(_doc(2), 'pt-PT');
    expect(key, isNot(TranslationCache.keyFor(_doc(2), 'pt-BR')));
    expect(await cache.load(key), isNull);
    await cache.save(key, ['a', null]);
    expect(await cache.load(key), ['a', null]);
    await dir.delete(recursive: true);
  });

  test('DeepL: lista de textos, servidor grátis e quebras de linha', () async {
    Uri? used;
    Map? sent;
    final t = SubtitleTranslator(
      engine: AiEngine.deepl,
      apiKey: '11111111-2222-3333-4444-555555555555:fx',
      http: (method, url, {headers = const {}, body}) async {
        used = url;
        sent = body as Map;
        expect(headers['Authorization'], startsWith('DeepL-Auth-Key '));
        final texts = (body['text'] as List).cast<String>();
        return SubtitleHttpReply(
          200,
          Uint8List.fromList(
            utf8.encode(
              jsonEncode({
                'translations': [
                  for (final x in texts) {'text': x.replaceAll('Hello', 'Olá')},
                ],
              }),
            ),
          ),
        );
      },
    );
    final doc = SubtitleDocument(
      cues: [
        SubtitleCue(Duration.zero, const Duration(seconds: 1), 'Hello\nyou'),
      ],
      label: 'x.srt',
    );
    final out = await t.translate(doc, targetCode: 'pt-BR');
    expect(used!.host, 'api-free.deepl.com');
    expect(sent!['target_lang'], 'PT-BR');
    expect((sent!['text'] as List).first, 'Hello<br>you');
    expect(out.cues.first.text, 'Olá\nyou');
  });
}
