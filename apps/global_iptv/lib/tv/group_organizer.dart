// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/channel_library.dart';
import '../core/xtream.dart';

/// Fixados primeiro (na ordem do cliente), depois os outros na ordem do
/// fornecedor; os ocultos saem da lista.
List<XtreamCategory> arrangeGroups(
  List<XtreamCategory> groups,
  String Function(String categoryId) keyOf,
  ChannelLibrary library,
) {
  final pinned = <(int, XtreamCategory)>[];
  final rest = <XtreamCategory>[];
  for (final g in groups) {
    final key = keyOf(g.id);
    if (library.isGroupHidden(key)) continue;
    final rank = library.groupPinRank(key);
    if (rank >= 0) {
      pinned.add((rank, g));
    } else {
      rest.add(g);
    }
  }
  pinned.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final p in pinned) p.$2, ...rest];
}

/// Ecrã "Organizar grupos": fixar no topo, mudar a ordem e ocultar.
class OrganizeGroupsScreen extends StatefulWidget {
  const OrganizeGroupsScreen({
    super.key,
    required this.groups,
    required this.keyOf,
    required this.library,
  });
  final List<XtreamCategory> groups;
  final String Function(String categoryId) keyOf;
  final ChannelLibrary library;
  @override
  State<OrganizeGroupsScreen> createState() => _OrganizeGroupsScreenState();
}

class _OrganizeGroupsScreenState extends State<OrganizeGroupsScreen> {
  ChannelLibrary get lib => widget.library;

  Future<void> run(Future<void> action) async {
    await action;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pinned = arrangeGroups(
      widget.groups,
      widget.keyOf,
      lib,
    ).where((g) => lib.groupPinRank(widget.keyOf(g.id)) >= 0).toList();
    final others = [
      for (final g in widget.groups)
        if (lib.groupPinRank(widget.keyOf(g.id)) < 0) g,
    ];
    Widget tile(XtreamCategory g, {required bool autofocus}) {
      final key = widget.keyOf(g.id);
      final hidden = lib.isGroupHidden(key);
      final rank = lib.groupPinRank(key);
      return ListTile(
        title: Text(
          g.name,
          style: TextStyle(color: hidden ? Colors.white38 : null),
        ),
        subtitle: hidden ? const Text('Oculto') : null,
        trailing: Wrap(
          children: [
            if (rank >= 0) ...[
              IconButton(
                tooltip: 'Subir',
                onPressed: rank > 0
                    ? () => run(lib.movePinnedGroup(key, -1))
                    : null,
                icon: const Icon(Icons.arrow_upward),
              ),
              IconButton(
                tooltip: 'Descer',
                onPressed: rank < pinned.length - 1
                    ? () => run(lib.movePinnedGroup(key, 1))
                    : null,
                icon: const Icon(Icons.arrow_downward),
              ),
            ],
            IconButton(
              autofocus: autofocus,
              tooltip: rank >= 0 ? 'Deixar de fixar' : 'Fixar no topo',
              onPressed: () => run(lib.setGroupPinned(key, rank < 0)),
              icon: Icon(rank >= 0 ? Icons.push_pin : Icons.push_pin_outlined),
            ),
            IconButton(
              tooltip: hidden ? 'Mostrar' : 'Ocultar',
              onPressed: () => run(lib.setGroupHidden(key, !hidden)),
              icon: Icon(hidden ? Icons.visibility_off : Icons.visibility),
            ),
          ],
        ),
      );
    }

    final all = [...pinned, ...others];
    return Scaffold(
      appBar: AppBar(title: const Text('Organizar grupos')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Fixe os grupos que mais vê no topo e oculte os que não quer '
              'ver. Os ocultos deixam de aparecer na lista de categorias.',
            ),
          ),
          for (var i = 0; i < all.length; i++) tile(all[i], autofocus: i == 0),
        ],
      ),
    );
  }
}
