import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/search.dart';
import 'poster_grid.dart';
import '../core/xtream.dart';
import '../l10n/strings.dart';
import 'brand.dart';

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

  /// 1.º resultado: OK/Enter no teclado do ecrã salta para ele.
  final firstResult = FocusNode(debugLabel: 'primeiro-resultado');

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
    firstResult.dispose();
    super.dispose();
  }

  void onChanged(String value) {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => query = value);
    });
  }

  void submit(String value) {
    debounce?.cancel();
    setState(() => query = value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && firstResult.context != null) firstResult.requestFocus();
    });
  }

  /// "Canais ✓ · Filmes a carregar…" enquanto falta algum catálogo.
  String? loadingStatus() {
    if (catalogs.length + failed.length == 3) return null;
    return [
      for (final kind in XtreamKind.values)
        catalogs.containsKey(kind)
            ? '${tr(labels[kind]!)} ✓'
            : failed.contains(kind)
            ? tr('{0} indisponível', [tr(labels[kind]!)])
            : tr('{0} a carregar…', [tr(labels[kind]!)]),
    ].join('   ');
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
                    ? tr('{0}: indisponível', [tr(labels[kind]!)])
                    : tr('{0}: a carregar…', [tr(labels[kind]!)]),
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
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Brand.accent,
              ),
            ),
          ),
        )
        ..addAll([
          for (final (i, item) in results.indexed)
            ListTile(
              focusNode: total == results.length && i == 0 ? firstResult : null,
              leading: ChannelLogo(url: item.cover, fallback: icons[kind]!),
              title: Text(item.name),
              onTap: () => widget.onOpen(context, item, results),
            ),
        ]);
    }
    final everythingLoaded = catalogs.length + failed.length == 3;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Pesquisar'))),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            TextField(
              autofocus: true,
              onChanged: onChanged,
              onSubmitted: submit,
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: tr('Canal, filme ou série'),
                border: OutlineInputBorder(),
              ),
            ),
            if (loadingStatus() case final status?)
              Padding(
                key: const ValueKey('pesquisa-a-carregar'),
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    const SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(status)),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: !searching
                  ? Center(
                      child: Text(
                        tr(
                          'Escreva parte do nome. Os acentos não contam.\nCom o comando: OK no teclado salta para os resultados.',
                        ),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : total == 0 && everythingLoaded
                  ? Center(
                      child: Text(tr('Nada encontrado para "{0}".', [query])),
                    )
                  : ListView(children: children),
            ),
          ],
        ),
      ),
    );
  }
}
