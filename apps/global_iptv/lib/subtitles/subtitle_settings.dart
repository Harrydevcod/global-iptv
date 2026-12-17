import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'subtitle_providers.dart';

/// Chaves dos "plugins" de legendas e idiomas preferidos. Ficam no
/// armazenamento seguro do aparelho, nunca no repositório.
class SubtitleSettings {
  SubtitleSettings({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  static const _key = 'global_iptv_subtitles_v1';
  final FlutterSecureStorage _storage;
  Future<void>? _loading;

  String openSubtitlesKey = '';
  String subdlKey = '';

  /// Tradução por IA: fornecedor ("gemini" ou "groq") e chave.
  String aiProvider = 'gemini';
  String aiKey = '';

  /// Idiomas a procurar, por ordem de preferência.
  List<String> languages = ['pt-pt', 'pt-br', 'en'];

  Future<void> load() => _loading ??= () async {
    try {
      final raw = await _storage.read(key: _key);
      final data = raw == null ? null : jsonDecode(raw);
      if (data is! Map) return;
      openSubtitlesKey = '${data['os'] ?? ''}';
      subdlKey = '${data['subdl'] ?? ''}';
      aiProvider = data['ai'] == 'groq' ? 'groq' : 'gemini';
      aiKey = '${data['aiKey'] ?? ''}';
      final langs = data['langs'];
      if (langs is List && langs.isNotEmpty) {
        languages = [for (final l in langs) '$l'];
      }
    } catch (_) {
      // Dados ilegíveis: valores por defeito.
    }
  }();

  Future<void> save() async {
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode({
          'os': openSubtitlesKey.trim(),
          'subdl': subdlKey.trim(),
          'ai': aiProvider,
          'aiKey': aiKey.trim(),
          'langs': languages,
        }),
      );
    } catch (_) {
      // Sem armazenamento: vale só nesta sessão.
    }
  }

  /// Fornecedores com chave configurada.
  List<SubtitleProvider> providers({SubtitleHttp? http}) => [
    OpenSubtitlesProvider(apiKey: openSubtitlesKey, http: http),
    SubDlProvider(apiKey: subdlKey, http: http),
  ].where((p) => p.configured).toList();
}

final subtitleSettings = SubtitleSettings();

/// Idiomas oferecidos na pesquisa.
const subtitleLanguages = <String, String>{
  'pt-pt': 'Português (PT)',
  'pt-br': 'Português (BR)',
  'en': 'Inglês',
  'es': 'Espanhol',
  'fr': 'Francês',
};
