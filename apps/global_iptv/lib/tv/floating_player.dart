import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:window_manager/window_manager.dart';

import '../core/m3u.dart';
import '../l10n/strings.dart';
import 'mini_window.dart';

/// Filme ou episódio que continua a tocar num mini-leitor dentro da app
/// depois de sair do ecrã inteiro com Voltar.
class FloatingSession {
  FloatingSession({
    required this.entry,
    required this.player,
    required this.controller,
    required this.reopen,
    this.onStop,
  });

  /// Guarda onde ficou quando o mini-leitor fecha.
  final void Function(
    PlaylistEntry entry,
    Duration position,
    Duration duration,
  )?
  onStop;

  final PlaylistEntry entry;
  final Player player;
  final VideoController controller;

  /// Volta ao ecrã inteiro com este leitor (sem recarregar).
  final void Function(FloatingSession session) reopen;
}

class FloatingPlayer {
  final session = ValueNotifier<FloatingSession?>(null);

  /// Canto superior esquerdo escolhido ao arrastar (fica entre filmes).
  /// Nulo = canto inferior direito.
  final position = ValueNotifier<Offset?>(null);

  void show(FloatingSession value) {
    close();
    session.value = value;
  }

  /// Entrega o leitor a quem o vai usar (ex.: o ecrã inteiro).
  FloatingSession? take() {
    final value = session.value;
    session.value = null;
    return value;
  }

  /// Fecha o mini-leitor e o vídeo.
  void close() {
    final value = session.value;
    session.value = null;
    if (value == null) return;
    final state = value.player.state;
    if (state.duration > Duration.zero) {
      value.onStop?.call(value.entry, state.position, state.duration);
    }
    unawaited(value.player.dispose());
  }
}

final floatingPlayer = FloatingPlayer();

/// Mini-leitor por cima de todos os ecrãs. Arrasta-se para qualquer
/// sítio; no PC, ao minimizar a app, a janela passa a um mini-leitor
/// sempre visível (como a imagem sobre imagem do Android).
class FloatingPlayerLayer extends StatefulWidget {
  const FloatingPlayerLayer({super.key, required this.child, this.window});

  final Widget child;

  /// Mini-janela do PC (nos testes, uma que não faz nada).
  final MiniWindow? window;

  @override
  State<FloatingPlayerLayer> createState() => _FloatingPlayerLayerState();
}

class _FloatingPlayerLayerState extends State<FloatingPlayerLayer>
    with WindowListener {
  MiniWindow get window => widget.window ?? miniWindow;

  /// A janela está em mini-leitor por causa deste leitor flutuante.
  bool ours = false;

  @override
  void initState() {
    super.initState();
    if (window.enabled) windowManager.addListener(this);
    window.active.addListener(onWindow);
    floatingPlayer.session.addListener(onSession);
  }

  @override
  void dispose() {
    if (window.enabled) windowManager.removeListener(this);
    window.active.removeListener(onWindow);
    floatingPlayer.session.removeListener(onSession);
    super.dispose();
  }

  void onWindow() {
    if (!window.active.value) ours = false;
    if (mounted) setState(() {});
  }

  void onSession() {
    // Fechou o filme com a janela pequena: devolve a janela e minimiza,
    // que era o que tinha pedido.
    if (ours && floatingPlayer.session.value == null) {
      ours = false;
      unawaited(window.exit().then((_) => windowManager.minimize()));
    }
  }

  @override
  void onWindowMinimize() {
    if (floatingPlayer.session.value == null || window.active.value) return;
    ours = true;
    unawaited(() async {
      await windowManager.restore();
      await window.enter();
    }());
  }

  /// Volta à janela normal (e opcionalmente ao ecrã inteiro).
  void restore(FloatingSession s, {bool open = false}) {
    ours = false;
    unawaited(
      window.exit().then((_) {
        if (open && floatingPlayer.session.value == s) s.reopen(s);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = floatingPlayer.session.value;
    if (ours && window.active.value && value != null) {
      // Janela pequena sempre por cima: só o vídeo.
      return Stack(
        children: [
          Offstage(child: widget.child),
          Positioned.fill(
            child: MiniPlayerFrame(
              draggable: window.enabled,
              onRestore: () => restore(value),
              child: _FloatingView(
                key: ValueKey(value),
                session: value,
                fill: true,
                onOpen: () => restore(value, open: true),
              ),
            ),
          ),
        ],
      );
    }
    return Stack(
      children: [
        widget.child,
        if (value != null)
          LayoutBuilder(
            builder: (context, box) {
              final area = box.biggest;
              final width = area.width < 600 ? 240.0 : 360.0;
              final size = Size(width, width * 9 / 16);
              Offset clamp(Offset o) => Offset(
                o.dx.clamp(0, (area.width - size.width).clamp(0, 1e9)),
                o.dy.clamp(0, (area.height - size.height).clamp(0, 1e9)),
              );
              return ValueListenableBuilder<Offset?>(
                valueListenable: floatingPlayer.position,
                builder: (context, pos, _) {
                  final at = clamp(
                    pos ??
                        Offset(
                          area.width - size.width - 16,
                          area.height - size.height - 16,
                        ),
                  );
                  return Stack(
                    children: [
                      Positioned(
                        left: at.dx,
                        top: at.dy,
                        width: size.width,
                        height: size.height,
                        child: GestureDetector(
                          key: const ValueKey('mini-leitor-arrastar'),
                          onPanUpdate: (d) => floatingPlayer.position.value =
                              clamp(at + d.delta),
                          child: _FloatingView(
                            key: ValueKey(value),
                            session: value,
                            onOpen: () => value.reopen(value),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
      ],
    );
  }
}

class _FloatingView extends StatefulWidget {
  const _FloatingView({
    super.key,
    required this.session,
    required this.onOpen,
    this.fill = false,
  });

  final FloatingSession session;
  final VoidCallback onOpen;

  /// Ocupa a janela pequena do PC (sem cantos redondos).
  final bool fill;

  @override
  State<_FloatingView> createState() => _FloatingViewState();
}

class _FloatingViewState extends State<_FloatingView> {
  bool hover = false;
  StreamSubscription<bool>? ended;

  @override
  void initState() {
    super.initState();
    // O filme acabou no mini-leitor: fecha-o.
    ended = widget.session.player.stream.completed.listen((done) {
      if (done && floatingPlayer.session.value == widget.session) {
        floatingPlayer.close();
      }
    });
  }

  @override
  void dispose() {
    unawaited(ended?.cancel());
    super.dispose();
  }

  Widget button(String key, IconData icon, String tip, VoidCallback onTap) {
    // Sem Tooltip: esta camada fica fora do Navigator (sem Overlay).
    return Semantics(
      label: tip,
      button: true,
      child: Material(
        color: Colors.black.withValues(alpha: 0.5),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey(key),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(icon, size: 20, color: Colors.white),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: Material(
        key: const ValueKey('mini-leitor'),
        elevation: widget.fill ? 0 : 12,
        color: Colors.black,
        borderRadius: BorderRadius.circular(widget.fill ? 0 : 12),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Video(controller: s.controller, controls: NoVideoControls),
            if (!widget.fill)
              InkWell(canRequestFocus: false, onTap: widget.onOpen),
            Positioned(
              top: 6,
              right: widget.fill ? 48 : 6,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: hover ? 1 : 0.7,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StreamBuilder<bool>(
                      stream: s.player.stream.playing,
                      initialData: s.player.state.playing,
                      builder: (_, snap) => button(
                        'mini-leitor-pausa',
                        snap.data == true ? Icons.pause : Icons.play_arrow,
                        snap.data == true ? tr('Pausa') : tr('Continuar'),
                        () => unawaited(s.player.playOrPause()),
                      ),
                    ),
                    const SizedBox(width: 6),
                    button(
                      'mini-leitor-maximizar',
                      Icons.fullscreen,
                      tr('Ecrã inteiro'),
                      widget.onOpen,
                    ),
                    const SizedBox(width: 6),
                    button(
                      'mini-leitor-fechar',
                      Icons.close,
                      tr('Fechar'),
                      floatingPlayer.close,
                    ),
                  ],
                ),
              ),
            ),
            if (hover)
              Positioned(
                left: 10,
                right: 10,
                bottom: 8,
                child: Text(
                  s.entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    shadows: [Shadow(blurRadius: 6)],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
