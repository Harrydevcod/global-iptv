// "Resumo até aqui" com IA (ideia do X-Ray Recaps da Prime Video): usa a
// chave Gemini/Groq das legendas. Só conta o que já aconteceu nos episódios
// vistos, para não estragar surpresas. Guarda cada resumo no aparelho.
// Igual a apps/global_iptv_web/src/core/recap.ts.

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../subtitles/subtitle_providers.dart';
import '../subtitles/subtitle_settings.dart';
import '../subtitles/subtitle_translate.dart';

class RecapRequest {
  const RecapRequest({
    required this.seriesId,
    required this.seriesName,
    required this.watched,
    required this.upTo,
    required this.language,
    this.year = 0,
    this.plot = '',
  });
  final String seriesId, seriesName, plot, upTo, language;
  final int year;

  /// Episódios vistos por ordem (nome, sinopse); o último é onde parou.
  final List<(String, String)> watched;
}

const _maxEpisodes = 30;

List<Map<String, String>> recapMessages(RecapRequest r) {
  final eps = r.watched.length > _maxEpisodes
      ? r.watched.sublist(r.watched.length - _maxEpisodes)
      : r.watched;
  final lines = [
    for (final (name, plot) in eps)
      () {
        final p = plot.replaceAll(RegExp(r'\s+'), ' ').trim();
        final cut = p.length > 300 ? p.substring(0, 300) : p;
        return '- $name${cut.isEmpty ? '' : ': $cut'}';
      }(),
  ];
  final plot = r.plot.length > 500 ? r.plot.substring(0, 500) : r.plot;
  return [
    {
      'role': 'system',
      'content':
          'És o assistente de uma app de TV. Escreve em ${r.language} um '
          'resumo do que aconteceu na série até ao ponto indicado, para quem '
          'volta a ver depois de uma pausa. Máximo 120 palavras, 2 parágrafos '
          'curtos, sem listas nem títulos. NUNCA contes nada que aconteça '
          'depois desse ponto. Usa as sinopses dadas; se conheceres a série '
          'podes completar, mas se não tiveres a certeza não inventes nomes '
          'nem acontecimentos.',
    },
    {
      'role': 'user',
      'content': [
        'Série: ${r.seriesName}${r.year > 0 ? ' (${r.year})' : ''}',
        if (plot.isNotEmpty) 'Sinopse: $plot',
        'Parou em: ${r.upTo}',
        if (lines.isNotEmpty) 'Episódios vistos:\n${lines.join('\n')}',
      ].join('\n'),
    },
  ];
}

class RecapException implements Exception {
  const RecapException(this.message);
  final String message;
  @override
  String toString() => message;
}

class RecapService {
  RecapService({FlutterSecureStorage? storage, SubtitleHttp? http})
    : _storage = storage ?? const FlutterSecureStorage(),
      _http = http ?? defaultSubtitleHttp;
  final FlutterSecureStorage _storage;
  final SubtitleHttp _http;

  String _key(RecapRequest r) =>
      'global_iptv_recap_${r.seriesId}_${r.upTo}_${r.language}'.replaceAll(
        RegExp('[^A-Za-z0-9_]'),
        '_',
      );

  Future<String?> cached(RecapRequest r) => _storage.read(key: _key(r));

  Future<bool> hasKey() async {
    await subtitleSettings.load();
    return subtitleSettings.aiKey.trim().isNotEmpty;
  }

  /// Pede o resumo à IA. Lança [RecapException] se falhar.
  Future<String> fetch(RecapRequest r) async {
    final hit = await cached(r);
    if (hit != null && hit.isNotEmpty) return hit;
    await subtitleSettings.load();
    final key = subtitleSettings.aiKey.trim();
    if (key.isEmpty) throw const RecapException('sem-chave');
    final engine = AiEngine.byId(subtitleSettings.aiProvider);
    final reply = await _http(
      'POST',
      engine.endpoint,
      headers: {'Authorization': 'Bearer $key'},
      body: {
        'model': engine.model,
        'temperature': 0.3,
        'messages': recapMessages(r),
      },
    );
    if (reply.status != 200) throw RecapException('IA ${reply.status}');
    final data = reply.json;
    final content = data is Map
        ? '${(((data['choices'] as List?)?.firstOrNull as Map?)?['message'] as Map?)?['content'] ?? ''}'
        : '';
    final text = content
        .replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '')
        .trim();
    if (text.isEmpty) throw const RecapException('IA sem resposta');
    try {
      await _storage.write(key: _key(r), value: text);
    } catch (_) {}
    return text;
  }
}

final recapService = RecapService();
