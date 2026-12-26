import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'brand.dart';

import 'package:url_launcher/url_launcher.dart';

import '../core/category_info.dart';
import '../core/featured_prefs.dart';
import '../core/trailer_source.dart';
import '../core/xtream.dart';
import 'catalog_loading.dart';
import 'focus_visuals.dart';
import 'poster_grid.dart';
import 'trailer_screen.dart';
import '../l10n/strings.dart';
import '../core/recommend.dart';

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
    this.loading,
    this.onRetry,
    this.emptyText = 'Sem filmes.',
    this.errorText = 'Não foi possível carregar os filmes.',
    this.playLabel = 'Ver',
    this.openTrailer,
    this.rotate = const Duration(seconds: 9),
    this.actionsFor,
    this.inMyList,
    this.onlyGroups = false,
  });

  /// Só títulos das categorias em [groups] (países escolhidos em Definições).
  final bool onlyGroups;

  /// Ações rápidas em cada capa das filas.
  final PosterActions? Function(XtreamItem item)? actionsFor;

  /// Títulos guardados em "A minha lista" (mostra a fila se houver).
  final bool Function(XtreamItem item)? inMyList;

  /// Textos que mudam entre filmes e séries.
  final String emptyText, errorText, playLabel;

  /// Abre o trailer (por defeito, YouTube fora da app).
  final Future<void> Function(Uri url)? openTrailer;

  /// Tempo de cada destaque antes de passar ao seguinte (zero = parado).
  final Duration rotate;

  /// "Tentar novamente" depois de um erro (o pai cria um pedido novo).
  final VoidCallback? onRetry;

  /// Indicador enquanto o catálogo chega (ex.: MB recebidos).
  final Widget? loading;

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

/// Escolhe o destaque principal (o primeiro de [pickFeaturedList]).
XtreamItem? pickFeatured(List<XtreamItem> items, {DateTime? now}) {
  final list = pickFeaturedList(items, now: now, count: 1);
  return list.isEmpty ? null : list.first;
}

/// Destaques: pontua cada título por novidade (entre os 300 mais
/// recentes), nota e gosto (categorias que já começou a ver), exige capa,
/// tira os que já viu quase todos e escolhe [count] de categorias
/// diferentes. Muda todos os dias, sem ser ao acaso a cada abertura.
List<XtreamItem> pickFeaturedList(
  List<XtreamItem> items, {
  DateTime? now,
  int count = 5,
  Set<String> likedCategories = const {},
  double? Function(XtreamItem item)? progressOf,
  Set<String>? preferredCategories,
}) {
  if (items.isEmpty || count <= 0) return const [];
  // País/língua escolhido em Definições: só essas categorias (se houver
  // títulos lá; senão, todo o catálogo).
  final preferred = preferredCategories;
  if (preferred != null) {
    final only = [
      for (final i in items)
        if (preferred.contains(i.categoryId)) i,
    ];
    if (only.isNotEmpty) items = only;
  }
  final recent = [...items]..sort((a, b) => b.added.compareTo(a.added));
  final rank = <XtreamItem, int>{
    for (final (i, item) in recent.take(300).indexed) item: i,
  };
  final hasDates = items.any((i) => i.added > 0);
  double score(XtreamItem item) {
    final r = rank[item];
    final fresh = !hasDates || r == null ? 0.0 : 1 - r / 300;
    final rating = (ratingOf(item) / 10).clamp(0.0, 1.0);
    final liked = likedCategories.contains(item.categoryId) ? 0.35 : 0.0;
    return fresh * 0.5 + rating * 0.5 + liked;
  }

  bool eligible(XtreamItem item) =>
      item.cover.trim().isNotEmpty && (progressOf?.call(item) ?? 0) < 0.9;
  var pool = items.where(eligible).toList();
  if (pool.isEmpty) pool = [...items];
  // Sem nota nem datas, a nota fraca não deve ganhar a quem não tem nota.
  pool.removeWhere((i) => ratingOf(i) > 0 && ratingOf(i) < 5);
  if (pool.isEmpty) pool = [...items];
  pool.sort((a, b) => score(b).compareTo(score(a)));
  final top = pool.take(40).toList();
  final day = (now ?? DateTime.now()).difference(DateTime(2026)).inDays.abs();
  // Roda o ponto de partida todos os dias.
  final start = top.isEmpty ? 0 : (day * 7) % top.length;
  final rotated = [...top.skip(start), ...top.take(start)];
  final out = <XtreamItem>[];
  final seen = <String>{};
  for (final item in rotated) {
    if (out.length >= count) break;
    if (seen.add(item.categoryId)) out.add(item);
  }
  for (final item in rotated) {
    if (out.length >= count) break;
    if (!out.contains(item)) out.add(item);
  }
  return out;
}

/// Toca o trailer dentro da app (ecrã inteiro); se não for do YouTube,
/// abre-o fora.
Future<void> launchTrailer(
  BuildContext context,
  Uri url, {
  String title = 'Trailer',
}) async {
  if (youtubeIdOf(url.toString()) != null) {
    await showTrailer(context, url, title: title);
    return;
  }
  final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('Não foi possível abrir o trailer.'))),
    );
  }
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
  List<XtreamItem> featuredList = const [];
  int heroIndex = 0;
  final infos = <String, VodInfo>{};
  Timer? rotation;

  /// Última tecla carregada no destaque: durante 20 s não muda sozinho
  /// (quem está a escolher não perde o título de vista).
  DateTime? lastHeroKey;
  static const heroPause = Duration(seconds: 20);

  XtreamItem? get featured =>
      featuredList.isEmpty ? null : featuredList[heroIndex];

  @override
  void initState() {
    super.initState();
    // Histórico para "Escolhidos para si" e "Porque viu…".
    if (watchHistory.items.isEmpty) {
      unawaited(
        watchHistory.load().then((_) {
          if (mounted && watchHistory.items.isNotEmpty) setState(() {});
        }),
      );
    }
    featuredPrefs.addListener(repick);
    unawaited(load());
  }

  @override
  void dispose() {
    featuredPrefs.removeListener(repick);
    rotation?.cancel();
    super.dispose();
  }

  /// Categorias dos países/línguas escolhidos em Definições (null = todos).
  Set<String>? preferredCategories() {
    final codes = featuredPrefs.countries;
    if (codes.isEmpty) return null;
    return {
      for (final g in widget.groups)
        if (codes.contains(categoryCountry(g.name).code)) g.id,
    };
  }

  /// Catálogo limitado às categorias mostradas (quando [onlyGroups]).
  List<XtreamItem> scoped(List<XtreamItem> all) {
    if (!widget.onlyGroups) return all;
    final ids = {for (final g in widget.groups) g.id};
    return [
      for (final i in all)
        if (ids.contains(i.categoryId)) i,
    ];
  }

  List<XtreamItem> pick(List<XtreamItem> raw) {
    final all = scoped(raw);
    final progress = widget.progressOf;
    final liked = progress == null
        ? <String>{}
        : {
            for (final i in all)
              if ((progress(i) ?? 0) > 0) i.categoryId,
          };
    return pickFeaturedList(
      all,
      likedCategories: liked,
      progressOf: progress,
      preferredCategories: preferredCategories(),
    );
  }

  /// A escolha de país/língua mudou: refaz os destaques já.
  void repick() {
    final all = items;
    if (!mounted || all == null) return;
    setState(() {
      featuredList = pick(all);
      heroIndex = 0;
    });
    unawaited(loadInfo(0));
    startRotation();
  }

  void startRotation() {
    if (rotation != null ||
        featuredList.length < 2 ||
        widget.rotate <= Duration.zero) {
      return;
    }
    rotation = Timer.periodic(widget.rotate, (_) {
      final last = lastHeroKey;
      if (last == null || DateTime.now().difference(last) >= heroPause) {
        showHero(heroIndex + 1);
      }
    });
  }

  Future<void> load() async {
    try {
      // Sem esperar: se a escolha de país chegar depois, avisa e refaz.
      unawaited(featuredPrefs.load());
      final all = await widget.items;
      if (!mounted) return;
      final picks = pick(all);
      setState(() {
        items = all;
        featuredList = picks;
        heroIndex = 0;
      });
      unawaited(loadInfo(0));
      startRotation();
    } catch (e) {
      if (mounted && items == null) setState(() => error = e);
    }
  }

  Future<void> loadInfo(int index) async {
    final loader = widget.loadInfo;
    if (loader == null || index >= featuredList.length) return;
    final item = featuredList[index];
    if (infos.containsKey(item.id)) return;
    try {
      final info = await loader(item);
      if (mounted) setState(() => infos[item.id] = info);
    } catch (_) {
      // Sem detalhes: o destaque mostra só a capa e o nome.
    }
  }

  void showHero(int index) {
    if (!mounted || featuredList.isEmpty) return;
    final next = index % featuredList.length;
    setState(() => heroIndex = next < 0 ? next + featuredList.length : next);
    unawaited(loadInfo(heroIndex));
    // Já prepara o seguinte (imagem e sinopse sem espera).
    unawaited(loadInfo((heroIndex + 1) % featuredList.length));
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
    final mine = widget.inMyList;
    if (mine != null) {
      final saved = [
        for (final i in all)
          if (mine(i)) i,
      ];
      if (saved.isNotEmpty) out.add(_Row(tr('A minha lista'), saved));
    }
    // Recomendações pelo que este perfil já abriu.
    final history = watchHistory.items;
    if (history.isNotEmpty) {
      final ids = {for (final i in all) i.id};
      final seen = {for (final w in history) w.id};
      final mineHistory = [
        for (final w in history)
          if (ids.contains(w.id)) w,
      ];
      final picked = pickedForYou(all, categoryAffinity(mineHistory), seen);
      if (picked.length >= 4) out.add(_Row(tr('Escolhidos para si'), picked));
      if (mineHistory.isNotEmpty) {
        final seed = mineHistory.first;
        final similar = becauseYouWatched(seed, all, seen);
        if (similar.length >= 4) {
          out.add(_Row(tr('Porque viu {0}', [seed.name]), similar));
        }
      }
    }
    if (all.any((i) => i.added > 0)) {
      final recent = [...all]..sort((a, b) => b.added.compareTo(a.added));
      out.add(_Row('Novidades', recent.take(20).toList()));
    }
    final rated = all.where((i) => ratingOf(i) > 0).toList()
      ..sort((a, b) => ratingOf(b).compareTo(ratingOf(a)));
    if (rated.length >= 5) {
      out.add(_Row(tr('Mais bem avaliados'), rated.take(20).toList()));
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
      return CatalogErrorView(
        message: error is XtreamException
            ? (error! as XtreamException).message
            : widget.errorText,
        onRetry: widget.onRetry ?? () {},
      );
    }
    if (all == null) {
      return widget.loading ?? const Center(child: CircularProgressIndicator());
    }
    if (all.isEmpty) return Center(child: Text(tr(widget.emptyText)));
    final list = rows(scoped(all));
    final hero = featured;
    return CustomScrollView(
      slivers: [
        if (hero != null)
          SliverToBoxAdapter(
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (_, _) {
                lastHeroKey = DateTime.now();
                return KeyEventResult.ignored;
              },
              child: FeaturedHero(
                item: hero,
                info: infos[hero.id],
                playLabel: widget.playLabel,
                position: featuredList.length > 1
                    ? (heroIndex, featuredList.length)
                    : null,
                onPlay: () => widget.onPlay(hero),
                onDetails: () => widget.onDetails(hero),
                // Sempre disponível: sem trailer no catálogo, procura-o.
                onTrailer: () {
                  final url = infos[hero.id]?.trailerUrl;
                  final open = widget.openTrailer;
                  unawaited(
                    open != null && url != null
                        ? open(url)
                        : playTrailerFor(context, hero, catalogUrl: url),
                  );
                },
                onPrevious: () => showHero(heroIndex - 1),
                onNext: () => showHero(heroIndex + 1),
              ),
            ),
          ),
        SliverList.builder(
          itemCount: list.length,
          itemBuilder: (context, i) => PosterRow(
            title: list[i].title,
            items: list[i].items,
            progressOf: widget.progressOf,
            actionsFor: widget.actionsFor,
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
    this.playLabel = 'Ver',
    this.onTrailer,
    this.onPrevious,
    this.onNext,
    this.position,
    this.autofocus = true,
  });
  final XtreamItem item;
  final VodInfo? info;
  final VoidCallback onPlay, onDetails;
  final VoidCallback? onTrailer, onPrevious, onNext;
  final String label, playLabel;

  /// (atual, total) dos destaques a rodar, ou null com um só.
  final (int, int)? position;
  final bool autofocus;

  /// Telemóvel: "Ver" a toda a largura e o resto em ícones redondos.
  Widget phoneButtons() => Row(
    children: [
      Expanded(
        child: FilledButton.icon(
          key: const ValueKey('destaque-ver'),
          autofocus: autofocus,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: onPlay,
          icon: const Icon(Icons.play_arrow),
          label: Text(tr(playLabel)),
        ),
      ),
      if (onTrailer != null) ...[
        const SizedBox(width: 8),
        IconButton.outlined(
          key: const ValueKey('destaque-trailer'),
          tooltip: tr('Trailer'),
          onPressed: onTrailer,
          icon: const Icon(Icons.smart_display_outlined),
        ),
      ],
      const SizedBox(width: 8),
      IconButton.outlined(
        key: const ValueKey('destaque-info'),
        tooltip: tr('Mais informações'),
        onPressed: onDetails,
        icon: const Icon(Icons.info_outline),
      ),
      if (position != null) ...[
        const SizedBox(width: 8),
        IconButton.outlined(
          key: const ValueKey('destaque-seguinte'),
          tooltip: tr('Destaque seguinte'),
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final phone = size.width < 600;
    final height = phone
        ? (size.height * 0.52).clamp(380.0, 480.0)
        : (size.height * 0.5).clamp(300.0, 520.0);
    final image = posterUrl(info?.backdrop ?? '') ?? posterUrl(item.cover);
    final meta = MetaLine([
      if ((info?.year ?? '').isNotEmpty) info!.year,
      if ((info?.duration ?? '').isNotEmpty) info!.duration,
      if ((info?.genre ?? '').isNotEmpty) info!.genre,
    ], rating: ratingOf(item));
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Só a imagem faz a transição: os botões ficam (e o foco neles).
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 450),
              child: image == null
                  ? const SizedBox.expand(key: ValueKey('sem-imagem'))
                  : Image.network(
                      image.toString(),
                      key: ValueKey(image.toString()),
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                      alignment: Alignment.topCenter,
                      cacheWidth: 1280,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Brand.bg.withAlpha(0xf2),
                    Brand.bg.withAlpha(0x99),
                    Brand.bg.withAlpha(0x00),
                  ],
                  stops: [0, 0.45, 0.85],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.center,
                  colors: [Brand.bg, Brand.bg.withAlpha(0x00)],
                ),
              ),
            ),
            Padding(
              padding: phone
                  ? const EdgeInsets.fromLTRB(18, 18, 18, 18)
                  : const EdgeInsets.fromLTRB(36, 28, 36, 32),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        position == null
                            ? tr(label)
                            : '${tr(label)}   '
                                  '${position!.$1 + 1} / ${position!.$2}',
                        style: TextStyle(
                          color: Brand.muted,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        (info?.title ?? '').isNotEmpty
                            ? info!.title
                            : item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style:
                            (phone
                                    ? Theme.of(context).textTheme.headlineMedium
                                    : Theme.of(context).textTheme.displaySmall)
                                ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      if (!meta.isEmpty) ...[const SizedBox(height: 8), meta],
                      if ((info?.plot ?? '').isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          info!.plot,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Brand.ink2, height: 1.35),
                        ),
                      ],
                      const SizedBox(height: 18),
                      if (phone)
                        phoneButtons()
                      else
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              key: const ValueKey('destaque-ver'),
                              autofocus: autofocus,
                              onPressed: onPlay,
                              icon: const Icon(Icons.play_arrow),
                              label: Text(tr(playLabel)),
                            ),
                            if (onTrailer != null)
                              OutlinedButton.icon(
                                key: const ValueKey('destaque-trailer'),
                                onPressed: onTrailer,
                                icon: const Icon(Icons.smart_display_outlined),
                                label: Text(tr('Trailer')),
                              ),
                            OutlinedButton.icon(
                              key: const ValueKey('destaque-info'),
                              onPressed: onDetails,
                              icon: const Icon(Icons.info_outline),
                              label: Text(tr('Mais informações')),
                            ),
                            if (position != null) ...[
                              IconButton(
                                key: const ValueKey('destaque-anterior'),
                                tooltip: tr('Destaque anterior'),
                                onPressed: onPrevious,
                                icon: const Icon(Icons.chevron_left),
                              ),
                              IconButton(
                                key: const ValueKey('destaque-seguinte'),
                                tooltip: tr('Destaque seguinte'),
                                onPressed: onNext,
                                icon: const Icon(Icons.chevron_right),
                              ),
                            ],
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
    this.actionsFor,
  });
  final String title;
  final List<XtreamItem> items;
  final ValueChanged<XtreamItem> onOpen;
  final VoidCallback? onMore;
  final double? Function(XtreamItem item)? progressOf;

  /// Ações rápidas de cada capa (Ver, Minha lista, Trailer, Informações).
  final PosterActions? Function(XtreamItem item)? actionsFor;

  @override
  Widget build(BuildContext context) => ScrollRow(
    title: title,
    titleWeight: FontWeight.w800,
    height: 246,
    spacing: 14,
    itemCount: items.length,
    trailing: onMore == null
        ? null
        : TextButton(onPressed: onMore, child: Text(tr('Ver tudo ›'))),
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
                actions: actionsFor?.call(item),
              ),
            ),
            if (done != null && done > 0)
              Positioned(
                left: 8,
                right: 8,
                bottom: 46,
                child: LinearProgressIndicator(
                  value: done,
                  color: tvAccent,
                  backgroundColor: const Color(0x55ffffff),
                ),
              ),
          ],
        ),
      );
    },
  );
}
