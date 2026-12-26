// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import '../l10n/strings.dart';
import 'desktop_fullscreen.dart';

/// PC: a janela da app passa a um mini-leitor sempre visível no canto
/// inferior direito (para ver TV enquanto se trabalha). É o equivalente
/// à imagem sobre imagem do Android.
class MiniWindow {
  MiniWindow({bool? enabled}) : enabled = enabled ?? isDesktopWindow;

  static bool get isDesktopWindow =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  static const size = Size(480, 270);

  final bool enabled;
  final active = ValueNotifier<bool>(false);

  Rect? _saved;
  bool _wasMaximized = false, _wasFullScreen = false, _busy = false;

  Future<void> enter() async {
    if (!enabled || active.value || _busy) return;
    _busy = true;
    // O ecrã do mini-leitor só aparece com a janela já invisível.
    await windowFade(realWindow, () async {
      active.value = true;
      _wasFullScreen = await windowManager.isFullScreen();
      if (_wasFullScreen) await windowManager.setFullScreen(false);
      _wasMaximized = await windowManager.isMaximized();
      if (_wasMaximized) await windowManager.unmaximize();
      _saved = await windowManager.getBounds();
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setMinimumSize(const Size(240, 135));
      await windowManager.setSize(size);
      await windowManager.setAlignment(Alignment.bottomRight);
      await windowManager.setAlwaysOnTop(true);
    }).whenComplete(() => _busy = false);
  }

  Future<void> exit() async {
    if (!enabled || !active.value || _busy) return;
    _busy = true;
    await windowFade(realWindow, () async {
      active.value = false;
      await windowManager.setAlwaysOnTop(false);
      await windowManager.setTitleBarStyle(TitleBarStyle.normal);
      final saved = _saved;
      if (saved != null) await windowManager.setBounds(saved);
      if (_wasMaximized) await windowManager.maximize();
      if (_wasFullScreen) await windowManager.setFullScreen(true);
    }).whenComplete(() => _busy = false);
  }
}

final miniWindow = MiniWindow();

/// Chamar no arranque, antes de runApp (só faz algo no PC).
Future<void> initMiniWindow() async {
  if (miniWindow.enabled) await windowManager.ensureInitialized();
}

/// Controlos do mini-leitor: arrastar a janela, duplo clique ou o botão
/// para voltar ao tamanho normal.
class MiniPlayerFrame extends StatelessWidget {
  const MiniPlayerFrame({
    super.key,
    required this.child,
    required this.onRestore,
    this.draggable = true,
  });

  final Widget child;
  final VoidCallback onRestore;

  /// Falso nos testes (o arrasto chama o window_manager).
  final bool draggable;

  @override
  Widget build(BuildContext context) {
    final body = GestureDetector(onDoubleTap: onRestore, child: child);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): onRestore,
        const SingleActivator(LogicalKeyboardKey.enter): onRestore,
      },
      child: Focus(
        autofocus: true,
        child: Stack(
          children: [
            Positioned.fill(
              child: draggable ? DragToMoveArea(child: body) : body,
            ),
            Positioned(
              right: 4,
              top: 4,
              child: IconButton.filledTonal(
                tooltip: tr('Voltar ao tamanho normal'),
                iconSize: 18,
                onPressed: onRestore,
                icon: const Icon(Icons.open_in_full),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
