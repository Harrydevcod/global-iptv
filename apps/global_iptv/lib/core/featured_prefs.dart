import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'profile_scope.dart';

/// Países/línguas preferidos para os destaques de filmes e séries, por
/// perfil. Vazio = automático (todo o catálogo).
class FeaturedPrefs extends ChangeNotifier {
  FeaturedPrefs({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'global_iptv_featured_countries_v1';

  Set<String> _codes = {};
  String? _loadedFor;
  Future<void>? _loading;

  /// Códigos escolhidos ("PT", "BR", "US"...).
  Set<String> get countries => Set.unmodifiable(_codes);

  Future<void> load() {
    if (_loadedFor != activeProfileId) {
      _loading = null;
      _codes = {};
    }
    return _loading ??= _read();
  }

  Future<void> _read() async {
    _loadedFor = activeProfileId;
    try {
      final raw = await _storage.read(key: scopedKey(_key));
      final data = raw == null ? null : jsonDecode(raw);
      _codes = data is List ? {for (final v in data) '$v'} : {};
    } catch (_) {
      _codes = {};
    }
    if (_codes.isNotEmpty) notifyListeners();
  }

  Future<void> setCountries(Set<String> codes) async {
    await load();
    _codes = {...codes};
    try {
      await _storage.write(
        key: scopedKey(_key),
        value: jsonEncode(_codes.toList()..sort()),
      );
    } catch (_) {
      // Sem armazenamento: vale só nesta sessão.
    }
    notifyListeners();
  }
}

final featuredPrefs = FeaturedPrefs();
