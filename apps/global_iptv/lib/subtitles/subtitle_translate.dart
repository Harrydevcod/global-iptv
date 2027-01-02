import 'dart:async';
import 'dart:convert';

import '../core/api_keys.dart';
import 'subtitle_file.dart';
import 'subtitle_providers.dart';
import '../l10n/strings.dart';

/// Motor de tradução por IA (API compatível com OpenAI: Gemini ou Groq).
class AiEngine {
  const AiEngine({
    required this.id,
    required this.name,
    required this.endpoint,
    required this.model,
    required this.keyHelp,
    this.fallbackModels = const [],
  });
  final String id, name, model, keyHelp;

  /// Modelos a tentar se o principal deixar de existir (404) ou for
  /// recusado para esta chave.
  final List<String> fallbackModels;
  final Uri endpoint;

  static final gemini = AiEngine(
    id: 'gemini',
    name: 'Google Gemini',
    endpoint: Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions',
    ),
    // "lite": muito mais rápido e chega para legendas.
    // Os 2.5 já não abrem para chaves novas (404 "no longer available").
    model: 'gemini-3.5-flash-lite',
    fallbackModels: const [
      'gemini-flash-lite-latest',
      'gemini-3.1-flash-lite',
      'gemini-flash-latest',
      'gemini-2.5-flash-lite',
    ],
    keyHelp: tr('Chave grátis em aistudio.google.com → Get API key.'),
  );

  static final groq = AiEngine(
    id: 'groq',
    name: 'Groq',
    endpoint: Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
    model: 'openai/gpt-oss-20b',
    fallbackModels: const ['openai/gpt-oss-120b', 'qwen/qwen3.8-27b'],
    keyHelp: tr('Chave grátis em console.groq.com → API Keys.'),
  );

  /// DeepL não é IA de conversa: tem API própria (lista de textos).
  static final deepl = AiEngine(
    id: 'deepl',
    name: 'DeepL',
    endpoint: Uri.parse('https://api-free.deepl.com/v2/translate'),
    model: 'deepl',
    keyHelp: tr(
      'Chave grátis em deepl.com/pro-api → DeepL API Free (500 mil caracteres por mês).',
    ),
  );

  static AiEngine byId(String id) => switch (id) {
    'groq' => groq,
    'deepl' => deepl,
    _ => gemini,
  };
}

/// A IA pode levar mais de 25 s a traduzir um bloco: espera até 45 s
/// (um bloco mais lento é partido em dois).
Future<SubtitleHttpReply> _slowHttp(
  String method,
  Uri url, {
  Map<String, String> headers = const {},
  Object? body,
}) => defaultSubtitleHttp(
  method,
  url,
  headers: headers,
  body: body,
  timeout: const Duration(seconds: 45),
);

/// Mensagem de erro curta da resposta (campo error.message das APIs
/// compatíveis com OpenAI), até 160 caracteres.
String _errorText(SubtitleHttpReply reply) {
  if (reply.status == 200) return '';
  try {
    final data = reply.json;
    var msg = '';
    if (data is List && data.isNotEmpty) {
      final first = data.first;
      if (first is Map) msg = '${(first['error'] as Map?)?['message'] ?? ''}';
    } else if (data is Map) {
      final err = data['error'];
      msg = err is Map ? '${err['message'] ?? ''}' : '${err ?? ''}';
    }
    msg = msg.replaceAll(RegExp(r'\s+'), ' ').trim();
    return msg.length > 160 ? '${msg.substring(0, 160)}…' : msg;
  } catch (_) {
    return '';
  }
}

/// Lê um array JSON de textos da resposta (aceita ```json … ``` à volta).
List<String>? parseTranslatedBatch(String content, int expected) {
  final start = content.indexOf('['), end = content.lastIndexOf(']');
  if (start < 0 || end <= start) return null;
  try {
    final data = jsonDecode(content.substring(start, end + 1));
    if (data is! List || data.length != expected) return null;
    return [for (final item in data) '$item'];
  } on FormatException {
    return null;
  }
}

/// Legenda com as falas traduzidas que já existem (as outras ficam no
/// original), para mostrar no vídeo enquanto a tradução avança.
SubtitleDocument applyTranslation(
  SubtitleDocument doc,
  List<String?> texts,
  String targetCode,
) => SubtitleDocument(
  cues: [
    for (var i = 0; i < doc.cues.length; i++)
      doc.cues[i].withText(
        i < texts.length ? texts[i] ?? doc.cues[i].text : doc.cues[i].text,
      ),
  ],
  label: tr('{0} (traduzida {1})', [doc.label, targetCode]),
  language: targetCode.toLowerCase(),
);

/// Traduz as falas em lotes, mantendo os tempos. Lotes que a IA devolva
/// mal são divididos ao meio e tentados de novo; se mesmo assim falharem,
/// ficam no idioma original (a legenda nunca perde falas).
class SubtitleTranslator {
  SubtitleTranslator({
    required this.engine,
    required this.apiKey,
    SubtitleHttp? http,
    int? batchSize,
    int? parallel,
    this.retryWait = const Duration(seconds: 20),
  }) : batchSize = batchSize ?? _batchFor(engine.id),
       parallel = parallel ?? _parallelFor(engine.id),
       _http = http ?? _slowHttp;

  /// Falas por pedido e pedidos ao mesmo tempo, por motor, para um filme
  /// (~1200 falas) ficar em 30 s a 1 min:
  /// - DeepL aceita 50 textos por pedido e responde em 1–2 s;
  /// - Gemini grátis aceita ~15 pedidos/min, por isso vão blocos grandes;
  /// - Groq grátis tem poucos tokens por minuto: blocos médios, um a um.
  static int _batchFor(String id) => switch (id) {
    'deepl' => 50,
    'gemini' => 80,
    _ => 25,
  };
  static int _parallelFor(String id) => switch (id) {
    'deepl' => 4,
    'gemini' => 4,
    _ => 1,
  };
  final AiEngine engine;
  final String apiKey;
  final SubtitleHttp _http;
  late bool _thinkLess = engine.id == 'gemini';
  final int batchSize;

  /// Lotes pedidos ao mesmo tempo.
  final int parallel;
  final Duration retryWait;
  bool _cancelled = false;
  late final List<String> _models = [engine.model, ...engine.fallbackModels];

  /// Lotes em paralelo agora (desce para 1 ao primeiro 429).
  late int _lanes = parallel;

  /// O modelo [used] foi recusado: passa ao seguinte, ou ao que o próprio
  /// serviço sugere ("use models/x"). Com vários lotes ao mesmo tempo, só
  /// o primeiro a falhar com o modelo em uso avança a lista.
  bool _nextModel(String used, String detail) {
    if (used != model) return true;
    final hint = RegExp(r'use models/([A-Za-z0-9.\-]+)').firstMatch(detail);
    final suggested = hint?.group(1)?.replaceAll(RegExp(r'\.$'), '');
    if (suggested != null && !_models.contains(suggested)) {
      _models.insert(_modelIndex + 1, suggested);
    }
    if (_modelIndex >= _models.length - 1) return false;
    _modelIndex++;
    return true;
  }

  int _modelIndex = 0;

  /// Modelo em uso (muda para o seguinte da lista se o servidor o recusar).
  String get model => _models[_modelIndex];

  void cancel() => _cancelled = true;

  /// Traduz [doc]. [previous] traz falas já traduzidas (de uma tentativa
  /// anterior guardada): só as que faltam vão à IA. [onPartial] recebe as
  /// falas traduzidas até agora (null = ainda por traduzir) após cada lote.
  Future<SubtitleDocument> translate(
    SubtitleDocument doc, {
    String target = 'português de Portugal',
    String targetCode = 'pt-PT',
    void Function(int done, int total)? onProgress,
    void Function(List<String?> texts)? onPartial,
    List<String?>? previous,
  }) async {
    _targetCode = targetCode;
    final total = doc.cues.length;
    final out = List<String?>.generate(
      total,
      (i) => previous != null && i < previous.length ? previous[i] : null,
    );
    int count() => out.where((t) => t != null).length;
    final starts = [
      for (var i = 0; i < total; i += batchSize)
        if (out.skip(i).take(batchSize).any((t) => t == null)) i,
    ];
    if (starts.length < (total + batchSize - 1) ~/ batchSize) {
      onProgress?.call(count(), total);
    }
    var next = 0;
    Object? failure;
    StackTrace? failureStack;
    // Vários lotes ao mesmo tempo: a tradução avança mais depressa e o
    // progresso mexe logo.
    Future<void> worker(int lane) async {
      while (!_cancelled &&
          failure == null &&
          lane < _lanes &&
          next < starts.length) {
        final i = starts[next++];
        final end = i + batchSize < total ? i + batchSize : total;
        final batch = [for (var k = i; k < end; k++) doc.cues[k].text];
        try {
          final done = await _translateBatch(batch, target);
          for (var k = 0; k < done.length; k++) {
            out[i + k] = done[k];
          }
          onProgress?.call(count(), total);
          onPartial?.call(List.unmodifiable(out));
        } catch (e, stack) {
          failure ??= e;
          failureStack ??= stack;
        }
      }
    }

    await Future.wait([for (var w = 0; w < parallel; w++) worker(w)]);
    final error = failure;
    if (error != null) Error.throwWithStackTrace(error, failureStack!);
    if (_cancelled) {
      throw SubtitleProviderException(tr('Tradução cancelada.'));
    }
    return applyTranslation(doc, out, targetCode);
  }

  Future<List<String>> _translateBatch(
    List<String> lines,
    String target,
  ) async {
    final result = await _ask(lines, target);
    if (result != null) return result;
    if (lines.length == 1) return lines;
    final half = lines.length ~/ 2;
    return [
      ...await _translateBatch(lines.sublist(0, half), target),
      ...await _translateBatch(lines.sublist(half), target),
    ];
  }

  /// Código da língua de destino da tradução em curso (ex.: pt-PT).
  String _targetCode = 'pt-PT';

  /// DeepL: lista de textos num só pedido; quebras de linha vão como <br>.
  Future<List<String>?> _askDeepl(List<String> lines) async {
    final key = apiKey.trim();
    final body = {
      'text': [for (final l in lines) l.replaceAll('\n', '<br>')],
      'target_lang': _targetCode.toUpperCase() == 'PT-BR' ? 'PT-BR' : 'PT-PT',
      'tag_handling': 'html',
    };
    for (var attempt = 0; attempt < 3; attempt++) {
      if (_cancelled) return lines;
      final reply = await _http(
        'POST',
        Uri.parse('${deeplBase(key)}/v2/translate'),
        headers: {'Authorization': 'DeepL-Auth-Key $key'},
        body: body,
      );
      if (reply.status == 401 || reply.status == 403) {
        throw SubtitleProviderException(
          tr('{0} recusou a chave. Confirme-a nas definições.', [engine.name]),
        );
      }
      if (reply.status == 456) {
        throw SubtitleProviderException(
          tr(
            'Acabaram os caracteres grátis do DeepL este mês. Use o Gemini ou o Groq.',
          ),
        );
      }
      if (reply.status == 429 || reply.status >= 500) {
        if (reply.status == 429) _lanes = 1;
        await Future<void>.delayed(retryWait * (attempt + 1));
        continue;
      }
      if (reply.status != 200) {
        final detail = _errorText(reply);
        throw SubtitleProviderException(
          detail.isEmpty
              ? tr('{0} respondeu {1}.', [engine.name, reply.status])
              : tr('{0} respondeu {1}: {2}', [
                  engine.name,
                  reply.status,
                  detail,
                ]),
        );
      }
      final data = reply.json;
      final list = data is Map ? data['translations'] : null;
      if (list is! List || list.length != lines.length) return null;
      return [
        for (final t in list)
          '${(t as Map)['text'] ?? ''}'.replaceAll(
            RegExp(r'\s*<br\s*/?>\s*', caseSensitive: false),
            '\n',
          ),
      ];
    }
    throw SubtitleProviderException(
      tr('{0} está ocupado (limite grátis). Tente daqui a pouco.', [
        engine.name,
      ]),
    );
  }

  Future<List<String>?> _ask(List<String> lines, String target) async {
    if (engine.id == 'deepl') return _askDeepl(lines);
    final body = {
      'model': model,
      'temperature': 0.2,
      'messages': [
        {
          'role': 'system',
          'content':
              'És um tradutor profissional de legendas. Traduz cada elemento '
              'do array JSON para $target, natural e curto como uma legenda. '
              'Mantém quebras de linha (\\n) e etiquetas como <i>. Não juntes '
              'nem separes elementos. Responde só com um array JSON com '
              '${lines.length} textos, pela mesma ordem.',
        },
        {'role': 'user', 'content': jsonEncode(lines)},
      ],
      // Menos "raciocínio" = resposta mais rápida (o Gemini pensa muito
      // por omissão e chegava a passar o limite de tempo).
      if (_thinkLess && !model.contains('lite')) 'reasoning_effort': 'low',
    };
    for (var attempt = 0; attempt < 5; attempt++) {
      if (_cancelled) return lines;
      final used = model;
      body['model'] = used;
      if (!_thinkLess || model.contains('lite')) {
        body.remove('reasoning_effort');
      } else {
        body['reasoning_effort'] = 'low';
      }
      final SubtitleHttpReply reply;
      try {
        reply = await _http(
          'POST',
          engine.endpoint,
          headers: {'Authorization': 'Bearer ${apiKey.trim()}'},
          body: body,
        );
      } on SubtitleTimeoutException {
        // Bloco grande demais para o tempo: parte em dois (ver
        // _translateBatch); com uma linha só, tenta o modelo seguinte.
        if (lines.length > 1) return null;
        if (_nextModel(used, '')) continue;
        rethrow;
      }
      if (reply.status == 401 || reply.status == 403) {
        throw SubtitleProviderException(
          tr('{0} recusou a chave. Confirme-a nas definições.', [engine.name]),
        );
      }
      if (reply.status == 429 || reply.status >= 500) {
        // Limite grátis por minuto: um lote de cada vez e espera mais.
        if (reply.status == 429) _lanes = 1;
        await Future<void>.delayed(retryWait * (attempt + 1));
        continue;
      }
      final detail = _errorText(reply);
      // O Gemini responde 400 (não 401) a uma chave inválida.
      if (reply.status == 400 &&
          RegExp(r'api[ _]?key', caseSensitive: false).hasMatch(detail)) {
        throw SubtitleProviderException(
          tr('{0} recusou a chave. Confirme-a nas definições.', [engine.name]),
        );
      }
      // Um modelo que não aceite reasoning_effort: repete sem ele.
      if (reply.status == 400 &&
          _thinkLess &&
          body.containsKey('reasoning_effort')) {
        _thinkLess = false;
        body.remove('reasoning_effort');
        attempt--;
        continue;
      }
      final modelGone =
          reply.status == 404 ||
          (reply.status == 400 && detail.toLowerCase().contains('model'));
      if (modelGone && _nextModel(used, detail)) {
        attempt--;
        continue;
      }
      if (reply.status != 200) {
        throw SubtitleProviderException(
          detail.isEmpty
              ? tr('{0} respondeu {1}.', [engine.name, reply.status])
              : tr('{0} respondeu {1}: {2}', [
                  engine.name,
                  reply.status,
                  detail,
                ]),
        );
      }
      final data = reply.json;
      final content = data is Map
          ? '${(((data['choices'] as List?)?.firstOrNull as Map?)?['message'] as Map?)?['content'] ?? ''}'
          : '';
      return parseTranslatedBatch(content, lines.length);
    }
    throw SubtitleProviderException(
      tr('{0} está ocupado (limite grátis). Tente daqui a pouco.', [
        engine.name,
      ]),
    );
  }
}
