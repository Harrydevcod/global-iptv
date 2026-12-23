// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/category_info.dart';
import 'tv_navigation.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Cor de destaque da marca (laranja): item escolhido, fila ativa, brilho.
Color get tvAccent => Brand.accent;

/// Brilho à volta do cartão focado (vê-se bem de longe, na TV).
/// Assinatura da marca: luz laranja por baixo do que tem o foco.
List<BoxShadow> get tvFocusGlow => [
  BoxShadow(
    color: Brand.accent.withAlpha(0x99),
    blurRadius: 28,
    spreadRadius: -8,
    offset: Offset(0, 12),
  ),
];

/// Fila horizontal com indicadores: setas ‹ › e esbatido nas pontas quando
/// há mais conteúdo, barra de posição por baixo e contador "3 / 20" com
/// barra laranja no título quando a fila tem o foco. O item focado fica
/// sempre à vista (desliza suavemente).
class ScrollRow extends StatefulWidget {
  const ScrollRow({
    super.key,
    required this.title,
    required this.itemCount,
    required this.itemBuilder,
    required this.height,
    this.action,
    this.trailing,
    this.spacing = 0,
    this.titleWeight = FontWeight.w700,
  });

  final String title;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// Altura dos cartões (a fila acrescenta margem para o brilho do foco).
  final double height;

  /// Junto ao título (ex.: "Gerir") e no fim da linha (ex.: "Ver tudo").
  final Widget? action, trailing;
  final double spacing;
  final FontWeight titleWeight;

  @override
  State<ScrollRow> createState() => ScrollRowState();
}

class ScrollRowState extends State<ScrollRow> {
  final controller = ScrollController();
  bool rowFocused = false;
  int current = -1;
  bool canLeft = false, canRight = false;
  double fraction = 0, visible = 1;

  @override
  void initState() {
    super.initState();
    controller.addListener(measure);
    WidgetsBinding.instance.addPostFrameCallback((_) => measure());
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void measure() {
    if (!mounted || !controller.hasClients) return;
    final p = controller.position;
    if (!p.hasContentDimensions || !p.hasViewportDimension) return;
    final max = p.maxScrollExtent;
    final left = p.pixels > 4;
    final right = p.pixels < max - 4;
    final total = max + p.viewportDimension;
    final nextVisible = total <= 0 ? 1.0 : p.viewportDimension / total;
    final nextFraction = max <= 0 ? 0.0 : (p.pixels / max).clamp(0.0, 1.0);
    if (left == canLeft &&
        right == canRight &&
        (nextFraction - fraction).abs() < 0.002 &&
        (nextVisible - visible).abs() < 0.002) {
      return;
    }
    setState(() {
      canLeft = left;
      canRight = right;
      fraction = nextFraction;
      visible = nextVisible;
    });
  }

  /// Setas (rato/toque): avança ou recua quase um ecrã.
  void page(int direction) {
    if (!controller.hasClients) return;
    final p = controller.position;
    final target = (p.pixels + direction * p.viewportDimension * 0.8).clamp(
      0.0,
      p.maxScrollExtent,
    );
    controller.animateTo(
      target,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Widget arrow(bool show, IconData icon, int direction, Alignment at) => Align(
    alignment: at,
    child: IgnorePointer(
      ignoring: !show,
      child: AnimatedOpacity(
        opacity: show ? 1 : 0,
        duration: const Duration(milliseconds: 150),
        // Fora da navegação do comando: as setas são para rato e toque.
        child: ExcludeFocus(
          child: Material(
            color: Brand.bg.withAlpha(0xcc),
            shape: const CircleBorder(
              side: BorderSide(color: Color(0x55ffffff)),
            ),
            child: InkWell(
              key: ValueKey('seta-${widget.title}-$direction'),
              customBorder: const CircleBorder(),
              onTap: () => page(direction),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(icon, size: 26),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    const fade = 0.06;
    final list = NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) => measure());
        return false;
      },
      child: FocusTraversalGroup(
        child: ListView.separated(
          controller: controller,
          scrollDirection: Axis.horizontal,
          // Margem de 6 px: o 1.º cartão alinha com o título e o brilho do
          // foco cabe dentro da fila. Corta nas bordas: nenhum cartão sai da
          // fila para cima das margens ou do resto do ecrã.
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          clipBehavior: Clip.hardEdge,
          itemCount: widget.itemCount,
          separatorBuilder: (_, _) => SizedBox(width: widget.spacing),
          itemBuilder: (context, i) => Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (focused) {
              if (!focused) return;
              setState(() => current = i);
              Scrollable.ensureVisible(
                context,
                alignment: 0.12,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
              );
              // Na vertical, a fila inteira (com o título) fica à vista;
              // sem isto o título saía pelo topo.
              Scrollable.ensureVisible(
                this.context,
                alignment: 0.06,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
              );
            },
            child: widget.itemBuilder(context, i),
          ),
        ),
      ),
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) => setState(() => rowFocused = focused),
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: rowFocused ? 4 : 0,
                    height: 22,
                    margin: EdgeInsets.only(right: rowFocused ? 10 : 0),
                    decoration: BoxDecoration(
                      color: tvAccent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: widget.titleWeight,
                        color: rowFocused ? Colors.white : Brand.ink,
                      ),
                    ),
                  ),
                  if (rowFocused && current >= 0 && widget.itemCount > 1) ...[
                    const SizedBox(width: 12),
                    Text(
                      '${current + 1} / ${widget.itemCount}',
                      key: ValueKey('posicao-${widget.title}'),
                      style: TextStyle(
                        color: Brand.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (widget.action != null) ...[
                    const SizedBox(width: 12),
                    widget.action!,
                  ],
                  if (widget.trailing != null) ...[
                    const Spacer(),
                    widget.trailing!,
                  ],
                ],
              ),
            ),
            SizedBox(
              height: widget.height + 24,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => LinearGradient(
                        colors: [
                          canLeft ? Colors.transparent : Colors.white,
                          Colors.white,
                          Colors.white,
                          canRight ? Colors.transparent : Colors.white,
                        ],
                        stops: const [0, fade, 1 - fade, 1],
                      ).createShader(rect),
                      child: list,
                    ),
                  ),
                  arrow(canLeft, Icons.chevron_left, -1, Alignment.centerLeft),
                  arrow(
                    canRight,
                    Icons.chevron_right,
                    1,
                    Alignment.centerRight,
                  ),
                ],
              ),
            ),
            // Barra de posição: onde está a parte visível na fila toda.
            AnimatedOpacity(
              opacity: canLeft || canRight ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final width = box.maxWidth;
                    final thumb = (width * visible).clamp(24.0, width);
                    return SizedBox(
                      height: 3,
                      child: Stack(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0x1fffffff),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          Positioned(
                            left: (width - thumb) * fraction,
                            width: thumb,
                            top: 0,
                            bottom: 0,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              decoration: BoxDecoration(
                                color: rowFocused
                                    ? tvAccent
                                    : const Color(0x66ffffff),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Item da barra lateral: barra laranja e texto forte no escolhido,
/// moldura branca e seta no focado (comando da TV).
class SideNavItem extends StatefulWidget {
  const SideNavItem({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  State<SideNavItem> createState() => _SideNavItemState();
}

class _SideNavItemState extends State<SideNavItem> {
  bool focused = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final strong = selected || focused;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        focusColor: Colors.transparent,
        onFocusChange: (value) => setState(() => focused = value),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.fromLTRB(0, 9, 8, 9),
          decoration: BoxDecoration(
            color: focused
                ? const Color(0x26ffffff)
                : selected
                ? Brand.accent.withAlpha(0x24)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: focused ? tvFocusColor : Colors.transparent,
              width: 2,
            ),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 4,
                height: 22,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: selected ? tvAccent : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: 20,
                  color: selected
                      ? tvAccent
                      : focused
                      ? Colors.white
                      : Brand.muted,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  tr(widget.label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: strong ? Colors.white : Brand.ink2,
                    fontWeight: selected
                        ? FontWeight.w800
                        : focused
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
              AnimatedOpacity(
                opacity: focused ? 1 : 0,
                duration: const Duration(milliseconds: 120),
                child: const Icon(Icons.chevron_right, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Selo com o código do país (ex.: "PT") na barra lateral; as bandeiras em
/// emoji não aparecem no Windows, o selo vê-se em todo o lado.
class CountryBadge extends StatelessWidget {
  const CountryBadge({super.key, required this.code});
  final String code;

  @override
  Widget build(BuildContext context) => code.isEmpty
      ? const Icon(Icons.public, size: 20)
      : SizedBox(
          width: 38,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0x1fffffff),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0x33ffffff)),
            ),
            child: Text(
              code,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ),
        );
}

/// Título de região entre os países (Lusófonos, Europa, África...).
class RegionCaption extends StatelessWidget {
  const RegionCaption(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 14, 10, 4),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: Brand.dim,
      ),
    ),
  );
}

IconData genreIcon(CategoryGenre genre) => switch (genre) {
  CategoryGenre.sports => Icons.sports_soccer,
  CategoryGenre.news => Icons.article_outlined,
  CategoryGenre.kids => Icons.child_care,
  CategoryGenre.movies => Icons.movie_outlined,
  CategoryGenre.series => Icons.theaters_outlined,
  CategoryGenre.documentary => Icons.travel_explore,
  CategoryGenre.music => Icons.music_note_outlined,
  CategoryGenre.religion => Icons.church_outlined,
  CategoryGenre.uhd => Icons.hd_outlined,
  CategoryGenre.events => Icons.event_outlined,
  CategoryGenre.general => Icons.tv,
  CategoryGenre.adult => Icons.lock_outline,
  CategoryGenre.other => Icons.more_horiz,
};
