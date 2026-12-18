import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/epg.dart';
import 'focus_visuals.dart';
import 'poster_grid.dart';
import 'tv_navigation.dart';
import '../l10n/strings.dart';

/// Margens seguras de TV (diretrizes Android TV: 48 dp nos lados, 27 dp em
/// cima e em baixo), para nada ficar cortado pelo overscan.
const homeSafePadding = EdgeInsets.fromLTRB(48, 27, 48, 27);

/// Margem do ecrã: a da TV (zona segura) ou uma mais curta no telemóvel.
EdgeInsets homeSafePaddingOf(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 600
    ? const EdgeInsets.fromLTRB(12, 16, 12, 24)
    : homeSafePadding;

/// Cartão focável do ecrã inicial: cresce e ganha contorno ao receber foco,
/// para se ver de longe qual está selecionado.
class HomeTile extends StatefulWidget {
  const HomeTile({
    super.key,
    required this.title,
    required this.onPressed,
    this.subtitle,
    this.icon,
    this.logo = '',
    this.width = 196,
    this.height = 118,
    this.progress,
    this.badge,
    this.accent = const Color(0xffa77cff),
    this.focusNode,
    this.autofocus = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;

  /// Logótipo do canal; se houver, aparece no lugar do ícone.
  final String logo;
  final VoidCallback onPressed;
  final double width, height;

  /// Barra de progresso (0–1) para "Continuar a ver".
  final double? progress;

  /// Ícone pequeno no canto (ex.: estrela de favorito).
  final IconData? badge;
  final Color accent;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<HomeTile> createState() => _HomeTileState();
}

class _HomeTileState extends State<HomeTile> {
  bool focused = false;

  @override
  Widget build(BuildContext context) => Padding(
    // Espaço para o cartão crescer sem tapar os vizinhos.
    padding: const EdgeInsets.all(6),
    child: AnimatedScale(
      scale: focused ? 1.06 : 1,
      duration: const Duration(milliseconds: 120),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          boxShadow: focused ? tvFocusGlow : null,
        ),
        child: Material(
          color: focused ? const Color(0xff222b45) : const Color(0xff151b2d),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: focused ? tvFocusColor : const Color(0x22ffffff),
              width: focused ? 3 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            focusNode: widget.focusNode,
            autofocus: widget.autofocus,
            onFocusChange: (value) => setState(() => focused = value),
            onTap: widget.onPressed,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (widget.logo.isNotEmpty)
                        ChannelLogo(url: widget.logo, size: 40)
                      else if (widget.icon != null)
                        Icon(widget.icon, color: widget.accent, size: 28),
                      const Spacer(),
                      if (widget.badge != null)
                        Icon(
                          widget.badge,
                          size: 18,
                          color: const Color(0xffffb74d),
                        ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.subtitle != null)
                    Text(
                      widget.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xffb6bfd3),
                      ),
                    ),
                  if (widget.progress != null) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: widget.progress,
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(2),
                      color: const Color(0xffff9800),
                      backgroundColor: const Color(0x33ffffff),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Fila horizontal com título (padrão "browse" da Android TV: cima/baixo
/// muda de fila, esquerda/direita anda dentro dela).
class HomeRow extends StatelessWidget {
  const HomeRow({
    super.key,
    required this.title,
    required this.children,
    this.height = 130,
    this.action,
  });

  final String title;

  /// Botão ao lado do título (ex.: "Gerir" para apagar do histórico).
  final Widget? action;
  final List<Widget> children;
  final double height;

  @override
  Widget build(BuildContext context) => ScrollRow(
    title: title,
    action: action,
    height: height,
    itemCount: children.length,
    itemBuilder: (_, i) => children[i],
  );
}

/// Atalhos fixos (ex.: "Explorar"): os cartões dividem a largura toda,
/// alinhados com o destaque, em vez de ficarem encostados à esquerda.
class HomeGrid extends StatelessWidget {
  const HomeGrid({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Text(
            tr(title),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: const Color(0xffdfe4ee),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: FocusTraversalGroup(
            // Telemóvel: 2 por linha (4 lado a lado ficavam cortados).
            child: MediaQuery.sizeOf(context).width < 600
                ? Column(
                    children: [
                      for (var i = 0; i < children.length; i += 2)
                        Row(
                          children: [
                            Expanded(child: children[i]),
                            Expanded(
                              child: i + 1 < children.length
                                  ? children[i + 1]
                                  : const SizedBox(),
                            ),
                          ],
                        ),
                    ],
                  )
                : Row(
                    children: [
                      for (final child in children) Expanded(child: child),
                    ],
                  ),
          ),
        ),
      ],
    ),
  );
}

/// Relógio do canto (hora local, atualiza a cada 20 s).
class HomeClock extends StatefulWidget {
  const HomeClock({super.key, this.clock});
  final DateTime Function()? clock;
  @override
  State<HomeClock> createState() => _HomeClockState();
}

class _HomeClockState extends State<HomeClock> {
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
    formatLocalTime(widget.clock?.call() ?? DateTime.now()),
    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
  );
}

/// Destaque do topo. Com um canal recente: "Continuar a ver" com o programa
/// que está a dar. Sem histórico: boas-vindas e o primeiro passo.
class HomeHero extends StatelessWidget {
  const HomeHero({
    super.key,
    required this.label,
    required this.title,
    required this.actions,
    this.subtitle,
    this.program,
    this.now,
  });

  final String label, title;
  final String? subtitle;
  final EpgProgram? program;
  final DateTime? now;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = program;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: narrow
          ? const EdgeInsets.fromLTRB(20, 20, 20, 20)
          : const EdgeInsets.fromLTRB(32, 26, 32, 26),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff2a1f55), Color(0xff10172a), Color(0xff0d2a3a)],
        ),
        border: Border.all(color: const Color(0x22ffffff)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(label).toUpperCase(),
            style: const TextStyle(
              color: Color(0xffff9800),
              letterSpacing: 1.4,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr(title),
            maxLines: narrow ? 3 : 2,
            overflow: TextOverflow.ellipsis,
            style: (narrow ? textTheme.headlineMedium : textTheme.displaySmall)
                ?.copyWith(fontWeight: FontWeight.w700, height: 1.1),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(
              subtitle!,
              style: TextStyle(
                fontSize: narrow ? 15 : 17,
                color: const Color(0xffb6bfd3),
              ),
            ),
          ],
          if (p != null) ...[
            const SizedBox(height: 12),
            Text(
              tr('Agora: {0} · {1}–{2}', [
                p.title,
                formatLocalTime(p.start),
                formatLocalTime(p.end),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: LinearProgressIndicator(
                value: p.progress(now ?? DateTime.now()),
                minHeight: 5,
                borderRadius: BorderRadius.circular(3),
                color: const Color(0xffff9800),
                backgroundColor: const Color(0x33ffffff),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Wrap(spacing: 14, runSpacing: 12, children: actions),
        ],
      ),
    );
  }
}
