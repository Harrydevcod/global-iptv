import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Imagem sobre imagem (PiP) no Android: o vídeo continua numa janela
/// pequena quando o utilizador carrega em Início ou muda de app.
///
/// O lado nativo está em `android/.../MainActivity.kt` (canal
/// `global_iptv/pip`). Noutras plataformas tudo isto não faz nada.
class PictureInPicture {
  PictureInPicture({MethodChannel? channel, bool? android})
    : _channel = channel ?? const MethodChannel('global_iptv/pip'),
      _android = android ?? defaultTargetPlatform == TargetPlatform.android {
    if (_android) _channel.setMethodCallHandler(_onCall);
  }

  final MethodChannel _channel;
  final bool _android;

  /// true enquanto a app está na janela pequena.
  final inPip = ValueNotifier<bool>(false);

  bool? _supported;

  Future<dynamic> _onCall(MethodCall call) async {
    if (call.method == 'changed') inPip.value = call.arguments == true;
  }

  /// O aparelho permite PiP (Android 8+ e funcionalidade ativa).
  Future<bool> isSupported() async {
    if (!_android) return false;
    final cached = _supported;
    if (cached != null) return cached;
    try {
      return _supported =
          await _channel.invokeMethod<bool>('isSupported') ?? false;
    } on PlatformException {
      return _supported = false;
    } on MissingPluginException {
      return _supported = false;
    }
  }

  /// Liga/desliga a entrada automática ao sair da app (só durante a
  /// reprodução) e indica a proporção do vídeo para a janela.
  Future<void> setAutoEnter(bool enabled, {int width = 16, int height = 9}) =>
      _call('setAutoEnter', {
        'enabled': enabled,
        'width': width,
        'height': height,
      });

  /// Entra já na janela pequena (botão nas opções do leitor).
  Future<bool> enter() async => await _call('enter') == true;

  Future<Object?> _call(String method, [Object? args]) async {
    if (!await isSupported()) return null;
    try {
      return await _channel.invokeMethod<Object?>(method, args);
    } on PlatformException {
      return null;
    }
  }
}

final pictureInPicture = PictureInPicture();
