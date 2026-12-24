import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/m3u.dart';
import '../core/player_factory.dart';
import 'epg_rows.dart';
import 'poster_grid.dart';
import '../l10n/strings.dart';
import 'brand.dart';
import 'floating_player.dart';

/// Constrói o vídeo da pré-visualização (nos testes troca-se por um falso).
typedef PreviewVideoBuilder = Widget Function(PlaylistEntry channel);

/// Chamado quando a pré-visualização de um filme/episódio para: posição e
/// duração, para o ecrã inteiro continuar no mesmo ponto.
typedef PreviewStopped =
    void Function(PlaylistEntry entry, Duration position, Duration duration);

/// Painel ao lado da lista: o canal, filme ou episódio escolhido começa a
/// tocar aqui, com nome, agora/a seguir (canais) e "Ecrã inteiro".
class ChannelPreview extends StatelessWidget {
  const ChannelPreview({
    super.key,
    required this.channel,
    required this.onMaximize,
    this.epg,
    this.videoBuilder,
    this.live = true,
    this.startAt,
    this.onStopped,
    this.subtitle,
    this.actions = const [],
    this.onClose,
  });

  /// Botões ao lado de "Ecrã inteiro" (ex.: Trailer, Informações).
  final List<Widget> actions;

  /// "Fechar": para o vídeo e devolve o espaço à lista/mosaico.
  final VoidCallback? onClose;

  final PlaylistEntry channel;
  final VoidCallback onMaximize;
  final EpgRowScheduler? epg;
  final PreviewVideoBuilder? videoBuilder;

  /// false para filmes e episódios.
  final bool live;

  /// Onde começar (filmes/episódios já começados).
  final Duration? startAt;
  final PreviewStopped? onStopped;

  /// Linha extra por baixo do título (ex.: nota do filme).
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final rows = epg;
    final extra = subtitle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: ColoredBox(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  videoBuilder?.call(channel) ??
                      _MediaKitPreview(
                        channel: channel,
                        live: live,
                        startAt: startAt,
                        onStopped: onStopped,
                      ),
                  // Clicar no vídeo também maximiza (rato / toque).
                  Material(
                    type: MaterialType.transparency,
                    child: InkWell(canRequestFocus: false, onTap: onMaximize),
                  ),
                  // Botões discretos dentro do leitor, como na app da TV.
                  Positioned(
                    top: 8,
                    right: 8,
                    child: _PreviewCorner(
                      onMaximize: onMaximize,
                      onClose: onClose,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            if (live) ...[
              ChannelLogo(url: channel.logo, size: 44),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                channel.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        if (extra != null && extra.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(extra, style: TextStyle(color: Brand.muted)),
        ],
        if (rows != null && live) ...[
          const SizedBox(height: 8),
          NowNextLine(channel: channel, scheduler: rows),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const ValueKey('previa-ecra-inteiro'),
              onPressed: onMaximize,
              icon: const Icon(Icons.fullscreen),
              label: Text(tr('Ecrã inteiro')),
            ),
            ...actions,
          ],
        ),
        const SizedBox(height: 8),
        Text(
          live
              ? tr('OK de novo no mesmo canal também abre em ecrã inteiro.')
              : tr(
                  'OK de novo no mesmo título continua em ecrã inteiro, no mesmo ponto.',
                ),
          style: TextStyle(color: Brand.muted, fontSize: 13),
        ),
      ],
    );
  }
}

/// Maximizar e fechar no canto do vídeo: translúcidos, mais nítidos com o
/// rato por cima ou com foco.
class _PreviewCorner extends StatefulWidget {
  const _PreviewCorner({required this.onMaximize, this.onClose});

  final VoidCallback onMaximize;
  final VoidCallback? onClose;

  @override
  State<_PreviewCorner> createState() => _PreviewCornerState();
}

class _PreviewCornerState extends State<_PreviewCorner> {
  bool hover = false;
  bool focused = false;

  Widget button(String key, IconData icon, String tip, VoidCallback onTap) {
    return Tooltip(
      message: tip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.45),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey(key),
          onTap: onTap,
          onFocusChange: (v) => setState(() => focused = v),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(icon, size: 20, color: Colors.white),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final close = widget.onClose;
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: hover || focused ? 1 : 0.6,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            button(
              'previa-maximizar',
              Icons.fullscreen,
              tr('Ecrã inteiro'),
              widget.onMaximize,
            ),
            if (close != null) ...[
              const SizedBox(width: 6),
              button('previa-fechar', Icons.close, tr('Fechar'), close),
            ],
          ],
        ),
      ),
    );
  }
}

/// Leitor real da pré-visualização: um só Player que muda de título.
class _MediaKitPreview extends StatefulWidget {
  const _MediaKitPreview({
    required this.channel,
    required this.live,
    this.startAt,
    this.onStopped,
  });
  final PlaylistEntry channel;
  final bool live;
  final Duration? startAt;
  final PreviewStopped? onStopped;
  @override
  State<_MediaKitPreview> createState() => _MediaKitPreviewState();
}

class _MediaKitPreviewState extends State<_MediaKitPreview> {
  /// Leitor que volta do ecrã inteiro (continua onde estava).
  late final returned = previewReturn.take(widget.channel.url);
  late final player = returned?.$1 ?? createPlayer(vod: !widget.live);
  late final controller = returned?.$2 ?? VideoController(player);
  StreamSubscription<String>? errors;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    // A pré-visualização começa a tocar: o mini-leitor de outro vídeo fecha.
    floatingPlayer.close();
    errors = player.stream.error.listen((_) {
      if (mounted) setState(() => failed = true);
    });
    if (returned == null) open();
  }

  void open() {
    failed = false;
    unawaited(
      player
          .open(
            Media(
              widget.channel.url.toString(),
              start: widget.live ? null : widget.startAt,
            ),
          )
          .catchError((Object _) {
            if (mounted) setState(() => failed = true);
          }),
    );
  }

  /// Guarda onde ficou (filmes/episódios) antes de mudar ou fechar.
  void report(_MediaKitPreview from) {
    final stopped = from.onStopped;
    if (from.live || stopped == null) return;
    final state = player.state;
    if (state.duration > Duration.zero) {
      stopped(from.channel, state.position, state.duration);
    }
  }

  @override
  void didUpdateWidget(covariant _MediaKitPreview old) {
    super.didUpdateWidget(old);
    if (old.channel.url != widget.channel.url) {
      report(old);
      setState(open);
    }
  }

  @override
  void dispose() {
    report(widget);
    unawaited(errors?.cancel());
    // Maximizar: o ecrã inteiro continua com este leitor (sem recarregar).
    if (!failed && playerHandoff.wants(widget.channel.url)) {
      playerHandoff.offer(widget.channel.url, (player, controller));
    } else {
      unawaited(player.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Video(controller: controller, controls: NoVideoControls),
      if (failed)
        Center(
          child: Text(
            widget.live
                ? tr('Sem sinal neste canal.')
                : tr('Não foi possível abrir este vídeo.'),
            style: const TextStyle(color: Colors.white70),
          ),
        )
      else
        StreamBuilder<bool>(
          stream: player.stream.buffering,
          // Leitor que volta do ecrã inteiro já está a tocar: o stream só
          // avisa mudanças, por isso parte do estado atual.
          initialData: returned == null || player.state.buffering,
          builder: (context, snapshot) => snapshot.data == true
              ? const Center(child: CircularProgressIndicator())
              : const SizedBox.shrink(),
        ),
    ],
  );
}

const previewMovieHint = 'Escolha um filme para pré-visualizar';
const previewEpisodeHint = 'Escolha um episódio para pré-visualizar';

/// Espaço reservado enquanto nada foi escolhido.
class PreviewPlaceholder extends StatelessWidget {
  const PreviewPlaceholder({
    super.key,
    this.text = 'Escolha um canal para pré-visualizar',
  });
  final String text;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AspectRatio(
        aspectRatio: 16 / 9,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Brand.surface,
            borderRadius: BorderRadius.all(Radius.circular(14)),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.smart_display_outlined, size: 48),
                const SizedBox(height: 10),
                Text(tr(text)),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
