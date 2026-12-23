// O que a app aprende por série (como as plataformas de streaming): onde
// está o genérico de abertura (quando o utilizador salta para a frente no
// início de um episódio) e a língua do áudio e das legendas.
// Igual a apps/global_iptv_web/src/core/seriesMemory.ts.
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'm3u.dart';
import 'profile_scope.dart';
import 'search.dart';

class IntroSpan {
  const IntroSpan(this.from, this.to, this.n);
  final Duration from, to;
  final int n;

  Map<String, Object> toJson() => {
    'from': from.inMilliseconds,
    'to': to.inMilliseconds,
    'n': n,
  };

  static IntroSpan? fromJson(Object? json) {
    if (json is! Map) return null;
    final from = json['from'], to = json['to'], n = json['n'];
    if (from is! int || to is! int) return null;
    return IntroSpan(
      Duration(milliseconds: from),
      Duration(milliseconds: to),
      n is int ? n : 1,
    );
  }
}

class SeriesMemory {
  const SeriesMemory({this.intro, this.audio, this.text});
  final IntroSpan? intro;
  final String? audio;

  /// Língua das legendas; 'off' = desligadas.
  final String? text;

  SeriesMemory copyWith({IntroSpan? intro, String? audio, String? text}) =>
      SeriesMemory(
        intro: intro ?? this.intro,
        audio: audio ?? this.audio,
        text: text ?? this.text,
      );

  Map<String, Object> toJson() => {
    if (intro != null) 'intro': intro!.toJson(),
    'audio': ?audio,
    'text': ?text,
  };

  static SeriesMemory fromJson(Object? json) => json is Map
      ? SeriesMemory(
          intro: IntroSpan.fromJson(json['intro']),
          audio: json['audio'] is String ? json['audio'] as String : null,
          text: json['text'] is String ? json['text'] as String : null,
        )
      : const SeriesMemory();
}

const _introWindow = Duration(minutes: 6);
const _minSkip = Duration(seconds: 20);
const _maxSkip = Duration(minutes: 3);

/// Junta um salto do utilizador ao que já se sabia. null = não parece um
/// genérico (fora dos primeiros 6 min, menos de 20 s ou mais de 3 min).
IntroSpan? learnIntro(IntroSpan? prev, Duration from, Duration to) {
  final len = to - from;
  if (from.isNegative || from > _introWindow) return null;
  if (len < _minSkip || len > _maxSkip) return null;
  if (prev == null) return IntroSpan(from, to, 1);
  // Salto muito diferente do conhecido: recomeça (outra abertura).
  if ((prev.to - to).abs() > const Duration(seconds: 45)) {
    return IntroSpan(from, to, 1);
  }
  final n = prev.n + 1 > 5 ? 5 : prev.n + 1;
  final mixed = Duration(
    milliseconds: ((prev.to.inMilliseconds * (n - 1) + to.inMilliseconds) / n)
        .round(),
  );
  return IntroSpan(prev.from < from ? prev.from : from, mixed, n);
}

/// Mostra "Saltar genérico" entre o início aprendido e 5 s antes do fim.
/// Abertura no primeiro minuto: mostra logo desde o início.
bool offerSkip(IntroSpan? intro, Duration position) {
  if (intro == null) return false;
  final start = intro.from <= const Duration(minutes: 1)
      ? Duration.zero
      : intro.from - const Duration(seconds: 3);
  return position >= start && position < intro.to - const Duration(seconds: 5);
}

/// Línguas iguais (pt = por = pt-BR).
bool sameLang(String? a, String? b) {
  if (a == null || b == null || a.isEmpty || b.isEmpty) return false;
  String n(String s) {
    final l = s.toLowerCase().split(RegExp('[-_]')).first;
    return const {
          'por': 'pt',
          'eng': 'en',
          'spa': 'es',
          'fra': 'fr',
          'fre': 'fr',
          'ger': 'de',
          'deu': 'de',
          'ita': 'it',
        }[l] ??
        l;
  }

  return n(a) == n(b);
}

final _episodeMark = RegExp(
  r'[\s._-]*(\bS\d{1,2}\s*E\d{1,3}\b|\b\d{1,2}x\d{1,3}\b|\bE(p|pisódio|pisodio)?\.?\s*\d{1,3}\b|\bT\d{1,2}\b).*$',
  caseSensitive: false,
);

/// Chave da série a partir dos episódios: o nome sem "S01E02…" e o servidor.
String seriesKeyFor(List<PlaylistEntry> episodes) {
  if (episodes.isEmpty) return '';
  final first = episodes.first;
  final name = normalizeForSearch(first.title.replaceFirst(_episodeMark, ''));
  final host = first.url.host;
  if (name.isNotEmpty) return '$host|$name';
  final parent = first.url.pathSegments.length > 1
      ? first.url.pathSegments
            .sublist(0, first.url.pathSegments.length - 1)
            .join('/')
      : first.url.path;
  return '$host|$parent';
}

class SeriesMemoryStore {
  SeriesMemoryStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'global_iptv_series_v1';
  final FlutterSecureStorage _storage;
  Map<String, Object?>? _data;
  String? _scope;

  Future<Map<String, Object?>> _load() async {
    final scope = scopedKey(_key);
    if (_data != null && _scope == scope) return _data!;
    _scope = scope;
    try {
      final raw = await _storage.read(key: scope);
      final json = raw == null ? null : jsonDecode(raw);
      _data = json is Map ? Map<String, Object?>.from(json) : {};
    } catch (_) {
      _data = {};
    }
    return _data!;
  }

  Future<SeriesMemory> get(String series) async =>
      SeriesMemory.fromJson((await _load())[series]);

  Future<SeriesMemory> update(
    String series,
    SeriesMemory Function(SeriesMemory) change,
  ) async {
    final data = await _load();
    final next = change(SeriesMemory.fromJson(data[series]));
    data[series] = next.toJson();
    // Guarda só as 200 séries mais recentes.
    while (data.length > 200) {
      data.remove(data.keys.first);
    }
    try {
      await _storage.write(key: _scope!, value: jsonEncode(data));
    } catch (_) {}
    return next;
  }

  /// Ao trocar de perfil ou apagar dados.
  void forget() => _data = null;
}

final seriesMemory = SeriesMemoryStore();
