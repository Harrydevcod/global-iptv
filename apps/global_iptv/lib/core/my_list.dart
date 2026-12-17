import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'profile_scope.dart';

/// "A minha lista": filmes e séries guardados para ver depois, por perfil.
/// Guarda só "conta|tipo|id" (nunca a palavra-passe nem o endereço).
class MyList {
  MyList({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'global_iptv_my_list_v1';

  List<String> _ids = [];
  String? _loadedFor;
  Future<void>? _loading;

  /// Lê a lista do perfil ativo (volta a ler se o perfil mudou).
  Future<void> load() {
    if (_loadedFor != activeProfileId) {
      _loading = null;
      _ids = [];
    }
    return _loading ??= _read();
  }

  Future<void> _read() async {
    _loadedFor = activeProfileId;
    try {
      final raw = await _storage.read(key: scopedKey(_key));
      final data = raw == null ? null : jsonDecode(raw);
      _ids = data is List ? [for (final v in data) '$v'] : [];
    } catch (_) {
      _ids = [];
    }
  }

  static String idOf(String account, String kind, String id) =>
      '$account|$kind|$id';

  bool contains(String account, String kind, String id) =>
      _ids.contains(idOf(account, kind, id));

  /// Ordem: o último acrescentado primeiro.
  int order(String account, String kind, String id) =>
      _ids.indexOf(idOf(account, kind, id));

  /// Acrescenta ou tira; devolve true se ficou na lista.
  Future<bool> toggle(String account, String kind, String id) async {
    await load();
    final key = idOf(account, kind, id);
    final added = !_ids.remove(key);
    if (added) _ids.insert(0, key);
    if (_ids.length > 500) _ids = _ids.take(500).toList();
    try {
      await _storage.write(key: scopedKey(_key), value: jsonEncode(_ids));
    } catch (_) {
      // Sem armazenamento: vale só nesta sessão.
    }
    return added;
  }

  Future<void> clear() async {
    _ids = [];
    try {
      await _storage.delete(key: scopedKey(_key));
    } catch (_) {}
  }
}

final myList = MyList();
