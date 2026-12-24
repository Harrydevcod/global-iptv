import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/category_info.dart';
import '../core/m3u.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Lista de filmes de onde se abriu um filme: o leitor recebe-a para a
/// "lista rápida" (OK duplo / clique direito duplo). Fica guardada só até o
/// leitor a ler.
class SwitchList {
  const SwitchList({required this.title, this.entries = const [], this.load});
  final String title;
  final List<PlaylistEntry> entries;

  /// Sem lista à mão: carrega-a quando a lista rápida abrir.
  final Future<List<PlaylistEntry>> Function()? load;
}

SwitchList? _pendingSwitchList;

/// Ecrã de filmes: guarda a lista antes de abrir o leitor.
void offerSwitchList(SwitchList list) => _pendingSwitchList = list;

/// Leitor: fica com a lista se o filme aberto estiver nela.
SwitchList? takeSwitchList(Uri url) {
  final list = _pendingSwitchList;
  _pendingSwitchList = null;
  if (list == null) return null;
  if (list.entries.isEmpty) return list.load == null ? null : list;
  if (!list.entries.any((e) => e.url == url)) return null;
  return list;
}

/// Até [max] itens à volta de [index] (listas de filmes podem ter milhares).
(List<T>, int) windowAround<T>(List<T> items, int index, {int max = 400}) {
  if (items.length <= max) return (items, index);
  var start = index - max ~/ 2;
  if (start < 0) start = 0;
  if (start + max > items.length) start = items.length - max;
  return (items.sublist(start, start + max), index - start);
}

/// Duas pressões seguidas (OK do comando, clique direito do rato) dentro
/// de [window].
class DoublePress {
  DoublePress({this.window = const Duration(milliseconds: 450)});
  final Duration window;
  DateTime? _last;

  /// true na 2.ª pressão rápida.
  bool press([DateTime? now]) {
    final at = now ?? DateTime.now();
    final last = _last;
    if (last != null && at.difference(last) <= window) {
      _last = null;
      return true;
    }
    _last = at;
    return false;
  }
}

/// Uma categoria da conta (canais ou filmes) na lista rápida.
class SwitchGroup {
  const SwitchGroup({required this.id, required this.name});
  final String id;

  /// Nome como vem do fornecedor ("PT | DESPORTO").
  final String name;

  String get country => countryForCategory(name);
  String get label {
    final clean = cleanCategoryName(name);
    return clean.isEmpty ? name : clean;
  }
}

/// Todas as categorias da conta, por país, para a lista rápida navegar
/// país → categoria → canal/filme sem sair do ecrã inteiro.
class SwitchCatalog {
  const SwitchCatalog({
    required this.groups,
    required this.currentGroupId,
    required this.load,
  });
  final List<SwitchGroup> groups;
  final String currentGroupId;
  final Future<List<PlaylistEntry>> Function(String groupId) load;

  SwitchGroup? get currentGroup {
    for (final g in groups) {
      if (g.id == currentGroupId) return g;
    }
    return null;
  }

  /// Países com categorias, na ordem da app (o do utilizador primeiro).
  List<String> get countries {
    final set = {for (final g in groups) g.country}.toList();
    set.sort(compareCountries);
    return set;
  }

  List<SwitchGroup> groupsOf(String country) => [
    for (final g in groups)
      if (g.country == country) g,
  ];
}

SwitchCatalog? _pendingCatalog;
DateTime _catalogAt = DateTime(2000);
void offerSwitchCatalog(SwitchCatalog catalog) {
  _pendingCatalog = catalog;
  _catalogAt = DateTime.now();
}

/// O leitor que abriu logo a seguir fica com as categorias (uma oferta
/// antiga não passa para outro leitor, ex.: um ficheiro do disco).
SwitchCatalog? takeSwitchCatalog() {
  final c = _pendingCatalog;
  _pendingCatalog = null;
  if (DateTime.now().difference(_catalogAt) > const Duration(seconds: 10)) {
    return null;
  }
  return c;
}

enum _Level { groups, items }

/// Lista por cima do vídeo, à esquerda: canais, filmes ou episódios. Com
/// [catalog], seta esquerda sobe para as categorias do país e depois para
/// os países ("Portugal – Desporto"). O vídeo continua a tocar; escolher
/// um item troca para ele; Voltar/Esc/seta direita fecham.
class QuickSwitchPanel extends StatefulWidget {
  const QuickSwitchPanel({
    super.key,
    required this.title,
    required this.entries,
    required this.current,
    required this.onPick,
    required this.onClose,
    this.catalog,
  });

  final String title;
  final List<PlaylistEntry> entries;
  final int current;

  /// Item escolhido: a lista de onde veio e a posição nela.
  final void Function(List<PlaylistEntry> list, int index) onPick;
  final VoidCallback onClose;
  final SwitchCatalog? catalog;

  static const itemHeight = 56.0;

  @override
  State<QuickSwitchPanel> createState() => _QuickSwitchPanelState();
}

class _QuickSwitchPanelState extends State<QuickSwitchPanel> {
  _Level level = _Level.items;
  late SwitchGroup? group = widget.catalog?.currentGroup;
  late List<PlaylistEntry> items = widget.entries;
  bool loading = false;
  final cache = <String, List<PlaylistEntry>>{};
  int epoch = 0;

  /// Posição com foco quando se volta a um nível.
  int focusAt(int length, int at) => at < 0 || at >= length ? 0 : at;

  void up() {
    final catalog = widget.catalog;
    if (catalog == null) return;
    setState(() {
      epoch++;
      if (level == _Level.items) level = _Level.groups;
    });
  }

  /// Voltar/direita: das categorias regressa aos canais; dos canais fecha.
  void back() {
    if (level == _Level.groups) {
      setState(() {
        level = _Level.items;
        epoch++;
      });
    } else {
      widget.onClose();
    }
  }

  Future<void> openGroup(SwitchGroup g) async {
    final catalog = widget.catalog!;
    setState(() {
      group = g;
      loading = true;
    });
    try {
      final list = cache[g.id] ??= g.id == catalog.currentGroupId
          ? widget.entries
          : await catalog.load(g.id);
      if (!mounted) return;
      setState(() {
        items = list;
        level = _Level.items;
        loading = false;
        epoch++;
      });
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  String get heading {
    switch (level) {
      case _Level.groups:
        return tr('Países e categorias');
      case _Level.items:
        final g = group;
        if (widget.catalog == null || g == null) return widget.title;
        return '${g.country} – ${g.label}';
    }
  }

  Widget tile({
    required String key,
    required String text,
    required bool selected,
    required bool autofocus,
    required VoidCallback onTap,
    Widget? leading,
    bool more = false,
  }) => ListTile(
    key: ValueKey(key),
    autofocus: autofocus,
    selected: selected,
    selectedColor: Brand.accent,
    focusColor: Brand.accent.withValues(alpha: 0.22),
    leading: leading,
    title: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
    trailing: more ? const Icon(Icons.chevron_right) : null,
    onTap: onTap,
  );

  Widget list() {
    final catalog = widget.catalog;
    switch (level) {
      case _Level.groups:
        // "Lista atual" e depois, por país, um título e as suas categorias.
        final rows = <(String?, SwitchGroup?)>[(null, null)];
        for (final c in catalog!.countries) {
          rows.add((c, null));
          for (final g in catalog.groupsOf(c)) {
            rows.add((null, g));
          }
        }
        var at = rows.indexWhere((r) => r.$2?.id == group?.id);
        if (at < 0) at = 0;
        return _Scrolled(
          key: ValueKey('grupos-$epoch'),
          count: rows.length,
          start: at,
          builder: (i) {
            final (header, g) = rows[i];
            if (header != null) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 16, 4),
                child: Text(
                  header,
                  style: TextStyle(
                    color: Brand.dim,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
            }
            if (g == null) {
              return tile(
                key: 'lista-atual',
                text: tr('Lista atual'),
                selected: false,
                autofocus: i == at,
                leading: const Icon(Icons.playlist_play),
                onTap: () => setState(() {
                  group = catalog.currentGroup;
                  items = widget.entries;
                  level = _Level.items;
                  epoch++;
                }),
              );
            }
            final groupIndex = catalog.groups.indexOf(g);
            return tile(
              key: 'lista-grupo-$groupIndex',
              text: g.label,
              selected: g.id == catalog.currentGroupId,
              autofocus: i == at,
              more: true,
              onTap: () => unawaited(openGroup(g)),
            );
          },
        );
      case _Level.items:
        final playingHere =
            catalog == null || group?.id == catalog.currentGroupId;
        final at = playingHere ? widget.current : 0;
        return _Scrolled(
          key: ValueKey('itens-$epoch'),
          count: items.length,
          start: at,
          builder: (i) {
            final playing = playingHere && i == widget.current;
            return tile(
              key: 'lista-rapida-$i',
              text: items[i].title,
              selected: playing,
              autofocus: i == at,
              leading: SizedBox(
                width: 34,
                child: playing
                    ? const Icon(Icons.play_arrow)
                    : Text(
                        '${i + 1}',
                        textAlign: TextAlign.right,
                        style: TextStyle(color: Brand.dim),
                      ),
              ),
              onTap: () => playing ? widget.onClose() : widget.onPick(items, i),
            );
          },
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final canGoUp = widget.catalog != null && level == _Level.items;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): back,
        const SingleActivator(LogicalKeyboardKey.goBack): back,
        const SingleActivator(LogicalKeyboardKey.browserBack): back,
        const SingleActivator(LogicalKeyboardKey.arrowRight): back,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): up,
      },
      child: Align(
        alignment: Alignment.centerLeft,
        child: Material(
          key: const ValueKey('lista-rapida'),
          color: const Color(0xE6101724),
          child: SizedBox(
            width: (width * 0.34).clamp(280.0, 460.0),
            height: double.infinity,
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                    child: Row(
                      children: [
                        if (canGoUp)
                          IconButton(
                            key: const ValueKey('lista-rapida-subir'),
                            tooltip: tr('Categorias'),
                            onPressed: up,
                            icon: const Icon(Icons.chevron_left),
                          )
                        else
                          const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            heading,
                            key: const ValueKey('lista-rapida-titulo'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('lista-rapida-fechar'),
                          tooltip: tr('Fechar'),
                          onPressed: widget.onClose,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  if (widget.catalog != null && level == _Level.items)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                      child: Text(
                        tr('Seta esquerda: países e categorias'),
                        style: TextStyle(color: Brand.dim, fontSize: 13),
                      ),
                    ),
                  Expanded(
                    child: loading
                        ? const Center(child: CircularProgressIndicator())
                        : FocusTraversalGroup(child: list()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Scrolled extends StatefulWidget {
  const _Scrolled({
    super.key,
    required this.count,
    required this.start,
    required this.builder,
  });
  final int count, start;
  final Widget Function(int index) builder;

  @override
  State<_Scrolled> createState() => _ScrolledState();
}

class _ScrolledState extends State<_Scrolled> {
  late final scroll = ScrollController(
    initialScrollOffset:
        (widget.start - 3).clamp(0, 1 << 30) * QuickSwitchPanel.itemHeight,
  );

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView.builder(
    controller: scroll,
    itemExtent: QuickSwitchPanel.itemHeight,
    itemCount: widget.count,
    itemBuilder: (_, i) => widget.builder(i),
  );
}
