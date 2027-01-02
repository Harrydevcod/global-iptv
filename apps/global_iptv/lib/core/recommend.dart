// Recomendações sem servidor, como as filas das plataformas de streaming:
// "Porque viu X" (mesma categoria, mais bem avaliados, ainda por ver) e
// "Escolhidos para si" (as categorias que mais vê).
// Igual a apps/global_iptv_web/src/core/recommend.ts.
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'profile_scope.dart';
import 'xtream.dart';

class Watched {
  const Watched(this.id, this.categoryId, this.name, this.at);
  final String id, categoryId, name;
  final DateTime at;

  Map<String, Object> toJson() => {
    'id': id,
    'c': categoryId,
    'n': name,
    'at': at.millisecondsSinceEpoch,
  };

  static Watched? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], c = json['c'], n = json['n'], at = json['at'];
    if (id is! String || c is! String || at is! int) return null;
    return Watched(
      id,
      c,
      n is String ? n : '',
      DateTime.fromMillisecondsSinceEpoch(at),
    );
  }
}

/// Peso de cada categoria: os vistos mais recentes contam mais.
Map<String, double> categoryAffinity(List<Watched> history) {
  final out = <String, double>{};
  for (var i = 0; i < history.length; i++) {
    final c = history[i].categoryId;
    out[c] = (out[c] ?? 0) + 1 / (1 + i * 0.25);
  }
  return out;
}

double _rating(XtreamItem i) =>
    double.tryParse(i.rating.replaceAll(',', '.')) ?? 0;

double _score(XtreamItem i) =>
    _rating(i) * 10 + (i.added / 1e9).clamp(0, 10).toDouble();

/// "Porque viu {seed}": mesma categoria, ainda por ver, melhores e mais
/// novos primeiro.
List<XtreamItem> becauseYouWatched(
  Watched seed,
  List<XtreamItem> all,
  Set<String> seen, {
  int limit = 20,
}) =>
    (all
            .where(
              (i) =>
                  i.categoryId == seed.categoryId &&
                  i.id != seed.id &&
                  !seen.contains(i.id),
            )
            .toList()
          ..sort((a, b) => _score(b).compareTo(_score(a))))
        .take(limit)
        .toList();

/// "Escolhidos para si": mistura as 3 categorias preferidas, sem repetir o
/// que já viu.
List<XtreamItem> pickedForYou(
  List<XtreamItem> all,
  Map<String, double> affinity,
  Set<String> seen, {
  int limit = 20,
}) {
  final top =
      (affinity.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .take(3)
          .map((e) => e.key)
          .toList();
  if (top.isEmpty) return const [];
  final lists = [
    for (final c in top)
      all.where((i) => i.categoryId == c && !seen.contains(i.id)).toList()
        ..sort((a, b) => _score(b).compareTo(_score(a))),
  ];
  final out = <XtreamItem>[];
  for (var k = 0; out.length < limit && lists.any((l) => k < l.length); k++) {
    for (final l in lists) {
      if (k < l.length && out.length < limit) out.add(l[k]);
    }
  }
  return out;
}

/// Filmes e séries abertos (por perfil), do mais recente para o mais antigo.
class WatchHistory {
  WatchHistory({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'global_iptv_vod_history_v1';
  static const max = 100;
  final FlutterSecureStorage _storage;
  List<Watched> _items = const [];
  String? _scope;

  List<Watched> get items => _items;

  Future<void> load() async {
    final scope = scopedKey(_key);
    if (_scope == scope) return;
    _scope = scope;
    try {
      final raw = await _storage.read(key: scope);
      final json = raw == null ? null : jsonDecode(raw);
      _items = json is List
          ? [for (final j in json) ?Watched.fromJson(j)]
          : const [];
    } catch (_) {
      _items = const [];
    }
  }

  Future<void> add(XtreamItem item, {DateTime? now}) async {
    if (item.kind == XtreamKind.live) return;
    await load();
    _items = [
      Watched(item.id, item.categoryId, item.name, now ?? DateTime.now()),
      ..._items.where((w) => w.id != item.id),
    ].take(max).toList();
    try {
      await _storage.write(
        key: _scope!,
        value: jsonEncode([for (final w in _items) w.toJson()]),
      );
    } catch (_) {}
  }

  Future<void> clear() async {
    await load();
    _items = const [];
    await _storage.delete(key: _scope!);
  }
}

final watchHistory = WatchHistory();
