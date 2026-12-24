import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/m3u.dart';
import '../l10n/strings.dart';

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

/// Mini-leitor no canto inferior direito, por cima de todos os ecrãs.
class FloatingPlayerLayer extends StatelessWidget {
  const FloatingPlayerLayer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        ValueListenableBuilder<FloatingSession?>(
          valueListenable: floatingPlayer.session,
          builder: (context, value, _) {
            if (value == null) return const SizedBox.shrink();
            final width = MediaQuery.sizeOf(context).width < 600
                ? 240.0
                : 360.0;
            return Positioned(
              right: 16,
              bottom: 16,
              width: width,
              height: width * 9 / 16,
              child: _FloatingView(key: ValueKey(value), session: value),
            );
          },
        ),
      ],
    );
  }
}

class _FloatingView extends StatefulWidget {
  const _FloatingView({super.key, required this.session});

  final FloatingSession session;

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
        elevation: 12,
        color: Colors.black,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Video(controller: s.controller, controls: NoVideoControls),
            InkWell(canRequestFocus: false, onTap: () => s.reopen(s)),
            Positioned(
              top: 6,
              right: 6,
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
                      () => s.reopen(s),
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
