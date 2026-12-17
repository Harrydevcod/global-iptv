import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/search.dart';
import 'poster_grid.dart';
import '../core/xtream.dart';

/// Pesquisa única: canais, filmes e séries numa só caixa.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.load, required this.onOpen});

  /// Catálogo completo de cada tipo (quem chama guarda em cache).
  final Future<List<XtreamItem>> Function(XtreamKind kind) load;

  /// Abre um resultado; [sameKind] são os resultados desse tipo (para o
  /// leitor trocar de canal entre eles).
  final void Function(
    BuildContext context,
    XtreamItem item,
    List<XtreamItem> sameKind,
  )
  onOpen;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const labels = {
    XtreamKind.live: 'Canais',
    XtreamKind.movie: 'Filmes',
    XtreamKind.series: 'Séries',
  };
  static const icons = {
    XtreamKind.live: Icons.live_tv,
    XtreamKind.movie: Icons.movie_outlined,
    XtreamKind.series: Icons.video_library_outlined,
  };

  final catalogs = <XtreamKind, List<XtreamItem>>{};
  final failed = <XtreamKind>{};
  String query = '';
  Timer? debounce;

  @override
  void initState() {
    super.initState();
    for (final kind in XtreamKind.values) {
      widget
          .load(kind)
          .then((items) {
            if (mounted) setState(() => catalogs[kind] = items);
          })
          .catchError((Object _) {
            if (mounted) setState(() => failed.add(kind));
          });
    }
  }

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  void onChanged(String value) {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => query = value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final searching = normalizeForSearch(query).isNotEmpty;
    final children = <Widget>[];
    var total = 0;
    for (final kind in XtreamKind.values) {
      final items = catalogs[kind];
      if (items == null) {
        if (searching) {
          children.add(
            ListTile(
              dense: true,
              leading: Icon(icons[kind]),
              title: Text(
                failed.contains(kind)
                    ? '${labels[kind]}: indisponível'
                    : '${labels[kind]}: a carregar…',
              ),
            ),
          );
        }
        continue;
      }
      if (!searching) continue;
      final results = searchItems(items, query);
      if (results.isEmpty) continue;
      total += results.length;
      children
        ..add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              '${labels[kind]} (${results.length})',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: Color(0xffff9800),
              ),
            ),
          ),
        )
        ..addAll([
          for (final item in results)
            ListTile(
              leading: ChannelLogo(url: item.cover, fallback: icons[kind]!),
              title: Text(item.name),
              onTap: () => widget.onOpen(context, item, results),
            ),
        ]);
    }
    final everythingLoaded = catalogs.length + failed.length == 3;
    return Scaffold(
      appBar: AppBar(title: const Text('Pesquisar')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            TextField(
              autofocus: true,
              onChanged: onChanged,
              onSubmitted: (value) => setState(() => query = value),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Canal, filme ou série',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: !searching
                  ? const Center(
                      child: Text(
                        'Escreva parte do nome. Os acentos não contam.',
                      ),
                    )
                  : total == 0 && everythingLoaded
                  ? Center(child: Text('Nada encontrado para "$query".'))
                  : ListView(children: children),
            ),
          ],
        ),
      ),
    );
  }
}
