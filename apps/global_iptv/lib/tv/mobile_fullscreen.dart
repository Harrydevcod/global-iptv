import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Telemóvel/tablet: o leitor esconde as barras do sistema (ecrã inteiro
/// imersivo) e, no telemóvel, roda para a horizontal, como nas apps de
/// streaming. Ao sair do leitor volta tudo ao normal. Vários leitores
/// seguidos (canal → multiview) partilham o mesmo estado.
class MobileFullScreen {
  MobileFullScreen({bool? enabled})
    : enabled =
          enabled ??
          (!kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS));

  final bool enabled;
  int _holders = 0;

  /// Telemóvel (lado mais curto < 600 dp): também roda para a horizontal.
  static bool get isPhone {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return false;
    final view = views.first;
    final size = view.physicalSize / view.devicePixelRatio;
    return size.shortestSide > 0 && size.shortestSide < 600;
  }

  Future<void> hold() async {
    if (!enabled || _holders++ > 0) return;
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      if (isPhone) {
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      }
    } catch (_) {}
  }

  Future<void> release() async {
    if (!enabled || _holders == 0 || --_holders > 0) return;
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(const []);
    } catch (_) {}
  }
}

final mobileFullScreen = MobileFullScreen();
