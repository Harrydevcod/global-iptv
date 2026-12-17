import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'category_info.dart';
import 'profile_scope.dart';

/// Países/línguas preferidos em Filmes e Séries, por perfil. Vazio =
/// automático (todo o catálogo). Por defeito valem para tudo (categorias,
/// filas e destaques); [limitContent] falso = só para os destaques.
class FeaturedPrefs extends ChangeNotifier {
  FeaturedPrefs({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'global_iptv_featured_countries_v1';

  Set<String> _codes = {};
  bool _limitContent = true;
  String? _loadedFor;
  Future<void>? _loading;

  /// Códigos escolhidos ("PT", "BR", "US"...).
  Set<String> get countries => Set.unmodifiable(_codes);

  /// Mostrar só estes países em Filmes e Séries (não só nos destaques).
  bool get limitContent => _limitContent;

  /// Filtro ativo para o conteúdo (categorias e filas).
  bool get filtersContent => _limitContent && _codes.isNotEmpty;

  /// A categoria é de um dos países escolhidos?
  bool allowsCategory(String name) =>
      _codes.isEmpty || _codes.contains(categoryCountry(name).code);

  Future<void> load() {
    if (_loadedFor != activeProfileId) {
      _loading = null;
      _codes = {};
      _limitContent = true;
    }
    return _loading ??= _read();
  }

  Future<void> _read() async {
    _loadedFor = activeProfileId;
    try {
      final raw = await _storage.read(key: scopedKey(_key));
      final data = raw == null ? null : jsonDecode(raw);
      // Formato antigo: só a lista de códigos.
      final list = data is Map ? data['countries'] : data;
      _codes = list is List ? {for (final v in list) '$v'} : {};
      _limitContent = data is Map ? data['limitContent'] != false : true;
    } catch (_) {
      _codes = {};
    }
    if (_codes.isNotEmpty) notifyListeners();
  }

  Future<void> setCountries(Set<String> codes, {bool? limitContent}) async {
    await load();
    _codes = {...codes};
    _limitContent = limitContent ?? _limitContent;
    try {
      await _storage.write(
        key: scopedKey(_key),
        value: jsonEncode({
          'countries': _codes.toList()..sort(),
          'limitContent': _limitContent,
        }),
      );
    } catch (_) {
      // Sem armazenamento: vale só nesta sessão.
    }
    notifyListeners();
  }
}

final featuredPrefs = FeaturedPrefs();
