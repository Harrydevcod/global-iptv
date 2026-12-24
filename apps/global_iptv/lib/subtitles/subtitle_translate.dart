import 'dart:async';
import 'dart:convert';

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
    model: 'gemini-2.5-flash',
    fallbackModels: const [
      'gemini-flash-latest',
      'gemini-2.5-flash-lite',
      'gemini-flash-lite-latest',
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

  static AiEngine byId(String id) => id == 'groq' ? groq : gemini;
}

/// A IA pode levar mais de 25 s a traduzir um bloco: espera até 90 s.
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
  timeout: const Duration(seconds: 90),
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

/// Traduz as falas em lotes, mantendo os tempos. Lotes que a IA devolva
/// mal são divididos ao meio e tentados de novo; se mesmo assim falharem,
/// ficam no idioma original (a legenda nunca perde falas).
class SubtitleTranslator {
  SubtitleTranslator({
    required this.engine,
    required this.apiKey,
    SubtitleHttp? http,
    this.batchSize = 25,
    this.retryWait = const Duration(seconds: 20),
  }) : _http = http ?? _slowHttp;
  final AiEngine engine;
  final String apiKey;
  final SubtitleHttp _http;
  late bool _thinkLess = engine.id == 'gemini';
  final int batchSize;
  final Duration retryWait;
  bool _cancelled = false;
  late final List<String> _models = [engine.model, ...engine.fallbackModels];
  int _modelIndex = 0;

  /// Modelo em uso (muda para o seguinte da lista se o servidor o recusar).
  String get model => _models[_modelIndex];

  void cancel() => _cancelled = true;

  Future<SubtitleDocument> translate(
    SubtitleDocument doc, {
    String target = 'português de Portugal',
    String targetCode = 'pt-PT',
    void Function(int done, int total)? onProgress,
  }) async {
    final out = <String>[];
    final total = doc.cues.length;
    for (var i = 0; i < total && !_cancelled; i += batchSize) {
      final batch = [for (final c in doc.cues.skip(i).take(batchSize)) c.text];
      out.addAll(await _translateBatch(batch, target));
      onProgress?.call(out.length, total);
    }
    if (_cancelled) {
      throw SubtitleProviderException(tr('Tradução cancelada.'));
    }
    return SubtitleDocument(
      cues: [for (var i = 0; i < total; i++) doc.cues[i].withText(out[i])],
      label: tr('{0} (traduzida {1})', [doc.label, targetCode]),
      language: targetCode.toLowerCase(),
    );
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

  Future<List<String>?> _ask(List<String> lines, String target) async {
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
      if (_thinkLess) 'reasoning_effort': 'low',
    };
    for (var attempt = 0; attempt < 3; attempt++) {
      if (_cancelled) return lines;
      body['model'] = model;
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
        if (_modelIndex < _models.length - 1) {
          _modelIndex++;
          continue;
        }
        rethrow;
      }
      if (reply.status == 401 || reply.status == 403) {
        throw SubtitleProviderException(
          tr('{0} recusou a chave. Confirme-a nas definições.', [engine.name]),
        );
      }
      if (reply.status == 429 || reply.status >= 500) {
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
      if (reply.status == 400 && _thinkLess) {
        _thinkLess = false;
        body.remove('reasoning_effort');
        attempt--;
        continue;
      }
      final modelGone =
          reply.status == 404 ||
          (reply.status == 400 && detail.toLowerCase().contains('model'));
      if (modelGone && _modelIndex < _models.length - 1) {
        _modelIndex++;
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
