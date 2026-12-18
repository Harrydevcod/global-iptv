// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/channel_library.dart';
import '../core/parental.dart';
import '../core/xtream.dart';
import 'pin_dialog.dart';
import '../l10n/strings.dart';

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
    this.parental,
  });
  final ParentalControl? parental;
  final List<XtreamCategory> groups;
  final String Function(String categoryId) keyOf;
  final ChannelLibrary library;
  @override
  State<OrganizeGroupsScreen> createState() => _OrganizeGroupsScreenState();
}

class _OrganizeGroupsScreenState extends State<OrganizeGroupsScreen> {
  ChannelLibrary get lib => widget.library;
  ParentalControl get parental => widget.parental ?? parentalControl;

  @override
  void initState() {
    super.initState();
    run(parental.load());
  }

  void say(String text) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(tr(text))));

  /// Pede o PIN atual, se já houver um e a sessão não estiver desbloqueada.
  Future<bool> confirmPin() async {
    if (!parental.hasPin || parental.sessionUnlocked) return true;
    final pin = await askPin(context);
    if (pin == null) return false;
    if (parental.unlock(pin)) return true;
    say('PIN errado.');
    return false;
  }

  Future<void> definePin() async {
    if (!await confirmPin() || !mounted) return;
    final first = await askPin(context, title: tr('Novo PIN (4 algarismos)'));
    if (first == null || !mounted) return;
    final again = await askPin(context, title: tr('Repita o novo PIN'));
    if (again == null) return;
    if (again != first) {
      return say(tr('Os PIN não coincidem. Tente outra vez.'));
    }
    await run(parental.setPin(first));
    say(tr('PIN guardado. Os grupos bloqueados passam a pedir o PIN.'));
  }

  Future<void> disable() async {
    if (!await confirmPin()) return;
    await run(parental.removePin());
    say('Controlo parental desligado.');
  }

  Future<void> toggleLock(XtreamCategory g, bool locked) async {
    if (!locked && !await confirmPin()) return;
    await run(parental.setLocked(widget.keyOf(g.id), g.name, locked));
  }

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
      final locked = parental.isLocked(key, g.name);
      return ListTile(
        leading: locked ? const Icon(Icons.lock, size: 20) : null,
        title: Text(
          g.name,
          style: TextStyle(color: hidden ? Colors.white38 : null),
        ),
        subtitle: hidden ? Text(tr('Oculto')) : null,
        trailing: Wrap(
          children: [
            if (rank >= 0) ...[
              IconButton(
                tooltip: tr('Subir'),
                onPressed: rank > 0
                    ? () => run(lib.movePinnedGroup(key, -1))
                    : null,
                icon: const Icon(Icons.arrow_upward),
              ),
              IconButton(
                tooltip: tr('Descer'),
                onPressed: rank < pinned.length - 1
                    ? () => run(lib.movePinnedGroup(key, 1))
                    : null,
                icon: const Icon(Icons.arrow_downward),
              ),
            ],
            IconButton(
              autofocus: autofocus,
              tooltip: rank >= 0 ? 'Deixar de fixar' : tr('Fixar no topo'),
              onPressed: () => run(lib.setGroupPinned(key, rank < 0)),
              icon: Icon(rank >= 0 ? Icons.push_pin : Icons.push_pin_outlined),
            ),
            IconButton(
              tooltip: hidden ? 'Mostrar' : 'Ocultar',
              onPressed: () => run(lib.setGroupHidden(key, !hidden)),
              icon: Icon(hidden ? Icons.visibility_off : Icons.visibility),
            ),
            if (parental.hasPin)
              IconButton(
                tooltip: locked ? 'Desbloquear' : tr('Bloquear com PIN'),
                onPressed: () => toggleLock(g, !locked),
                icon: Icon(locked ? Icons.lock : Icons.lock_open),
              ),
          ],
        ),
      );
    }

    final all = [...pinned, ...others];
    return Scaffold(
      appBar: AppBar(title: Text(tr('Organizar grupos'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              tr(
                'Fixe os grupos que mais vê no topo e oculte os que não quer ver. Os ocultos deixam de aparecer na lista de categorias.',
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    parental.hasPin
                        ? tr(
                            'Controlo parental ativo: grupos com cadeado pedem o PIN (os grupos para adultos ficam bloqueados).',
                          )
                        : 'Controlo parental desligado.',
                  ),
                  OutlinedButton(
                    onPressed: definePin,
                    child: Text(parental.hasPin ? 'Mudar PIN' : 'Definir PIN'),
                  ),
                  if (parental.hasPin)
                    OutlinedButton(
                      onPressed: disable,
                      child: Text(tr('Desligar')),
                    ),
                ],
              ),
            ),
          ),
          for (var i = 0; i < all.length; i++) tile(all[i], autofocus: i == 0),
        ],
      ),
    );
  }
}
