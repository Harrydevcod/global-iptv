// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'focus_visuals.dart';
import 'tv_navigation.dart';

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
  });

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
    return AnimatedScale(
      scale: focused ? 1.07 : 1,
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
  });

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
