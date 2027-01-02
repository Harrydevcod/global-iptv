// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'focus_visuals.dart';
import 'tv_navigation.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Destinos do menu principal.
enum HomeNav {
  home('Início', Icons.home_outlined),
  live('TV', Icons.live_tv),
  movies('Filmes', Icons.movie_outlined),
  series('Séries', Icons.video_library_outlined),
  search('Pesquisa', Icons.search),
  downloads('Transferências', Icons.download_outlined),
  local('Conteúdo local', Icons.sd_storage_outlined);

  const HomeNav(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Menu do topo: Início, TV, Filmes, Séries, Pesquisa… sempre com nomes
/// (em ecrãs estreitos a fila desliza).
class HomeNavBar extends StatelessWidget {
  const HomeNavBar({
    super.key,
    required this.onSelect,
    this.selected = HomeNav.home,
  });
  final HomeNav selected;
  final ValueChanged<HomeNav> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in HomeNav.values)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _NavButton(
              item: item,
              selected: item == selected,
              onPressed: () => onSelect(item),
            ),
          ),
      ],
    );
  }
}

class _NavButton extends StatefulWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onPressed,
  });
  final HomeNav item;
  final bool selected;
  final VoidCallback onPressed;
  @override
  State<_NavButton> createState() => _NavButtonState();
}

class _NavButtonState extends State<_NavButton> {
  bool focused = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.selected || focused;
    final color = active ? Colors.white : Brand.muted;
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(widget.item.icon, size: 22, color: color),
        ...[
          const SizedBox(width: 6),
          Text(
            tr(widget.item.label),
            style: TextStyle(
              color: color,
              fontSize: 16,
              fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ],
    );
    return Tooltip(
      message: tr(widget.item.label),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onFocusChange: (value) => setState(() => focused = value),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          decoration: BoxDecoration(
            color: widget.selected
                ? Brand.primary.withAlpha(0x33)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: focused ? tvFocusColor : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              child,
              const SizedBox(height: 3),
              // Sublinhado laranja: onde está agora.
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: widget.selected ? 22 : 0,
                height: 3,
                decoration: BoxDecoration(
                  color: tvAccent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botão redondo do perfil ativo (inicial e cor), abre "Quem está a ver?".
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.name,
    required this.color,
    this.size = 40,
    this.kids = false,
  });
  final String name;
  final Color color;
  final double size;
  final bool kids;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(size * 0.22),
    ),
    alignment: Alignment.center,
    child: kids
        ? Icon(Icons.child_care, size: size * 0.6, color: Colors.white)
        : Text(
            name.trim().isEmpty
                ? '?'
                : name.trim().characters.first.toUpperCase(),
            style: TextStyle(
              fontSize: size * 0.45,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
  );
}
