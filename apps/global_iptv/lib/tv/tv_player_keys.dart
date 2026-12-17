// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Teclas do comando no leitor: OK/Enter/Play-Pausa alternam a reprodução.
/// O botão voltar é tratado pelo Navigator e sai do leitor.
class TvPlayerKeys extends StatelessWidget {
  const TvPlayerKeys({
    super.key,
    required this.child,
    required this.onToggle,
    this.onPlay,
    this.onPause,
    this.onChannelUp,
    this.onChannelDown,
  });

  final Widget child;
  final VoidCallback onToggle;
  final VoidCallback? onPlay, onPause;

  /// Cima/CH+ e baixo/CH− (só quando há lista de canais).
  final VoidCallback? onChannelUp, onChannelDown;

  static final _toggle = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.gameButtonA,
    LogicalKeyboardKey.mediaPlayPause,
  };

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (_toggle.contains(key)) {
      onToggle();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.channelUp) &&
        onChannelUp != null) {
      onChannelUp!();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.arrowDown ||
            key == LogicalKeyboardKey.channelDown) &&
        onChannelDown != null) {
      onChannelDown!();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaPlay && onPlay != null) {
      onPlay!();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaPause && onPause != null) {
      onPause!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) =>
      Focus(autofocus: true, onKeyEvent: _onKey, child: child);
}
