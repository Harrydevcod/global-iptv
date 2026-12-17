import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/m3u.dart';
import 'epg_rows.dart';
import 'poster_grid.dart';

/// Constrói o vídeo da pré-visualização (nos testes troca-se por um falso).
typedef PreviewVideoBuilder = Widget Function(PlaylistEntry channel);

/// Painel à direita da lista de canais: o canal escolhido começa a tocar
/// aqui, com nome, agora/a seguir e "Ecrã inteiro".
class ChannelPreview extends StatelessWidget {
  const ChannelPreview({
    super.key,
    required this.channel,
    required this.onMaximize,
    this.epg,
    this.videoBuilder,
  });

  final PlaylistEntry channel;
  final VoidCallback onMaximize;
  final EpgRowScheduler? epg;
  final PreviewVideoBuilder? videoBuilder;

  @override
  Widget build(BuildContext context) {
    final rows = epg;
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
                      _MediaKitPreview(channel: channel),
                  // Clicar no vídeo também maximiza (rato / toque).
                  Material(
                    type: MaterialType.transparency,
                    child: InkWell(canRequestFocus: false, onTap: onMaximize),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            ChannelLogo(url: channel.logo, size: 44),
            const SizedBox(width: 12),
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
        if (rows != null) ...[
          const SizedBox(height: 8),
          NowNextLine(channel: channel, scheduler: rows),
        ],
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: onMaximize,
            icon: const Icon(Icons.fullscreen),
            label: const Text('Ecrã inteiro'),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'OK de novo no mesmo canal também abre em ecrã inteiro.',
          style: TextStyle(color: Color(0xffb6bfd3), fontSize: 13),
        ),
      ],
    );
  }
}

/// Leitor real da pré-visualização: um só Player que muda de canal.
class _MediaKitPreview extends StatefulWidget {
  const _MediaKitPreview({required this.channel});
  final PlaylistEntry channel;
  @override
  State<_MediaKitPreview> createState() => _MediaKitPreviewState();
}

class _MediaKitPreviewState extends State<_MediaKitPreview> {
  late final player = Player();
  late final controller = VideoController(player);
  StreamSubscription<String>? errors;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    errors = player.stream.error.listen((_) {
      if (mounted) setState(() => failed = true);
    });
    open();
  }

  void open() {
    failed = false;
    unawaited(
      player.open(Media(widget.channel.url.toString())).catchError((Object _) {
        if (mounted) setState(() => failed = true);
      }),
    );
  }

  @override
  void didUpdateWidget(covariant _MediaKitPreview old) {
    super.didUpdateWidget(old);
    if (old.channel.url != widget.channel.url) setState(open);
  }

  @override
  void dispose() {
    unawaited(errors?.cancel());
    unawaited(player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Video(controller: controller, controls: NoVideoControls),
      if (failed)
        const Center(
          child: Text(
            'Sem sinal neste canal.',
            style: TextStyle(color: Colors.white70),
          ),
        )
      else
        StreamBuilder<bool>(
          stream: player.stream.buffering,
          initialData: true,
          builder: (context, snapshot) => snapshot.data == true
              ? const Center(child: CircularProgressIndicator())
              : const SizedBox.shrink(),
        ),
    ],
  );
}

/// Espaço reservado enquanto nenhum canal foi escolhido.
class PreviewPlaceholder extends StatelessWidget {
  const PreviewPlaceholder({super.key});
  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AspectRatio(
        aspectRatio: 16 / 9,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color(0xff151b2d),
            borderRadius: BorderRadius.all(Radius.circular(14)),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.smart_display_outlined, size: 48),
                SizedBox(height: 10),
                Text('Escolha um canal para pré-visualizar'),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
