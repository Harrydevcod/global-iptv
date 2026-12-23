import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:xml/xml.dart';

import 'audio_session.dart';
import 'profile_scope.dart';
import 'user_country.dart';

Uri? podcastHttpUri(String value) {
  final uri = Uri.tryParse(value.trim());
  return uri != null &&
          uri.hasAuthority &&
          uri.userInfo.isEmpty &&
          (uri.isScheme('https') || uri.isScheme('http'))
      ? uri
      : null;
}

class PodcastEpisode {
  const PodcastEpisode({required this.title, required this.url});
  final String title;
  final String url;
  AudioTrack toTrack(
    String show, {
    void Function(Duration, Duration, bool)? onProgress,
  }) => AudioTrack(
    path: url,
    title: title,
    subtitle: show,
    group: show,
    restricted: true,
    source: 'podcast',
    onProgress: onProgress,
  );
}

class PodcastSearchResult {
  const PodcastSearchResult({
    required this.title,
    required this.author,
    required this.feedUrl,
  });
  final String title, author, feedUrl;

  static PodcastSearchResult? fromJson(Object? value) {
    if (value is! Map || value['kind'] != 'podcast') return null;
    final title = '${value['collectionName'] ?? value['trackName'] ?? ''}'
        .trim();
    final url = '${value['feedUrl'] ?? ''}'.trim();
    if (title.isEmpty || podcastHttpUri(url) == null) return null;
    return PodcastSearchResult(
      title: title,
      author: '${value['artistName'] ?? ''}'.trim(),
      feedUrl: url,
    );
  }
}

class PodcastFeed {
  const PodcastFeed({
    required this.title,
    required this.url,
    required this.episodes,
  });
  final String title;
  final String url;
  final List<PodcastEpisode> episodes;

  static PodcastFeed parse(String body, Uri source) {
    if (body.contains('<!DOCTYPE') || body.contains('<!ENTITY')) {
      throw const FormatException('Unsupported XML declaration');
    }
    final document = XmlDocument.parse(body);
    final channels = document.findAllElements('channel');
    if (channels.isEmpty) throw const FormatException('Invalid RSS feed');
    final channel = channels.first;
    final title =
        channel.findElements('title').firstOrNull?.innerText.trim() ?? '';
    if (title.isEmpty) throw const FormatException('Missing podcast title');
    final episodes = <PodcastEpisode>[];
    for (final item in channel.findElements('item').take(500)) {
      final name =
          item.findElements('title').firstOrNull?.innerText.trim() ?? '';
      final enclosures = item.findElements('enclosure');
      if (name.isEmpty || enclosures.isEmpty) continue;
      final raw = enclosures.first.getAttribute('url') ?? '';
      final relative = Uri.tryParse(raw);
      if (raw.isEmpty || relative == null) continue;
      final uri = podcastHttpUri(source.resolveUri(relative).toString());
      if (uri != null) {
        episodes.add(PodcastEpisode(title: name, url: uri.toString()));
      }
    }
    return PodcastFeed(
      title: title,
      url: source.toString(),
      episodes: episodes,
    );
  }
}

class PodcastDirectory {
  PodcastDirectory({HttpClient Function()? client, String Function()? country})
    : _client = client ?? HttpClient.new,
      _country = country ?? (() => userCountry.or('PT'));
  final HttpClient Function() _client;
  final String Function() _country;

  /// Pesquisa no catálogo do país do utilizador; se esse catálogo não
  /// existir ou não tiver nada, tenta o de Portugal.
  Future<List<PodcastSearchResult>> search(String term) async {
    final country = _country();
    if (country == 'PT') return _search(term, 'PT');
    try {
      final found = await _search(term, country);
      if (found.isNotEmpty) return found;
    } catch (_) {}
    return _search(term, 'PT');
  }

  Future<List<PodcastSearchResult>> _search(String term, String country) async {
    final query = term.trim();
    if (query.isEmpty) return [];
    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': query,
      'media': 'podcast',
      'entity': 'podcast',
      'country': country,
      'limit': '50',
    });
    final client = _client()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.userAgentHeader, 'GlobalIPTV/0.27');
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode != 200) {
        throw const FormatException('Podcast directory unavailable');
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 10))) {
        bytes.addAll(chunk);
        if (bytes.length > 2 * 1024 * 1024) {
          throw const FormatException('Response too large');
        }
      }
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map || decoded['results'] is! List) {
        throw const FormatException('Invalid podcast response');
      }
      return [
        for (final item in decoded['results'] as List)
          ?PodcastSearchResult.fromJson(item),
      ];
    } finally {
      client.close(force: true);
    }
  }

  Future<PodcastFeed> fetch(String address) async {
    final uri = podcastHttpUri(address);
    if (uri == null) throw const FormatException('Invalid feed URL');
    final client = _client()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.userAgentHeader, 'GlobalIPTV/0.27');
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode != 200) {
        throw const FormatException('Feed unavailable');
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 10))) {
        bytes.addAll(chunk);
        if (bytes.length > 4 * 1024 * 1024) {
          throw const FormatException('Feed too large');
        }
      }
      return PodcastFeed.parse(utf8.decode(bytes), uri);
    } finally {
      client.close(force: true);
    }
  }
}

class PodcastStore {
  PodcastStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage(),
      _key = scopedKey('global_podcasts_v1'),
      _progressKey = scopedKey('global_podcast_progress_v1');
  final FlutterSecureStorage _storage;
  final String _key;
  final String _progressKey;
  static final Map<String, Future<void>> _pendingProgress = {};
  Map<String, String> subscriptions = {};
  Map<String, int> progress = {};

  Future<void> load() async {
    try {
      final raw = await _storage.read(key: _key);
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is Map) {
        subscriptions = {
          for (final e in decoded.entries)
            if (e.key is String &&
                e.value is String &&
                podcastHttpUri(e.key as String) != null)
              e.key as String: e.value as String,
        };
      }
    } catch (_) {
      subscriptions = {};
    }
    try {
      await flush().catchError((_) {});
      final raw = await _storage.read(key: _progressKey);
      final data = raw == null ? null : jsonDecode(raw);
      if (data is Map) {
        progress = {
          for (final entry in data.entries)
            if (entry.key is String &&
                entry.value is int &&
                (entry.value as int) > 0)
              entry.key as String: entry.value as int,
        };
      }
    } catch (_) {
      progress = {};
    }
  }

  Future<void> add(PodcastFeed feed) async {
    final next = {...subscriptions, feed.url: feed.title};
    await _storage.write(key: _key, value: jsonEncode(next));
    subscriptions = next;
  }

  Future<void> remove(String url) async {
    final next = {...subscriptions}..remove(url);
    await _storage.write(key: _key, value: jsonEncode(next));
    subscriptions = next;
  }

  Duration resumeFor(String episodeUrl) =>
      Duration(milliseconds: progress[episodeUrl] ?? 0);

  void record(
    String episodeUrl,
    Duration position,
    Duration duration,
    bool done,
  ) {
    if (privateMode) return;
    if (!done && position <= Duration.zero && duration <= Duration.zero) return;
    if (done || position <= Duration.zero) {
      progress.remove(episodeUrl);
    } else {
      progress.remove(episodeUrl);
      progress[episodeUrl] = position.inMilliseconds;
      while (progress.length > 500) {
        progress.remove(progress.keys.first);
      }
    }
    final value = jsonEncode(progress);
    final previous = _pendingProgress[_progressKey] ?? Future<void>.value();
    final write = previous
        .catchError((_) {})
        .then((_) => _storage.write(key: _progressKey, value: value))
        .catchError((_) {});
    _pendingProgress[_progressKey] = write;
    unawaited(
      write.whenComplete(() {
        if (identical(_pendingProgress[_progressKey], write)) {
          _pendingProgress.remove(_progressKey);
        }
      }),
    );
  }

  Future<void> flush() =>
      _pendingProgress[_progressKey] ?? Future<void>.value();
  Future<void> wipe() async {
    await flush().catchError((_) {});
    await Future.wait([
      _storage.delete(key: _key),
      _storage.delete(key: _progressKey),
    ]);
  }
}
