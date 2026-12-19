import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'm3u.dart';
import 'profile_scope.dart';

/// Chave de um filme/episódio sem a palavra-passe: num URL Xtream
/// (`/movie|series/<user>/<pass>/<id>.<ext>`) usa servidor+utilizador+id.
String vodKey(PlaylistEntry entry) {
  final url = entry.url;
  final s = url.pathSegments;
  for (final kind in const ['movie', 'series']) {
    final i = s.lastIndexOf(kind);
    if (i >= 0 && s.length == i + 4) {
      final id = s[i + 3].split('.').first;
      return '$kind|${url.host}:${url.port}|${s[i + 1]}|$id';
    }
  }
  return 'url|$url';
}

class WatchEntry {
  const WatchEntry({
    required this.entry,
    required this.position,
    required this.duration,
    required this.updated,
  });
  final PlaylistEntry entry;
  final Duration position, duration;
  final DateTime updated;

  double get fraction => duration.inMilliseconds <= 0
      ? 0
      : (position.inMilliseconds / duration.inMilliseconds).clamp(0, 1);
}

/// "Continuar a ver" de filmes e episódios (armazenamento seguro: os URLs
/// levam credenciais).
class WatchProgress {
  WatchProgress({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'global_iptv_progress_v1';
  static const maxItems = 20;

  /// Abaixo disto não vale a pena retomar; acima de 95% conta como visto.
  static const minResume = Duration(seconds: 30);
  static const finishedAt = 0.95;

  /// Avisado a cada registo (o conteúdo local guarda "visto" por ficheiro).
  void Function(PlaylistEntry entry, Duration position, Duration duration)?
  onRecord;

  final _items = <String, WatchEntry>{};
  Future<void>? _loading;

  Future<void> load() => _loading ??= _read();

  /// Troca de perfil: o próximo [load] lê o perfil ativo.
  void reset() {
    _items.clear();
    _loading = null;
  }

  /// Apaga os dados guardados do perfil ativo (ao remover o perfil).
  Future<void> wipe() async {
    reset();
    await _storage.delete(key: scopedKey(_key));
  }

  Future<void> _read() async {
    try {
      final raw = await _storage.read(key: scopedKey(_key));
      final data = raw == null ? null : jsonDecode(raw);
      if (data is! List) return;
      for (final row in data.whereType<Map>()) {
        final url = Uri.tryParse('${row['url']}');
        final title = row['title'];
        final pos = row['pos'], dur = row['dur'], at = row['at'];
        if (url == null || title is! String || pos is! int || dur is! int) {
          continue;
        }
        final entry = PlaylistEntry(title: title, url: url);
        _items[vodKey(entry)] = WatchEntry(
          entry: entry,
          position: Duration(milliseconds: pos),
          duration: Duration(milliseconds: dur),
          updated: DateTime.fromMillisecondsSinceEpoch(at is int ? at : 0),
        );
      }
    } catch (_) {
      // Dados ilegíveis: começa vazio.
    }
  }

  Future<void> _save() => _storage.write(
    key: scopedKey(_key),
    value: jsonEncode([
      for (final w in inProgress)
        {
          'title': w.entry.title,
          'url': '${w.entry.url}',
          'pos': w.position.inMilliseconds,
          'dur': w.duration.inMilliseconds,
          'at': w.updated.millisecondsSinceEpoch,
        },
    ]),
  );

  /// Por ver até ao fim, do mais recente para o mais antigo.
  List<WatchEntry> get inProgress =>
      _items.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));

  /// Onde retomar, ou null (pouco visto, já visto ou sem registo).
  Duration? resumeAt(PlaylistEntry entry) {
    final w = _items[vodKey(entry)];
    if (w == null || w.position < minResume) return null;
    return w.position;
  }

  Future<void> record(
    PlaylistEntry entry,
    Duration position,
    Duration duration, {
    DateTime? now,
  }) async {
    if (isPrivateUrl(entry.url)) return;
    onRecord?.call(entry, position, duration);
    await load();
    final key = vodKey(entry);
    if (duration > Duration.zero &&
        position.inMilliseconds >= duration.inMilliseconds * finishedAt) {
      if (_items.remove(key) != null) await _save();
      return;
    }
    if (position < minResume) return;
    _items[key] = WatchEntry(
      entry: entry,
      position: position,
      duration: duration,
      updated: now ?? DateTime.now(),
    );
    final ordered = inProgress;
    for (final old in ordered.skip(maxItems)) {
      _items.remove(vodKey(old.entry));
    }
    await _save();
  }

  Future<void> forget(PlaylistEntry entry) async {
    await load();
    if (_items.remove(vodKey(entry)) != null) await _save();
  }

  /// Apaga todo o "Continuar a ver" do perfil ativo.
  Future<void> clearAll() async {
    await load();
    if (_items.isEmpty) return;
    _items.clear();
    await _save();
  }
}

/// Progresso partilhado pela app.
final watchProgress = WatchProgress();
