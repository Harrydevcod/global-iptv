// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// Direção de um deslize no ecrã do leitor (telemóvel/tablet).
enum SwipeDirection { up, down, left, right }

/// Distância mínima (em píxeis lógicos) para um arrasto contar como deslize.
const double minSwipeDistance = 60;

/// Velocidade mínima (px/s) para um gesto curto e rápido contar como deslize.
const double minSwipeVelocity = 700;

/// Classifica um arrasto pelo eixo dominante; devolve null se for curto e
/// lento demais (evita trocar de canal com um toque tremido).
SwipeDirection? classifySwipe(Offset delta, Offset velocity) {
  final horizontal = delta.dx.abs() > delta.dy.abs();
  final distance = horizontal ? delta.dx.abs() : delta.dy.abs();
  final speed = horizontal ? velocity.dx.abs() : velocity.dy.abs();
  if (distance < minSwipeDistance && speed < minSwipeVelocity) return null;
  if (horizontal) {
    return delta.dx > 0 ? SwipeDirection.right : SwipeDirection.left;
  }
  return delta.dy > 0 ? SwipeDirection.down : SwipeDirection.up;
}

/// Gestos de toque do leitor:
/// - toque simples: [onTap];
/// - toque duplo: [onDoubleTap] com o lado tocado (true = metade direita);
/// - deslize: [onSwipe];
/// - toque longo: [onLongPress] (abre as opções).
class PlayerGestures extends StatefulWidget {
  const PlayerGestures({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.onSwipe,
    this.onLongPress,
    this.onSecondaryClick,
    this.onWheel,
  });

  /// Roda do rato (PC): [dy] < 0 é rodar para cima; [ctrl] com Ctrl.
  final void Function(double dy, bool ctrl)? onWheel;

  /// Clique direito do rato (PC): abre as opções.
  final VoidCallback? onSecondaryClick;

  final Widget child;
  final VoidCallback? onTap;
  final void Function(bool rightSide)? onDoubleTap;
  final void Function(SwipeDirection direction)? onSwipe;
  final VoidCallback? onLongPress;

  @override
  State<PlayerGestures> createState() => _PlayerGesturesState();
}

class _PlayerGesturesState extends State<PlayerGestures> {
  Offset dragStart = Offset.zero;
  Offset dragDelta = Offset.zero;
  double doubleTapX = 0;

  void start(DragStartDetails details) {
    dragStart = details.localPosition;
    dragDelta = Offset.zero;
  }

  void update(DragUpdateDetails details) {
    dragDelta = details.localPosition - dragStart;
  }

  void end(DragEndDetails details) {
    final direction = classifySwipe(
      dragDelta,
      details.velocity.pixelsPerSecond,
    );
    if (direction != null) widget.onSwipe?.call(direction);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (event) {
      final wheel = widget.onWheel;
      if (wheel == null || event is! PointerScrollEvent) return;
      // Fica com o evento (não chega a listas por baixo).
      GestureBinding.instance.pointerSignalResolver.register(event, (e) {
        final dy = (e as PointerScrollEvent).scrollDelta.dy;
        if (dy != 0) wheel(dy, HardwareKeyboard.instance.isControlPressed);
      });
    },
    // Listener (e não GestureDetector): os controlos do vídeo no PC não
    // ficam com o clique direito.
    onPointerDown: (event) {
      if (event.kind == PointerDeviceKind.mouse &&
          event.buttons == kSecondaryMouseButton) {
        widget.onSecondaryClick?.call();
      }
    },
    child: LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onDoubleTapDown: (details) => doubleTapX = details.localPosition.dx,
        onDoubleTap: widget.onDoubleTap == null
            ? null
            : () => widget.onDoubleTap!(doubleTapX > constraints.maxWidth / 2),
        onLongPress: widget.onLongPress,
        // Um só reconhecedor para os dois eixos: o eixo dominante decide.
        onPanStart: widget.onSwipe == null ? null : start,
        onPanUpdate: widget.onSwipe == null ? null : update,
        onPanEnd: widget.onSwipe == null ? null : end,
        child: widget.child,
      ),
    ),
  );
}
