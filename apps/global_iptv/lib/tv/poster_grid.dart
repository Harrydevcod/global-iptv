import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'focus_visuals.dart';
import 'tv_navigation.dart';
import '../l10n/strings.dart';

/// Só se carregam capas HTTP/HTTPS (os painéis às vezes mandam lixo).
Uri? posterUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || !['http', 'https'].contains(uri.scheme)) return null;
  if (uri.host.isEmpty) return null;
  return uri;
}

/// Iniciais para a capa de reserva ("Casa de Papel" → "CP").
String posterInitials(String title) {
  final words = title
      .replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), ' ')
      .split(' ')
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '?';
  return words.take(2).map((w) => w.characters.first.toUpperCase()).join();
}

/// Ações rápidas de um filme/série: aparecem ao passar o rato ou com o
/// foco do comando; "segurar OK", clique direito ou a tecla Menu abrem a
/// lista completa.
class PosterActions {
  const PosterActions({
    required this.onPlay,
    required this.onDetails,
    this.onTrailer,
    this.onToggleList,
    this.inList = false,
    this.playLabel = 'Ver',
  });
  final VoidCallback onPlay, onDetails;
  final VoidCallback? onTrailer, onToggleList;
  final bool inList;
  final String playLabel;
}

/// Lista de ações (comando, toque longo, clique direito).
Future<void> showPosterActions(
  BuildContext context,
  String title,
  PosterActions actions,
) => showDialog<void>(
  context: context,
  builder: (dialogContext) {
    void run(VoidCallback action) {
      Navigator.pop(dialogContext);
      action();
    }

    return SimpleDialog(
      title: Text(tr(title), maxLines: 2, overflow: TextOverflow.ellipsis),
      children: [
        ListTile(
          key: const ValueKey('acao-ver'),
          autofocus: true,
          leading: const Icon(Icons.play_arrow),
          title: Text(tr(actions.playLabel)),
          onTap: () => run(actions.onPlay),
        ),
        if (actions.onToggleList != null)
          ListTile(
            key: const ValueKey('acao-lista'),
            leading: Icon(actions.inList ? Icons.check : Icons.add),
            title: Text(
              actions.inList
                  ? tr('Tirar da minha lista')
                  : tr('Pôr na minha lista'),
            ),
            onTap: () => run(actions.onToggleList!),
          ),
        if (actions.onTrailer != null)
          ListTile(
            key: const ValueKey('acao-trailer'),
            leading: const Icon(Icons.smart_display_outlined),
            title: Text(tr('Trailer')),
            onTap: () => run(actions.onTrailer!),
          ),
        ListTile(
          key: const ValueKey('acao-info'),
          leading: const Icon(Icons.info_outline),
          title: Text(tr('Mais informações')),
          onTap: () => run(actions.onDetails),
        ),
      ],
    );
  },
);

/// Capa focável de um filme ou série (proporção de cartaz, 2:3).
class PosterCard extends StatefulWidget {
  const PosterCard({
    super.key,
    required this.title,
    required this.image,
    required this.onTap,
    this.rating = '',
    this.autofocus = false,
    this.selected = false,
    this.actions,
  });

  /// Ações rápidas (rato por cima / foco do comando).
  final PosterActions? actions;

  final String title;
  final String image;
  final String rating;
  final VoidCallback onTap;
  final bool autofocus;

  /// Em pré-visualização ao lado (borda laranja mesmo sem foco).
  final bool selected;

  @override
  State<PosterCard> createState() => _PosterCardState();
}

class _PosterCardState extends State<PosterCard> {
  bool focused = false;
  bool hovered = false;

  void openMenu() {
    final actions = widget.actions;
    if (actions != null) {
      unawaited(showPosterActions(context, widget.title, actions));
    }
  }

  Widget quickButton(
    String key,
    IconData icon,
    String tooltip,
    VoidCallback onPressed, {
    bool primary = false,
  }) => Tooltip(
    message: tooltip,
    child: Material(
      color: primary ? Colors.white : const Color(0xcc151b2d),
      shape: CircleBorder(
        side: BorderSide(
          color: primary ? Colors.white : const Color(0xaaffffff),
        ),
      ),
      child: InkWell(
        key: ValueKey(key),
        customBorder: const CircleBorder(),
        canRequestFocus: false,
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(
            icon,
            size: 18,
            color: primary ? const Color(0xff0b1020) : Colors.white,
          ),
        ),
      ),
    ),
  );

  /// Barra de ações por cima da capa (rato ou foco).
  Widget quickBar(PosterActions a) => Positioned(
    left: 0,
    right: 0,
    bottom: 0,
    child: Container(
      key: const ValueKey('acoes-rapidas'),
      padding: const EdgeInsets.fromLTRB(6, 18, 6, 6),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x000b1020), Color(0xee0b1020)],
        ),
      ),
      // Só rato e toque: com o comando, OK abre e "segurar OK" dá a lista.
      child: ExcludeFocus(
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            quickButton(
              'rapido-ver',
              Icons.play_arrow,
              a.playLabel,
              a.onPlay,
              primary: true,
            ),
            if (a.onToggleList != null)
              quickButton(
                'rapido-lista',
                a.inList ? Icons.check : Icons.add,
                a.inList ? 'Tirar da minha lista' : tr('Pôr na minha lista'),
                a.onToggleList!,
              ),
            if (a.onTrailer != null)
              quickButton(
                'rapido-trailer',
                Icons.smart_display_outlined,
                'Trailer',
                a.onTrailer!,
              ),
            quickButton(
              'rapido-info',
              Icons.info_outline,
              tr('Mais informações'),
              a.onDetails,
            ),
          ],
        ),
      ),
    ),
  );

  Widget fallback() => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff2a1f55), Color(0xff0d2a3a)],
      ),
    ),
    alignment: Alignment.center,
    child: Text(
      posterInitials(widget.title),
      style: const TextStyle(
        fontSize: 34,
        fontWeight: FontWeight.w800,
        color: Color(0x99ffffff),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final url = posterUrl(widget.image);
    final rating = double.tryParse(widget.rating.replaceAll(',', '.'));
    final actions = widget.actions;
    final active = focused || hovered;
    final card = AnimatedScale(
      scale: active ? 1.07 : 1,
      duration: const Duration(milliseconds: 120),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: focused ? tvFocusGlow : null,
        ),
        child: Material(
          color: const Color(0xff151b2d),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: focused
                  ? tvFocusColor
                  : widget.selected
                  ? const Color(0xffff8a3d)
                  : const Color(0x22ffffff),
              width: focused || widget.selected ? 3 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            autofocus: widget.autofocus,
            onFocusChange: (value) => setState(() => focused = value),
            onTap: widget.onTap,
            onLongPress: actions == null ? null : openMenu,
            onSecondaryTap: actions == null ? null : openMenu,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (url == null)
                        fallback()
                      else
                        Image.network(
                          url.toString(),
                          fit: BoxFit.cover,
                          // Limita a memória nas boxes de TV.
                          cacheWidth: 300,
                          errorBuilder: (_, _, _) => fallback(),
                          loadingBuilder: (context, child, progress) =>
                              progress == null ? child : fallback(),
                        ),
                      if (rating != null && rating > 0)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xdd090e1c),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Text(
                                '★ ${rating.toStringAsFixed(1)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xffffb74d),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (actions != null && active) quickBar(actions),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  child: Text(
                    widget.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: focused ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (actions == null) return card;
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: CallbackShortcuts(
        bindings: {
          // Tecla Menu/Opções do comando e do teclado.
          const SingleActivator(LogicalKeyboardKey.contextMenu): openMenu,
          const SingleActivator(LogicalKeyboardKey.info): actions.onDetails,
          const SingleActivator(LogicalKeyboardKey.mediaPlay): actions.onPlay,
          const SingleActivator(LogicalKeyboardKey.mediaPlayPause):
              actions.onPlay,
        },
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: onKey,
          child: card,
        ),
      ),
    );
  }

  /// OK curto abre; OK seguro (mais de meio segundo) mostra as ações.
  Timer? holdTimer;
  bool holdFired = false;

  static final _okKeys = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.gameButtonA,
  };

  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    if (!_okKeys.contains(event.logicalKey)) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      holdFired = false;
      holdTimer?.cancel();
      holdTimer = Timer(const Duration(milliseconds: 550), () {
        holdFired = true;
        if (mounted) openMenu();
      });
      return KeyEventResult.handled;
    }
    if (event is KeyRepeatEvent) return KeyEventResult.handled;
    if (event is KeyUpEvent) {
      final timer = holdTimer;
      if (timer == null) return KeyEventResult.ignored;
      timer.cancel();
      holdTimer = null;
      if (!holdFired) widget.onTap();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    holdTimer?.cancel();
    super.dispose();
  }
}

/// Mosaico de capas. Cada capa ocupa no máximo [maxWidth] de largura; o
/// número de colunas ajusta-se ao ecrã (TV, PC ou telemóvel).
class PosterGrid extends StatelessWidget {
  const PosterGrid({
    super.key,
    required this.count,
    required this.titleOf,
    required this.imageOf,
    required this.onOpen,
    this.ratingOf,
    this.maxWidth = 170,
    this.selected = -1,
    this.actionsOf,
  });

  /// Ações rápidas de cada capa (rato por cima / foco).
  final PosterActions? Function(int index)? actionsOf;

  /// Índice da capa em pré-visualização (-1: nenhuma).
  final int selected;
  final int count;
  final String Function(int index) titleOf, imageOf;
  final String Function(int index)? ratingOf;
  final void Function(int index) onOpen;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: const EdgeInsets.all(8),
    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: maxWidth,
      // Cartaz 2:3 mais a linha do título.
      childAspectRatio: 0.56,
      mainAxisSpacing: 14,
      crossAxisSpacing: 14,
    ),
    itemCount: count,
    itemBuilder: (context, index) => PosterCard(
      title: titleOf(index),
      image: imageOf(index),
      rating: ratingOf?.call(index) ?? '',
      selected: index == selected,
      actions: actionsOf?.call(index),
      // Ao abrir, o foco entra no mosaico (o escolhido ou o 1.º).
      autofocus: index == (selected >= 0 ? selected : 0),
      onTap: () => onOpen(index),
    ),
  );
}

/// Preferência "mosaico ou lista" para filmes e séries (fica guardada).
class CatalogViewPrefs {
  CatalogViewPrefs({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  static const _key = 'global_iptv_catalog_view_v1';
  final FlutterSecureStorage _storage;
  bool _mosaic = true;
  Future<void>? _loading;

  /// Mosaico de capas por defeito.
  bool get mosaic => _mosaic;

  Future<void> load() => _loading ??= () async {
    try {
      _mosaic = (await _storage.read(key: _key)) != 'list';
    } catch (_) {
      _mosaic = true;
    }
  }();

  Future<void> setMosaic(bool value) async {
    _mosaic = value;
    try {
      await _storage.write(key: _key, value: value ? 'mosaic' : 'list');
    } catch (_) {
      // Sem armazenamento: vale só nesta sessão.
    }
  }
}

final catalogViewPrefs = CatalogViewPrefs();

/// Logótipo de um canal (`stream_icon` do Xtream ou `tvg-logo` do M3U).
/// Sem logótipo, ou se a imagem falhar, mostra [fallback].
class ChannelLogo extends StatelessWidget {
  const ChannelLogo({
    super.key,
    required this.url,
    this.size = 40,
    this.fallback = Icons.live_tv,
  });

  final String url;
  final double size;
  final IconData fallback;

  @override
  Widget build(BuildContext context) {
    final uri = posterUrl(url);
    final icon = Icon(
      fallback,
      size: size * 0.6,
      color: const Color(0xffa77cff),
    );
    return SizedBox(
      width: size,
      height: size,
      child: uri == null
          ? Center(child: icon)
          : ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.network(
                uri.toString(),
                fit: BoxFit.contain,
                cacheWidth: (size * 3).round(),
                errorBuilder: (_, _, _) => Center(child: icon),
              ),
            ),
    );
  }
}
