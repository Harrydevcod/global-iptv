import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/downloads.dart';
import '../core/m3u.dart';
import 'download_button.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Abre o leitor com [entries] a começar em [index] (episódios seguidos).
typedef PlayDownloads =
    void Function(BuildContext context, List<PlaylistEntry> entries, int index);

/// Transferências e gravações: ver sem internet, pausar, retomar, apagar.
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key, required this.onPlay, this.manager});
  final PlayDownloads onPlay;
  final DownloadManager? manager;

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  DownloadManager get m => widget.manager ?? downloads;
  String? folder;

  @override
  void initState() {
    super.initState();
    unawaited(
      m.load().then((_) async {
        try {
          final dir = await m.directory();
          if (mounted) setState(() => folder = dir.path);
        } catch (_) {}
      }),
    );
  }

  /// Entrada para o leitor: filmes/episódios com o URL original (o leitor
  /// usa o ficheiro e o "Continuar a ver" continua a funcionar); gravações
  /// pelo ficheiro.
  PlaylistEntry? playable(DownloadItem item) {
    if (item.state != DownloadState.done) return null;
    if (!item.isRecording) {
      return m.localPathFor(item.entry) == null ? null : item.entry;
    }
    final path = m.pathOf(item);
    if (path == null) return null;
    return File(path).existsSync()
        ? PlaylistEntry(title: item.title, url: Uri.file(path))
        : null;
  }

  Future<void> confirmRemove(DownloadItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Apagar "{0}"?', [item.title])),
        content: Text(
          item.state == DownloadState.done
              ? tr('O ficheiro é apagado deste aparelho.')
              : item.isRecording && item.state == DownloadState.queued
              ? tr('A gravação agendada é cancelada.')
              : tr(
                  'A transferência é cancelada e a parte já descarregada é apagada.',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Apagar')),
          ),
        ],
      ),
    );
    if (ok == true) await m.remove(item.key);
  }

  String when(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }

  Widget row(DownloadItem item, List<DownloadItem> group) {
    final entry = playable(item);
    final size = item.received > 0 ? '   ${formatBytes(item.received)}' : '';
    final schedule = item.isRecording
        ? '${when(item.start!)}–${when(item.end!).split(' ').last}   '
        : '';
    final failed = item.state == DownloadState.failed;
    return ListTile(
      key: ValueKey('transferencia-${item.key}'),
      leading: SizedBox(
        width: 72,
        height: 48,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: item.cover.isEmpty
              ? ColoredBox(
                  color: Brand.surfaceFocus,
                  child: Icon(
                    item.isRecording ? Icons.fiber_manual_record : Icons.movie,
                    color: item.isRecording ? Colors.redAccent : null,
                  ),
                )
              : Image.network(
                  item.cover,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      ColoredBox(color: Brand.surfaceFocus),
                ),
        ),
      ),
      title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$schedule${downloadStatus(item)}$size',
            style: TextStyle(color: failed ? Colors.redAccent : null),
          ),
          if (item.state == DownloadState.running ||
              item.state == DownloadState.paused)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: LinearProgressIndicator(value: item.fraction),
            ),
        ],
      ),
      onTap: entry == null
          ? null
          : () {
              final list = [for (final g in group) ?playable(g)];
              widget.onPlay(
                context,
                list,
                list.indexWhere((e) => e.url == entry.url),
              );
            },
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (entry != null)
            const Icon(Icons.play_arrow)
          else if (item.state == DownloadState.running)
            IconButton(
              tooltip: item.isRecording ? 'Parar a gravação' : 'Pausar',
              onPressed: () => item.isRecording
                  ? m.stopRecording(item.key)
                  : m.pause(item.key),
              icon: Icon(item.isRecording ? Icons.stop : Icons.pause),
            )
          else if (item.state == DownloadState.paused || failed)
            IconButton(
              tooltip: tr('Retomar'),
              onPressed: () => m.resume(item.key),
              icon: const Icon(Icons.refresh),
            ),
          if (item.state == DownloadState.done)
            IconButton(
              tooltip: tr('Apagar'),
              onPressed: () => confirmRemove(item),
              icon: const Icon(Icons.delete_outline),
            )
          else
            IconButton(
              key: ValueKey('cancelar-${item.key}'),
              tooltip: tr('Cancelar transferência'),
              onPressed: () => confirmCancelDownload(context, item, m),
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Transferências e gravações'))),
    body: ListenableBuilder(
      listenable: m,
      builder: (context, _) {
        final items = m.items;
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                tr(
                  'Ainda não há nada aqui.\n\nEm filmes e episódios, toque em "Descarregar" para ver sem internet. No leitor de TV ou no guia, use "Gravar".',
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final recordings = [
          for (final i in items)
            if (i.isRecording) i,
        ]..sort((a, b) => b.start!.compareTo(a.start!));
        final movies = [
          for (final i in items)
            if (!i.isRecording && i.series == null) i,
        ];
        final series = <String, List<DownloadItem>>{};
        for (final i in items) {
          if (!i.isRecording && i.series != null) {
            (series[i.series!] ??= []).add(i);
          }
        }
        Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(
            tr(text),
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
        );
        return ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                tr('{0} neste aparelho{1}{2}', [
                  formatBytes(m.usedBytes),
                  folder == null ? '' : '   $folder',
                  m.suspended
                      ? tr(
                          '\nEm pausa enquanto vê outro título (a conta só permite 1 ligação).',
                        )
                      : '',
                ]),
                style: TextStyle(color: Brand.muted),
              ),
            ),
            if (recordings.isNotEmpty) ...[
              header('Gravações'),
              for (final i in recordings) row(i, [i]),
            ],
            if (movies.isNotEmpty) ...[
              header('Filmes'),
              for (final i in movies) row(i, [i]),
            ],
            for (final s in series.entries) ...[
              header(s.key),
              for (final i in s.value) row(i, s.value),
            ],
          ],
        );
      },
    ),
  );
}
