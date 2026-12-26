import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/api_keys.dart';
import 'subtitle_providers.dart';

/// Chaves dos "plugins" de legendas e idiomas preferidos. Ficam no
/// armazenamento seguro do aparelho, nunca no repositório.
class SubtitleSettings {
  SubtitleSettings({FlutterSecureStorage? storage, ApiKeyVault? keys})
    : _storage = storage ?? const FlutterSecureStorage(),
      _vault = keys ?? apiKeys;
  final ApiKeyVault _vault;
  static const _key = 'global_iptv_subtitles_v1';
  final FlutterSecureStorage _storage;
  Future<void>? _loading;

  String openSubtitlesKey = '';
  String subdlKey = '';

  /// Tradução por IA: fornecedor ("gemini" ou "groq") e chave.
  String aiProvider = 'gemini';
  String aiKey = '';

  /// Motor da tradução de legendas: "gemini", "groq" ou "deepl" (vazio =
  /// o mesmo da IA).
  String translateEngine = '';
  String get translateWith =>
      translateEngine.isEmpty ? aiProvider : translateEngine;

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
      final tr = '${data['tr'] ?? ''}';
      translateEngine = const ['gemini', 'groq', 'deepl'].contains(tr)
          ? tr
          : '';
      final langs = data['langs'];
      if (langs is List && langs.isNotEmpty) {
        languages = [for (final l in langs) '$l'];
      }
    } catch (_) {
      // Dados ilegíveis: valores por defeito.
    }
    await _fromVault();
  }();

  static ApiService serviceOf(String provider) => switch (provider) {
    'groq' => ApiService.groq,
    'deepl' => ApiService.deepl,
    _ => ApiService.gemini,
  };

  /// Guarda o motor e a chave escolhidos na janela de tradução. Uma chave
  /// colada no motor errado vai para o serviço a que pertence.
  Future<void> saveTranslate(String engine, String key) async {
    final kinds = ApiKeyVault.detect(key);
    if (kinds.length == 1 && kinds.first == ApiService.deepl) {
      engine = 'deepl';
    } else if (kinds.length == 1 && kinds.first == ApiService.groq) {
      engine = 'groq';
    } else if (kinds.contains(ApiService.gemini)) {
      engine = 'gemini';
    }
    translateEngine = engine;
    if (engine == 'deepl') {
      await _vault.setAll({ApiService.deepl: key});
      await save();
    } else {
      aiProvider = engine;
      aiKey = key;
      await save();
    }
  }

  /// As chaves vivem no cofre único ([ApiKeyVault]). Chaves antigas, ainda
  /// guardadas aqui, passam para o cofre na primeira leitura.
  Future<void> _fromVault() async {
    await _vault.load();
    final legacy = <ApiService, String>{
      if (!_vault.has(ApiService.openSubtitles) && openSubtitlesKey.isNotEmpty)
        ApiService.openSubtitles: openSubtitlesKey,
      if (!_vault.has(ApiService.subdl) && subdlKey.isNotEmpty)
        ApiService.subdl: subdlKey,
      if (!_vault.has(serviceOf(aiProvider)) && aiKey.isNotEmpty)
        serviceOf(aiProvider): aiKey,
    };
    if (legacy.isNotEmpty) {
      await _vault.setAll(legacy);
      await save();
    }
    reloadKeys();
  }

  /// Lê de novo as chaves do cofre (depois do ecrã "Chaves de API"). Se o
  /// fornecedor de IA escolhido não tiver chave e o outro tiver, usa o outro.
  void reloadKeys() {
    openSubtitlesKey = _vault.key(ApiService.openSubtitles);
    subdlKey = _vault.key(ApiService.subdl);
    if (!_vault.has(serviceOf(aiProvider))) {
      final other = aiProvider == 'groq' ? 'gemini' : 'groq';
      if (_vault.has(serviceOf(other))) aiProvider = other;
    }
    aiKey = _vault.key(serviceOf(aiProvider));
  }

  /// Chave guardada de um fornecedor de IA (para trocar no seletor).
  String keyFor(String provider) => _vault.key(serviceOf(provider));

  Future<void> save() async {
    // Uma chave da Groq colada com Gemini escolhido (ou o contrário) muda o
    // fornecedor sozinha.
    final kinds = ApiKeyVault.detect(aiKey);
    if (kinds.length == 1 && kinds.first == ApiService.groq) {
      aiProvider = 'groq';
    } else if (kinds.contains(ApiService.gemini)) {
      aiProvider = 'gemini';
    }
    await _vault.setAll({
      ApiService.openSubtitles: openSubtitlesKey,
      ApiService.subdl: subdlKey,
      serviceOf(aiProvider): aiKey,
    });
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode({
          'ai': aiProvider,
          'tr': translateEngine,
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
