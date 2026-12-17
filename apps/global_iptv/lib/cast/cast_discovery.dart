import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'cast_target.dart';
import 'chromecast.dart';
import 'dlna.dart';

const _channel = MethodChannel('global_iptv/cast');

bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Procura TVs (DLNA) e Chromecasts ao mesmo tempo; cada aparelho aparece
/// uma vez, à medida que responde.
Stream<CastTarget> discoverTargets({
  Duration timeout = const Duration(seconds: 5),
}) async* {
  // Android: sem esta autorização o Wi-Fi deita fora as respostas mDNS.
  if (_android) {
    try {
      await _channel.invokeMethod<void>('lock');
    } catch (_) {}
  }
  final out = StreamController<CastTarget>();
  final seen = <String>{};
  var open = 2;
  void done() {
    if (--open == 0) out.close();
  }

  void add(CastTarget t) {
    if (seen.add(t.id) && !out.isClosed) out.add(t);
  }

  discoverDlna(timeout: timeout).listen(add, onDone: done, onError: (_) {});
  discoverChromecasts(
    timeout: timeout,
  ).listen(add, onDone: done, onError: (_) {});
  try {
    yield* out.stream;
  } finally {
    if (_android) {
      try {
        await _channel.invokeMethod<void>('unlock');
      } catch (_) {}
    }
  }
}

/// Espelhar o ecrã: abre a função do sistema (Android: "Transmitir").
/// Devolve false onde não há atalho (no Windows é a tecla Win + K).
Future<bool> openScreenMirroring() async {
  if (!_android) return false;
  try {
    return await _channel.invokeMethod<bool>('castSettings') ?? false;
  } catch (_) {
    return false;
  }
}
