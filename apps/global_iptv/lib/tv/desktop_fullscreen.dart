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

  /// Já não há nenhum leitor aberto: larga o ecrã inteiro mesmo que a
  /// contagem tenha ficado presa (ex.: dois leitores abertos por engano).
  Future<void> releaseAll() async {
    if (!enabled || _holders == 0) return;
    _holders = 1;
    await release();
  }

  /// Sair do leitor sem saltos: a janela esmaece, [leave] (fechar o ecrã
  /// do leitor) e a saída do ecrã inteiro acontecem com ela invisível, e a
  /// lista aparece já no tamanho final. Conta como o [release] do leitor.
  Future<void> releaseWith(Future<void> Function() leave) async {
    if (!enabled || _holders == 0) return leave();
    if (--_holders > 0) return leave();
    var restore = false;
    try {
      restore = !_wasFullScreen && await _wm.isFullScreen();
    } catch (_) {}
    if (!restore) {
      _on = false;
      return leave();
    }
    await windowFade(_wm, () async {
      await leave();
      await _wm.setFullScreen(false);
      if (_wasMaximized) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await _wm.maximize();
        _wasMaximized = false;
      }
    });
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
  Future<void> _enter() => windowFade(_wm, () async {
    _wasMaximized = await _wm.isMaximized();
    if (_wasMaximized) {
      await _wm.unmaximize();
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    await _wm.setFullScreen(true);
  });

  Future<void> _leave() => windowFade(_wm, () async {
    await _wm.setFullScreen(false);
    if (_wasMaximized) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      await _wm.maximize();
      _wasMaximized = false;
    }
  });
}

/// Muda o tamanho da janela sem se verem os passos intermédios (tirar o
/// maximizar, ecrã inteiro, mudar de tamanho e de sítio): a janela
/// esmaece, muda tudo de uma vez enquanto está invisível e volta a
/// aparecer já no estado final. O vídeo continua a tocar.
Future<void> windowFade(
  FullScreenBackend wm,
  Future<void> Function() change,
) async {
  const steps = 3;
  Future<void> fade(double from, double to, int ms) async {
    for (var i = 1; i <= steps; i++) {
      await wm.setOpacity(from + (to - from) * i / steps);
      await Future<void>.delayed(Duration(milliseconds: ms ~/ steps));
    }
  }

  try {
    await fade(1, 0, 50);
  } catch (_) {}
  try {
    await change();
    // Deixa o Flutter desenhar 2–3 imagens no tamanho novo antes de mostrar.
    await Future<void>.delayed(const Duration(milliseconds: 40));
  } finally {
    try {
      await fade(0, 1, 80);
    } catch (_) {
      await wm.setOpacity(1);
    }
  }
}

abstract class FullScreenBackend {
  const FullScreenBackend();

  /// Transparência da janela (0 invisível, 1 normal).
  Future<void> setOpacity(double value) async {}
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
  @override
  Future<void> setOpacity(double value) => windowManager.setOpacity(value);
}

/// O window_manager real (também usado pelo mini-leitor).
const FullScreenBackend realWindow = _WindowManagerBackend();

final desktopFullScreen = DesktopFullScreen();
