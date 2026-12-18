import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/downloads.dart';
import '../core/xtream.dart';
import 'download_button.dart';
import 'movie_browse.dart';
import 'poster_grid.dart';
import 'trailer_screen.dart';
import '../l10n/strings.dart';

/// Página do filme: imagem larga, cartaz, sinopse, elenco, duração, género,
/// "Ver"/"Continuar", trailer e títulos parecidos.
class MovieDetailsScreen extends StatefulWidget {
  const MovieDetailsScreen({
    super.key,
    required this.item,
    required this.loadInfo,
    required this.onPlay,
    this.progressOf,
    this.onRestart,
    this.similar = const [],
    this.openTrailer,
    this.playLabel = 'Ver',
    this.downloadOf,
  });

  /// Pedido para descarregar (só filmes; null = sem botão).
  final DownloadRequest? Function(XtreamItem item)? downloadOf;

  /// "Ver" (filmes) ou "Episódios" (séries).
  final String playLabel;
  final XtreamItem item;
  final Future<VodInfo> Function(XtreamItem item) loadInfo;
  final void Function(BuildContext context, XtreamItem item) onPlay;

  /// "Ver desde o início" (esquece o ponto onde ficou).
  final Future<void> Function(XtreamItem item)? onRestart;
  final double? Function(XtreamItem item)? progressOf;
  final List<XtreamItem> similar;

  /// Só para testes: abre o trailer sem o browser.
  final Future<void> Function(Uri url)? openTrailer;

  @override
  State<MovieDetailsScreen> createState() => _MovieDetailsScreenState();
}

class _MovieDetailsScreenState extends State<MovieDetailsScreen> {
  late Future<VodInfo> info = widget.loadInfo(widget.item);

  Future<void> trailer(Uri? url) async {
    final open = widget.openTrailer;
    if (open != null && url != null) return open(url);
    await playTrailerFor(context, widget.item, catalogUrl: url);
  }

  Widget fact(String label, String value) => value.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$label: ',
                  style: const TextStyle(color: Color(0xff8e97ad)),
                ),
                TextSpan(text: value),
              ],
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        );

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final done = widget.progressOf?.call(item);
    final started = done != null && done > 0;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(backgroundColor: Colors.transparent),
      body: FutureBuilder<VodInfo>(
        future: info,
        builder: (context, snapshot) {
          final data = snapshot.data ?? const VodInfo();
          final backdrop =
              posterUrl(data.backdrop) ??
              posterUrl(data.poster) ??
              posterUrl(item.cover);
          final poster = data.poster.isNotEmpty ? data.poster : item.cover;
          final trailerUrl = data.trailerUrl;
          final wide = MediaQuery.sizeOf(context).width >= 900;
          final phone = MediaQuery.sizeOf(context).width < 600;
          final meta = [
            if (data.year.isNotEmpty) data.year,
            if (data.duration.isNotEmpty) data.duration,
            if (ratingOf(item) > 0) '★ ${ratingOf(item).toStringAsFixed(1)}',
          ].join('  ·  ');
          final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                data.title.isNotEmpty ? data.title : item.name,
                style:
                    (phone
                            ? Theme.of(context).textTheme.headlineMedium
                            : Theme.of(context).textTheme.displaySmall)
                        ?.copyWith(fontWeight: FontWeight.w900),
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(meta, style: const TextStyle(color: Color(0xffd0d6e6))),
              ],
              if (started) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: 280,
                  child: LinearProgressIndicator(value: done),
                ),
              ],
              const SizedBox(height: 18),
              if (phone) ...[
                // Telemóvel: o botão principal a toda a largura.
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    autofocus: true,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 50),
                    ),
                    onPressed: () => widget.onPlay(context, item),
                    icon: const Icon(Icons.play_arrow),
                    label: Text(started ? 'Continuar' : widget.playLabel),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (!phone)
                    FilledButton.icon(
                      autofocus: true,
                      onPressed: () => widget.onPlay(context, item),
                      icon: const Icon(Icons.play_arrow),
                      label: Text(started ? 'Continuar' : widget.playLabel),
                    ),
                  if (started && widget.onRestart != null)
                    OutlinedButton.icon(
                      onPressed: () async {
                        await widget.onRestart!(item);
                        if (context.mounted) widget.onPlay(context, item);
                      },
                      icon: const Icon(Icons.replay),
                      label: Text(tr('Desde o início')),
                    ),
                  if (widget.downloadOf?.call(item) case final request?)
                    DownloadButton(request: request),
                  OutlinedButton.icon(
                    key: const ValueKey('detalhes-trailer'),
                    onPressed: () => trailer(trailerUrl),
                    icon: const Icon(Icons.smart_display_outlined),
                    label: Text(tr('Trailer')),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (snapshot.connectionState != ConnectionState.done)
                const SizedBox(width: 240, child: LinearProgressIndicator())
              else if (data.plot.isNotEmpty)
                Text(
                  data.plot,
                  style: const TextStyle(height: 1.45, fontSize: 16),
                ),
              fact('Género', data.genre),
              fact('Elenco', data.cast),
              fact('Realização', data.director),
            ],
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              if (backdrop != null)
                Opacity(
                  opacity: 0.45,
                  child: Image.network(
                    backdrop.toString(),
                    fit: BoxFit.cover,
                    cacheWidth: 1280,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xff0b1020), Color(0x660b1020)],
                  ),
                ),
              ),
              ListView(
                padding: phone
                    ? const EdgeInsets.fromLTRB(16, 84, 16, 24)
                    : const EdgeInsets.fromLTRB(48, 90, 48, 32),
                children: [
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 240,
                          height: 360,
                          child: PosterCard(
                            title: item.name,
                            image: poster,
                            rating: item.rating,
                            onTap: () => widget.onPlay(context, item),
                          ),
                        ),
                        const SizedBox(width: 36),
                        Expanded(child: text),
                      ],
                    )
                  else
                    text,
                  if (widget.similar.isNotEmpty)
                    PosterRow(
                      title: tr('Mais parecidos'),
                      items: widget.similar,
                      progressOf: widget.progressOf,
                      onOpen: (other) => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => MovieDetailsScreen(
                            item: other,
                            loadInfo: widget.loadInfo,
                            onPlay: widget.onPlay,
                            onRestart: widget.onRestart,
                            progressOf: widget.progressOf,
                            similar: [
                              for (final s in widget.similar)
                                if (s.id != other.id) s,
                              if (widget.item.categoryId == other.categoryId)
                                widget.item,
                            ],
                            openTrailer: widget.openTrailer,
                            playLabel: widget.playLabel,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
