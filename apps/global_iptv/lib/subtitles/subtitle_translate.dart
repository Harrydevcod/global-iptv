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
  });
  final String id, name, model, keyHelp;
  final Uri endpoint;

  static final gemini = AiEngine(
    id: 'gemini',
    name: 'Google Gemini',
    endpoint: Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions',
    ),
    model: 'gemini-2.5-flash',
    keyHelp: tr('Chave grátis em aistudio.google.com → Get API key.'),
  );

  static final groq = AiEngine(
    id: 'groq',
    name: 'Groq',
    endpoint: Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
    model: 'openai/gpt-oss-20b',
    keyHelp: tr('Chave grátis em console.groq.com → API Keys.'),
  );

  static AiEngine byId(String id) => id == 'groq' ? groq : gemini;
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
    this.batchSize = 40,
    this.retryWait = const Duration(seconds: 20),
  }) : _http = http ?? defaultSubtitleHttp;
  final AiEngine engine;
  final String apiKey;
  final SubtitleHttp _http;
  final int batchSize;
  final Duration retryWait;
  bool _cancelled = false;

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
      'model': engine.model,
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
    };
    for (var attempt = 0; attempt < 3; attempt++) {
      if (_cancelled) return lines;
      final reply = await _http(
        'POST',
        engine.endpoint,
        headers: {'Authorization': 'Bearer ${apiKey.trim()}'},
        body: body,
      );
      if (reply.status == 401 || reply.status == 403) {
        throw SubtitleProviderException(
          tr('{0} recusou a chave. Confirme-a nas definições.', [engine.name]),
        );
      }
      if (reply.status == 429 || reply.status >= 500) {
        await Future<void>.delayed(retryWait * (attempt + 1));
        continue;
      }
      if (reply.status != 200) {
        throw SubtitleProviderException(
          '${engine.name} respondeu ${reply.status}.',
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
