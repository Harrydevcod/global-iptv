import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'audio_session.dart';
import 'profile_scope.dart';

/// De onde veio o que se ouviu (para o ícone e para retomar).
enum ListenKind { radio, podcast, local }

/// Uma entrada de "Continuar a ouvir".
class Listened {
  const Listened({
    required this.kind,
    required this.path,
    required this.title,
    this.subtitle = '',
    this.cover,
    this.group = '',
    this.audiobook = false,
    this.restricted = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.queue = const [],
    required this.at,
  });

  final ListenKind kind;
  final String path;
  final String title;
  final String subtitle;
  final String? cover;
  final String group;
  final bool audiobook;
  final bool restricted;
  final Duration position;
  final Duration duration;

  /// Conteúdo local: o álbum/livro inteiro, para retomar com a fila toda.
  final List<String> queue;
  final DateTime at;

  bool get live => kind == ListenKind.radio;

  /// Fração ouvida (rádio não tem).
  double? get fraction => live || duration <= Duration.zero
      ? null
      : (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);

  Duration get remaining =>
      duration > position ? duration - position : Duration.zero;

  /// Faixa para voltar a tocar a partir daqui.
  AudioTrack toTrack({void Function(Duration, Duration, bool)? onProgress}) =>
      AudioTrack(
        path: path,
        title: title,
        subtitle: subtitle,
        cover: cover,
        group: group,
        live: live,
        restricted: restricted,
        source: kind.name,
        onProgress: onProgress,
      );

  Listened copyWith({Duration? position, Duration? duration, DateTime? at}) =>
      Listened(
        kind: kind,
        path: path,
        title: title,
        subtitle: subtitle,
        cover: cover,
        group: group,
        audiobook: audiobook,
        restricted: restricted,
        position: position ?? this.position,
        duration: duration ?? this.duration,
        queue: queue,
        at: at ?? this.at,
      );

  Map<String, Object?> toJson() => {
    'k': kind.name,
    'p': path,
    't': title,
    if (subtitle.isNotEmpty) 's': subtitle,
    'c': ?cover,
    if (group.isNotEmpty) 'g': group,
    if (audiobook) 'b': true,
    if (restricted) 'r': true,
    'pos': position.inMilliseconds,
    'dur': duration.inMilliseconds,
    if (queue.isNotEmpty) 'q': queue,
    'at': at.millisecondsSinceEpoch,
  };

  static Listened? fromJson(Object? j) {
    if (j is! Map) return null;
    final kind = ListenKind.values.where((k) => k.name == j['k']).firstOrNull;
    final path = j['p'], title = j['t'];
    if (kind == null || path is! String || title is! String) return null;
    int n(Object? v) => v is int ? v : 0;
    return Listened(
      kind: kind,
      path: path,
      title: title,
      subtitle: j['s'] is String ? j['s'] as String : '',
      cover: j['c'] is String ? j['c'] as String : null,
      group: j['g'] is String ? j['g'] as String : '',
      audiobook: j['b'] == true,
      restricted: j['r'] == true,
      position: Duration(milliseconds: n(j['pos'])),
      duration: Duration(milliseconds: n(j['dur'])),
      queue: [
        if (j['q'] is List)
          for (final q in j['q'] as List)
            if (q is String) q,
      ],
      at: DateTime.fromMillisecondsSinceEpoch(n(j['at'])),
    );
  }
}

/// O que se ouviu por último (rádio, podcasts, música e audiolivros),
/// por perfil. Não grava em modo anónimo.
class ListenHistory {
  ListenHistory({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'global_iptv_listen_v1';
  static const max = 20;

  /// Abaixo disto não conta como "começou a ouvir"; acima de 97 % acabou.
  static const _minStart = Duration(seconds: 15);
  final FlutterSecureStorage _storage;
  List<Listened> _items = const [];
  String? _scope;
  DateTime _lastWrite = DateTime.fromMillisecondsSinceEpoch(0);

  List<Listened> get items => _items;

  /// O que o perfil atual pode ver (Crianças: sem rádio nem podcasts).
  List<Listened> get visible => [
    for (final l in _items)
      if (!kidsProfileActive || (!l.live && !l.restricted)) l,
  ];

  Future<void> load() async {
    final scope = scopedKey(_key);
    if (_scope == scope) return;
    _scope = scope;
    try {
      final raw = await _storage.read(key: scope);
      final json = raw == null ? null : jsonDecode(raw);
      _items = json is List
          ? [for (final j in json) ?Listened.fromJson(j)]
          : const [];
    } catch (_) {
      _items = const [];
    }
  }

  static ListenKind kindOf(AudioTrack track) => switch (track.source) {
    'radio' => ListenKind.radio,
    'podcast' => ListenKind.podcast,
    _ => track.live ? ListenKind.radio : ListenKind.local,
  };

  /// Chamado pela sessão de áudio ao abrir e enquanto toca.
  Future<void> record(
    AudioTrack track, {
    required Duration position,
    required Duration duration,
    required bool done,
    required bool audiobook,
    List<AudioTrack> queue = const [],
    DateTime? now,
  }) async {
    if (privateMode) return;
    await load();
    final kind = kindOf(track);
    final at = now ?? DateTime.now();
    final finished =
        !track.live &&
        (done ||
            (duration > Duration.zero &&
                position.inMilliseconds >= duration.inMilliseconds * 0.97));
    final others = _items.where((l) => l.path != track.path);
    final existing = _items.where((l) => l.path == track.path).firstOrNull;
    if (finished) {
      if (existing == null) return;
      _items = others.toList();
    } else if (!track.live && position < _minStart && existing == null) {
      // Só entra depois de 15 s; o rádio entra logo.
      return;
    } else {
      final entry = Listened(
        kind: kind,
        path: track.path,
        title: track.title,
        subtitle: track.subtitle,
        cover: track.cover,
        group: track.group,
        audiobook: audiobook,
        restricted: track.restricted,
        position: track.live ? Duration.zero : position,
        duration: track.live ? Duration.zero : duration,
        queue: kind == ListenKind.local && queue.length > 1
            ? [for (final t in queue.take(300)) t.path]
            : const [],
        at: at,
      );
      final wasFirst = _items.isNotEmpty && _items.first.path == track.path;
      _items = [entry, ...others].take(max).toList();
      // Durante a reprodução, grava no máximo a cada 15 s.
      if (wasFirst && at.difference(_lastWrite) < const Duration(seconds: 15)) {
        return;
      }
    }
    await _write(at);
  }

  Future<void> _write(DateTime at) async {
    _lastWrite = at;
    final scope = _scope!;
    final value = jsonEncode([for (final l in _items) l.toJson()]);
    try {
      await _storage.write(key: scope, value: value);
    } catch (_) {
      // Sem armazenamento: vale só nesta sessão.
    }
  }

  Future<void> remove(String path) async {
    await load();
    _items = [
      for (final l in _items)
        if (l.path != path) l,
    ];
    await _write(DateTime.now());
  }

  Future<void> clear() async {
    await load();
    _items = const [];
    try {
      await _storage.delete(key: _scope!);
    } catch (_) {}
  }

  /// Ao mudar de perfil, lê a lista desse perfil.
  void reset() => _scope = null;
}

final listenHistory = ListenHistory();
