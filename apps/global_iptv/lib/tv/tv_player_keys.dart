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
    this.onPreviousChannel,
    this.onInfo,
    this.onDigit,
  });

  /// Tecla "canal anterior" (LAST) ou seta esquerda.
  final VoidCallback? onPreviousChannel;

  /// Tecla Info/Guia: mostra o mini-guia.
  final VoidCallback? onInfo;

  /// Teclas numéricas 0-9 (marcação direta do canal).
  final ValueChanged<int>? onDigit;

  static final _digits = {
    for (var d = 0; d <= 9; d++) ...{
      LogicalKeyboardKey(LogicalKeyboardKey.digit0.keyId + d): d,
      LogicalKeyboardKey(LogicalKeyboardKey.numpad0.keyId + d): d,
    },
  };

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
    if ((key == LogicalKeyboardKey.mediaLast ||
            key == LogicalKeyboardKey.arrowLeft) &&
        onPreviousChannel != null) {
      onPreviousChannel!();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.info || key == LogicalKeyboardKey.guide) &&
        onInfo != null) {
      onInfo!();
      return KeyEventResult.handled;
    }
    final digit = _digits[key];
    if (digit != null && onDigit != null) {
      onDigit!(digit);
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
