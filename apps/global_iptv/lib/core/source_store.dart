import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SavedSource {
  const SavedSource({
    required this.name,
    required this.server,
    required this.username,
    required this.password,
  });
  final String name, server, username, password;
  Map<String, String> toJson() => {
    'name': name,
    'server': server,
    'username': username,
    'password': password,
  };
  static SavedSource fromJson(Map<String, dynamic> value) => SavedSource(
    name: value['name'] as String,
    server: value['server'] as String,
    username: value['username'] as String,
    password: value['password'] as String,
  );
}

class SourceStore {
  SourceStore({FlutterSecureStorage? storage, String? key})
    : _storage = storage ?? const FlutterSecureStorage(),
      _key = key ?? 'global_iptv_xtream_sources_v1';
  final FlutterSecureStorage _storage;
  final String _key;

  /// Conta principal da app (separada das fontes das ferramentas de teste).
  static SourceStore account({FlutterSecureStorage? storage}) =>
      SourceStore(storage: storage, key: 'global_iptv_account_v1');
  Future<List<SavedSource>> read() async {
    final value = await _storage.read(key: _key);
    if (value == null) return [];
    final data = jsonDecode(value);
    if (data is! List) throw const FormatException('Invalid source data');
    return data
        .map(
          (entry) =>
              SavedSource.fromJson(Map<String, dynamic>.from(entry as Map)),
        )
        .toList();
  }

  Future<void> save(List<SavedSource> sources) => _storage.write(
    key: _key,
    value: jsonEncode(sources.map((source) => source.toJson()).toList()),
  );
}
