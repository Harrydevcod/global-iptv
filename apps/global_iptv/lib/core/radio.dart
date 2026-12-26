import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'audio_session.dart';
import 'profile_scope.dart';

class RadioStation {
  const RadioStation({
    required this.id,
    required this.name,
    required this.url,
    this.country = '',
    this.tags = '',
    this.image = '',
  });
  final String id, name, url, country, tags, image;

  static RadioStation? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = '${value['stationuuid'] ?? ''}'.trim();
    final name = '${value['name'] ?? ''}'.trim();
    final resolved = '${value['url_resolved'] ?? ''}'.trim();
    final url = resolved.isEmpty ? '${value['url'] ?? ''}'.trim() : resolved;
    final uri = Uri.tryParse(url);
    if (id.isEmpty ||
        name.isEmpty ||
        uri == null ||
        !uri.hasAuthority ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    final artwork = '${value['favicon'] ?? ''}'.trim();
    final artworkUri = Uri.tryParse(artwork);
    final safeArtwork =
        artworkUri != null &&
            artworkUri.hasAuthority &&
            artworkUri.userInfo.isEmpty &&
            (artworkUri.isScheme('http') || artworkUri.isScheme('https'))
        ? artwork
        : '';
    return RadioStation(
      id: id,
      name: name,
      url: url,
      country: '${value['countrycode'] ?? ''}',
      tags: '${value['tags'] ?? ''}',
      image: safeArtwork,
    );
  }

  Map<String, String> toJson() => {
    'stationuuid': id,
    'name': name,
    'url_resolved': url,
    'countrycode': country,
    'tags': tags,
    'favicon': image,
  };
  AudioTrack toTrack() => AudioTrack(
    path: url,
    title: name,
    subtitle: country,
    cover: image.isEmpty ? null : image,
    group: 'Rádio',
    live: true,
    source: 'radio',
  );
}

/// Diretório público; não envia dados de contas IPTV.
class RadioDirectory {
  RadioDirectory({HttpClient Function()? client})
    : _client = client ?? HttpClient.new;
  final HttpClient Function() _client;

  Future<List<RadioStation>> search({
    String country = 'CV',
    String name = '',
    String tag = '',
  }) async {
    final query = <String, String>{
      'limit': '200',
      'hidebroken': 'true',
      'order': 'clickcount',
      'reverse': 'true',
      if (country.isNotEmpty) 'countrycode': country,
      if (name.trim().isNotEmpty) 'name': name.trim(),
      if (tag.trim().isNotEmpty) 'tag': tag.trim(),
    };
    final client = _client()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client
          .getUrl(
            Uri.https(
              'de1.api.radio-browser.info',
              '/json/stations/search',
              query,
            ),
          )
          .timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.userAgentHeader, 'GlobalIPTV/0.26');
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode != 200) {
        throw const FormatException('Radio directory unavailable');
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 10))) {
        bytes.addAll(chunk);
        if (bytes.length > 2 * 1024 * 1024) {
          throw const FormatException('Radio response too large');
        }
      }
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! List) {
        throw const FormatException('Invalid radio response');
      }
      return [for (final item in decoded) ?RadioStation.fromJson(item)];
    } finally {
      client.close(force: true);
    }
  }
}

/// Favoritos e última pesquisa ficam no dispositivo e separados por perfil.
class RadioStore {
  RadioStore({FlutterSecureStorage? storage, String? profileKey})
    : _storage = storage ?? const FlutterSecureStorage(),
      _key = profileKey ?? scopedKey('global_radio_v1');
  final FlutterSecureStorage _storage;
  final String _key;
  List<RadioStation> favorites = [];
  List<RadioStation> cached = [];
  String cacheKey = '';

  Future<void> load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return;
      final data = jsonDecode(raw);
      if (data is! Map) return;
      favorites = [
        for (final item
            in (data['favorites'] is List ? data['favorites'] as List : []))
          ?RadioStation.fromJson(item),
      ];
      cached = [
        for (final item
            in (data['cached'] is List ? data['cached'] as List : []))
          ?RadioStation.fromJson(item),
      ];
      cacheKey = '${data['cacheKey'] ?? ''}';
    } catch (_) {
      /* Dados inválidos não bloqueiam a rádio. */
    }
  }

  bool isFavorite(RadioStation station) =>
      favorites.any((s) => s.id == station.id);

  Future<void> wipe() => _storage.delete(key: _key);
  Future<void> toggle(RadioStation station) async {
    if (isFavorite(station)) {
      favorites.removeWhere((s) => s.id == station.id);
    } else {
      favorites.add(station);
    }
    await save();
  }

  Future<void> save() => _storage.write(
    key: _key,
    value: jsonEncode({
      'favorites': [for (final s in favorites) s.toJson()],
      'cached': [for (final s in cached) s.toJson()],
      'cacheKey': cacheKey,
    }),
  );
}
