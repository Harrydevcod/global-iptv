// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

/// Lista por cima do vídeo, à esquerda: canais, filmes ou episódios. O
/// vídeo continua a tocar; escolher um item troca para ele, Voltar/Esc
/// fecha.
class QuickSwitchPanel extends StatefulWidget {
  const QuickSwitchPanel({
    super.key,
    required this.title,
    required this.entries,
    required this.current,
    required this.onPick,
    required this.onClose,
  });

  final String title;
  final List<PlaylistEntry> entries;
  final int current;
  final ValueChanged<int> onPick;
  final VoidCallback onClose;

  static const itemHeight = 56.0;

  @override
  State<QuickSwitchPanel> createState() => _QuickSwitchPanelState();
}

class _QuickSwitchPanelState extends State<QuickSwitchPanel> {
  late final scroll = ScrollController(
    initialScrollOffset:
        (widget.current - 3).clamp(0, 1 << 30) * QuickSwitchPanel.itemHeight,
  );

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        const SingleActivator(LogicalKeyboardKey.goBack): widget.onClose,
        const SingleActivator(LogicalKeyboardKey.browserBack): widget.onClose,
        const SingleActivator(LogicalKeyboardKey.arrowRight): widget.onClose,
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
                    padding: const EdgeInsets.fromLTRB(20, 18, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.title,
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
                  Expanded(
                    child: FocusTraversalGroup(
                      child: ListView.builder(
                        controller: scroll,
                        itemExtent: QuickSwitchPanel.itemHeight,
                        itemCount: widget.entries.length,
                        itemBuilder: (context, i) {
                          final entry = widget.entries[i];
                          final playing = i == widget.current;
                          return ListTile(
                            key: ValueKey('lista-rapida-$i'),
                            autofocus: playing,
                            selected: playing,
                            selectedColor: Brand.accent,
                            focusColor: Brand.accent.withValues(alpha: 0.22),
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
                            title: Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () =>
                                playing ? widget.onClose() : widget.onPick(i),
                          );
                        },
                      ),
                    ),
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
