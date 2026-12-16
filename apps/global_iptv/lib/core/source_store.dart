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
  SourceStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'global_iptv_xtream_sources_v1';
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
