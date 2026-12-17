import 'package:window_manager/window_manager.dart';

import 'mini_window.dart';

/// PC: o leitor ocupa o ecrã todo (sem barra de título nem barra de
/// tarefas), como num leitor de vídeo. Ao sair do leitor a janela volta
/// ao tamanho em que estava. Vários leitores seguidos (canal → multiview)
/// partilham o mesmo ecrã inteiro.
class DesktopFullScreen {
  DesktopFullScreen({bool? enabled, this.backend})
    : enabled = enabled ?? MiniWindow.isDesktopWindow;

  final bool enabled;

  /// Para testes: substitui o window_manager.
  final FullScreenBackend? backend;

  int _holders = 0;
  bool _wasFullScreen = false;
  bool _on = false;

  /// O leitor está em ecrã inteiro agora?
  bool get isOn => _on;

  FullScreenBackend get _wm => backend ?? const _WindowManagerBackend();

  /// Um leitor abriu: passa a ecrã inteiro (se ainda não estava).
  Future<void> hold() async {
    if (!enabled) return;
    if (_holders++ > 0) return;
    try {
      _wasFullScreen = await _wm.isFullScreen();
      if (!_wasFullScreen) await _wm.setFullScreen(true);
      _on = true;
    } catch (_) {
      // Sem gestor de janelas (ex.: janela de outro monitor): fica assim.
    }
  }

  /// O leitor fechou: volta à janela normal se fomos nós a mudar.
  Future<void> release() async {
    if (!enabled || _holders == 0) return;
    if (--_holders > 0) return;
    try {
      if (!_wasFullScreen && await _wm.isFullScreen()) {
        await _wm.setFullScreen(false);
      }
    } catch (_) {}
    _on = false;
  }

  /// F11, F ou duplo clique: alterna entre ecrã inteiro e janela.
  Future<void> toggle() async {
    if (!enabled) return;
    try {
      final full = await _wm.isFullScreen();
      await _wm.setFullScreen(!full);
      _on = !full;
    } catch (_) {}
  }
}

abstract class FullScreenBackend {
  const FullScreenBackend();
  Future<bool> isFullScreen();
  Future<void> setFullScreen(bool value);
}

class _WindowManagerBackend extends FullScreenBackend {
  const _WindowManagerBackend();
  @override
  Future<bool> isFullScreen() => windowManager.isFullScreen();
  @override
  Future<void> setFullScreen(bool value) => windowManager.setFullScreen(value);
}

final desktopFullScreen = DesktopFullScreen();
