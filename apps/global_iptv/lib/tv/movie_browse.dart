import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/xtream.dart';
import 'poster_grid.dart';
import 'tv_navigation.dart';

/// Filmes ao estilo das plataformas de streaming: um destaque grande no
/// topo e filas horizontais (continuar a ver, novidades, mais bem
/// avaliados e uma fila por categoria).
class MovieBrowse extends StatefulWidget {
  const MovieBrowse({
    super.key,
    required this.items,
    required this.groups,
    required this.onDetails,
    required this.onPlay,
    required this.onCategory,
    this.loadInfo,
    this.progressOf,
    this.maxRows = 24,
  });

  /// Catálogo completo de filmes (já sem grupos bloqueados/ocultos).
  final Future<List<XtreamItem>> items;
  final List<XtreamCategory> groups;
  final ValueChanged<XtreamItem> onDetails, onPlay;
  final ValueChanged<String> onCategory;

  /// Detalhes para o destaque (imagem larga e sinopse).
  final Future<VodInfo> Function(XtreamItem item)? loadInfo;

  /// Fração já vista (0–1) ou null.
  final double? Function(XtreamItem item)? progressOf;
  final int maxRows;

  @override
  State<MovieBrowse> createState() => _MovieBrowseState();
}

double ratingOf(XtreamItem item) =>
    double.tryParse(item.rating.replaceAll(',', '.')) ?? 0;

/// Escolhe o destaque: dos 12 mais recentes com boa nota, um por dia.
XtreamItem? pickFeatured(List<XtreamItem> items, {DateTime? now}) {
  if (items.isEmpty) return null;
  final recent = [...items]..sort((a, b) => b.added.compareTo(a.added));
  final good = recent.where((i) => ratingOf(i) >= 6).take(12).toList();
  final pool = good.isNotEmpty ? good : recent.take(12).toList();
  final day = (now ?? DateTime.now()).difference(DateTime(2026)).inDays;
  return pool[day.abs() % pool.length];
}

class _Row {
  const _Row(this.title, this.items, {this.categoryId});
  final String title;
  final List<XtreamItem> items;
  final String? categoryId;
}

class _MovieBrowseState extends State<MovieBrowse> {
  List<XtreamItem>? items;
  Object? error;
  XtreamItem? featured;
  VodInfo? featuredInfo;

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load() async {
    try {
      final all = await widget.items;
      if (!mounted) return;
      final pick = pickFeatured(all);
      setState(() {
        items = all;
        featured = pick;
      });
      final loader = widget.loadInfo;
      if (pick != null && loader != null) {
        final info = await loader(pick);
        if (mounted && identical(pick, featured)) {
          setState(() => featuredInfo = info);
        }
      }
    } catch (e) {
      if (mounted && items == null) setState(() => error = e);
    }
  }

  List<_Row> rows(List<XtreamItem> all) {
    final out = <_Row>[];
    final progress = widget.progressOf;
    if (progress != null) {
      final started = [
        for (final i in all)
          if ((progress(i) ?? 0) > 0) i,
      ];
      if (started.isNotEmpty) out.add(_Row('Continuar a ver', started));
    }
    if (all.any((i) => i.added > 0)) {
      final recent = [...all]..sort((a, b) => b.added.compareTo(a.added));
      out.add(_Row('Novidades', recent.take(20).toList()));
    }
    final rated = all.where((i) => ratingOf(i) > 0).toList()
      ..sort((a, b) => ratingOf(b).compareTo(ratingOf(a)));
    if (rated.length >= 5) {
      out.add(_Row('Mais bem avaliados', rated.take(20).toList()));
    }
    final byGroup = <String, List<XtreamItem>>{};
    for (final i in all) {
      byGroup.putIfAbsent(i.categoryId, () => []).add(i);
    }
    for (final g in widget.groups) {
      final list = byGroup[g.id];
      if (list == null || list.isEmpty) continue;
      out.add(_Row(g.name, list.take(20).toList(), categoryId: g.id));
      if (out.length >= widget.maxRows) break;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final all = items;
    if (error != null) {
      return const Center(child: Text('Não foi possível carregar os filmes.'));
    }
    if (all == null) return const Center(child: CircularProgressIndicator());
    if (all.isEmpty) return const Center(child: Text('Sem filmes.'));
    final list = rows(all);
    final hero = featured;
    return CustomScrollView(
      slivers: [
        if (hero != null)
          SliverToBoxAdapter(
            child: FeaturedHero(
              item: hero,
              info: featuredInfo,
              onPlay: () => widget.onPlay(hero),
              onDetails: () => widget.onDetails(hero),
            ),
          ),
        SliverList.builder(
          itemCount: list.length,
          itemBuilder: (context, i) => PosterRow(
            title: list[i].title,
            items: list[i].items,
            progressOf: widget.progressOf,
            onOpen: widget.onDetails,
            onMore: list[i].categoryId == null
                ? null
                : () => widget.onCategory(list[i].categoryId!),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}

/// Destaque grande: imagem de fundo, título, dados, sinopse e botões.
class FeaturedHero extends StatelessWidget {
  const FeaturedHero({
    super.key,
    required this.item,
    required this.onPlay,
    required this.onDetails,
    this.info,
    this.label = 'Em destaque',
  });
  final XtreamItem item;
  final VodInfo? info;
  final VoidCallback onPlay, onDetails;
  final String label;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final height = (size.height * 0.5).clamp(300.0, 520.0);
    final image = posterUrl(info?.backdrop ?? '') ?? posterUrl(item.cover);
    final meta = [
      if ((info?.year ?? '').isNotEmpty) info!.year,
      if ((info?.duration ?? '').isNotEmpty) info!.duration,
      if (ratingOf(item) > 0) '★ ${ratingOf(item).toStringAsFixed(1)}',
      if ((info?.genre ?? '').isNotEmpty) info!.genre,
    ].join('  ·  ');
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image != null)
              Image.network(
                image.toString(),
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                cacheWidth: 1280,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Color(0xf20b1020),
                    Color(0x990b1020),
                    Color(0x000b1020),
                  ],
                  stops: [0, 0.45, 0.85],
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.center,
                  colors: [Color(0xff0b1020), Color(0x000b1020)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(36, 28, 36, 32),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label.toUpperCase(),
                        style: const TextStyle(
                          color: Color(0xffff9800),
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          meta,
                          style: const TextStyle(color: Color(0xffd0d6e6)),
                        ),
                      ],
                      if ((info?.plot ?? '').isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          info!.plot,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xffd0d6e6),
                            height: 1.35,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            autofocus: true,
                            onPressed: onPlay,
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Ver'),
                          ),
                          OutlinedButton.icon(
                            onPressed: onDetails,
                            icon: const Icon(Icons.info_outline),
                            label: const Text('Mais informações'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fila horizontal de capas com título e "Ver tudo".
class PosterRow extends StatelessWidget {
  const PosterRow({
    super.key,
    required this.title,
    required this.items,
    required this.onOpen,
    this.onMore,
    this.progressOf,
  });
  final String title;
  final List<XtreamItem> items;
  final ValueChanged<XtreamItem> onOpen;
  final VoidCallback? onMore;
  final double? Function(XtreamItem item)? progressOf;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            if (onMore != null)
              TextButton(onPressed: onMore, child: const Text('Ver tudo ›')),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 262,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, i) {
              final item = items[i];
              final done = progressOf?.call(item);
              return SizedBox(
                width: 140,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: PosterCard(
                        title: item.name,
                        image: item.cover,
                        rating: item.rating,
                        onTap: () => onOpen(item),
                      ),
                    ),
                    if (done != null && done > 0)
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: 46,
                        child: LinearProgressIndicator(
                          value: done,
                          color: tvFocusColor,
                          backgroundColor: const Color(0x55ffffff),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}
