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
  bool _wasMaximized = false;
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
      if (!_wasFullScreen) await _enter();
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
      if (!_wasFullScreen && await _wm.isFullScreen()) await _leave();
    } catch (_) {}
    _on = false;
  }

  /// F11, F ou duplo clique: alterna entre ecrã inteiro e janela.
  Future<void> toggle() async {
    if (!enabled) return;
    try {
      final full = await _wm.isFullScreen();
      full ? await _leave() : await _enter();
      _on = !full;
    } catch (_) {}
  }
}

extension on DesktopFullScreen {
  /// Janela maximizada: o window_manager deixa a barra de título e corta o
  /// fundo ("ecrã inteiro incompleto"). Primeiro volta ao tamanho normal.
  Future<void> _enter() async {
    _wasMaximized = await _wm.isMaximized();
    if (_wasMaximized) {
      await _wm.unmaximize();
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    await _wm.setFullScreen(true);
  }

  Future<void> _leave() async {
    await _wm.setFullScreen(false);
    if (_wasMaximized) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await _wm.maximize();
      _wasMaximized = false;
    }
  }
}

abstract class FullScreenBackend {
  const FullScreenBackend();
  Future<bool> isFullScreen();
  Future<void> setFullScreen(bool value);
  Future<bool> isMaximized();
  Future<void> unmaximize();
  Future<void> maximize();
}

class _WindowManagerBackend extends FullScreenBackend {
  const _WindowManagerBackend();
  @override
  Future<bool> isFullScreen() => windowManager.isFullScreen();
  @override
  Future<void> setFullScreen(bool value) => windowManager.setFullScreen(value);
  @override
  Future<bool> isMaximized() => windowManager.isMaximized();
  @override
  Future<void> unmaximize() => windowManager.unmaximize();
  @override
  Future<void> maximize() => windowManager.maximize();
}

final desktopFullScreen = DesktopFullScreen();
