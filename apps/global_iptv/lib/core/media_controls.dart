import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'audio_session.dart';

/// Liga o leitor de áudio aos controlos do Android fora da app: ecrã de
/// bloqueio, notificação com capa, botões dos auscultadores/Bluetooth,
/// pausa numa chamada ou ao tirar os auscultadores.
class MediaControlsBridge {
  MediaControlsBridge(this.session, {MethodChannel? channel, bool? enabled})
    : _channel = channel ?? const MethodChannel('global_iptv/media'),
      _enabled = enabled ?? Platform.isAndroid;

  final AudioSession session;
  final MethodChannel _channel;
  final bool _enabled;

  /// Último estado enviado (para não mandar a cada fração de segundo).
  String? _sentKey;
  Duration _sentPosition = Duration.zero;
  DateTime _sentAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _shown = false;

  void start() {
    if (!_enabled) return;
    _channel.setMethodCallHandler(_onCall);
    session.addListener(_changed);
  }

  void dispose() => session.removeListener(_changed);

  Future<void> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'play':
        if (!session.playing) await session.toggle();
      case 'pause':
        if (session.playing) await session.toggle();
      case 'next':
        await session.next();
      case 'previous':
        await session.previous();
      case 'seek':
        final ms = call.arguments;
        if (ms is int) await session.seek(Duration(milliseconds: ms));
      case 'forward':
        await session.skip(const Duration(seconds: 30));
      case 'rewind':
        await session.skip(const Duration(seconds: -15));
      case 'stop':
        await session.stop();
    }
  }

  /// O que mandar ao Android, ou null quando não há nada a tocar.
  static Map<String, Object?>? stateOf(AudioSession s) {
    final track = s.current;
    if (track == null) return null;
    return {
      'title': s.title,
      'artist': s.subtitle,
      'album': track.group,
      'cover': track.cover != null && !track.cover!.startsWith('http')
          ? track.cover
          : null,
      'duration': track.live ? 0 : s.duration.inMilliseconds,
      'position': track.live ? 0 : s.position.inMilliseconds,
      'live': track.live,
      'playing': s.playing,
      'speed': s.speed,
    };
  }

  void _changed() {
    final state = stateOf(session);
    if (state == null) {
      if (_shown) {
        _shown = false;
        _sentKey = null;
        unawaited(_invoke('release'));
      }
      return;
    }
    // Manda quando muda a faixa, o estado ou a velocidade, ou quando a
    // posição salta (o Android avança o relógio sozinho entre envios).
    final key = [
      state['title'],
      state['artist'],
      state['cover'],
      state['duration'],
      state['live'],
      state['playing'],
      state['speed'],
    ].join('|');
    final elapsed = DateTime.now().difference(_sentAt);
    final expected = session.playing
        ? _sentPosition + elapsed * session.speed
        : _sentPosition;
    final jumped =
        session.current?.live != true &&
        (session.position - expected).inMilliseconds.abs() > 2500;
    if (key == _sentKey && !jumped) return;
    _sentKey = key;
    _sentPosition = session.position;
    _sentAt = DateTime.now();
    _shown = true;
    unawaited(_invoke('update', state));
  }

  Future<void> _invoke(String method, [Object? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (_) {}
  }
}
