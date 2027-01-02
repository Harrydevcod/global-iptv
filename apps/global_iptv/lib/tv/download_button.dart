// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/downloads.dart';
import '../l10n/strings.dart';

/// Texto curto do estado de uma transferência.
String downloadStatus(DownloadItem item) {
  final pct = item.fraction == null
      ? ''
      : ' ${(item.fraction! * 100).round()}%';
  return switch (item.state) {
    DownloadState.queued =>
      item.isRecording ? 'Gravação agendada' : tr('Na fila'),
    DownloadState.running =>
      item.isRecording ? 'A gravar$pct' : 'A descarregar$pct',
    DownloadState.paused => 'Em pausa$pct',
    DownloadState.done => item.isRecording ? 'Gravado' : 'Descarregado',
    DownloadState.failed => item.error ?? 'Falhou',
  };
}

IconData downloadIcon(DownloadState? state) => switch (state) {
  null => Icons.download_outlined,
  DownloadState.queued => Icons.schedule,
  DownloadState.running => Icons.downloading,
  DownloadState.paused => Icons.pause_circle_outline,
  DownloadState.done => Icons.download_done,
  DownloadState.failed => Icons.error_outline,
};

/// Pergunta e cancela uma transferência (apaga a parte já descarregada).
/// Devolve true se cancelou.
Future<bool> confirmCancelDownload(
  BuildContext context,
  DownloadItem item,
  DownloadManager m,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('cancelar-transferencia'),
      title: Text(tr('Cancelar a transferência de "{0}"?', [item.title])),
      content: Text(
        item.isRecording && item.state == DownloadState.queued
            ? tr('A gravação agendada é cancelada.')
            : tr('A parte já descarregada é apagada deste aparelho.'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Continuar a descarregar')),
        ),
        FilledButton(
          key: const ValueKey('confirmar-cancelar-transferencia'),
          autofocus: true,
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr('Cancelar transferência')),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  await m.remove(item.key);
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(tr('Transferência de "{0}" cancelada.', [item.title])),
      ),
    );
  }
  return true;
}

/// Botão "Descarregar" do filme/episódio: mostra o estado e o progresso;
/// a descarregar, um toque põe em pausa; em pausa ou falhado, retoma.
class DownloadButton extends StatelessWidget {
  const DownloadButton({
    super.key,
    required this.request,
    this.manager,
    this.compact = false,
  });
  final DownloadRequest request;
  final DownloadManager? manager;

  /// Só o ícone (listas de episódios).
  final bool compact;

  DownloadManager get _m => manager ?? downloads;

  Future<void> _tap(BuildContext context, DownloadItem? item) async {
    final m = _m;
    if (item == null) {
      await m.add([request]);
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              tr('"{0}" adicionado às Transferências.', [request.entry.title]),
            ),
          ),
        );
      }
      return;
    }
    switch (item.state) {
      case DownloadState.running:
      case DownloadState.queued:
        await m.pause(item.key);
      case DownloadState.paused:
      case DownloadState.failed:
        await m.resume(item.key);
      case DownloadState.done:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _m,
    builder: (context, _) {
      final item = _m.itemFor(request.entry);
      final label = item == null ? 'Descarregar' : downloadStatus(item);
      final icon = item?.state == DownloadState.running
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                value: item!.fraction,
              ),
            )
          : Icon(downloadIcon(item?.state));
      // A descarregar, em pausa, na fila ou falhada: há sempre Cancelar.
      final active = item != null && item.state != DownloadState.done
          ? item
          : null;
      final cancel = active != null
          ? IconButton(
              key: ValueKey('cancelar-${request.entry.title}'),
              tooltip: tr('Cancelar transferência'),
              onPressed: () => confirmCancelDownload(context, active, _m),
              icon: const Icon(Icons.close),
            )
          : null;
      if (compact) {
        final main = IconButton(
          key: ValueKey('descarregar-${request.entry.title}'),
          tooltip: label,
          onPressed: () => _tap(context, item),
          icon: icon,
        );
        return cancel == null
            ? main
            : Row(mainAxisSize: MainAxisSize.min, children: [main, cancel]);
      }
      final main = OutlinedButton.icon(
        key: const ValueKey('detalhes-descarregar'),
        onPressed: () => _tap(context, item),
        icon: icon,
        label: Text(tr(label)),
      );
      return cancel == null
          ? main
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                main,
                const SizedBox(width: 4),
                OutlinedButton.icon(
                  key: const ValueKey('detalhes-cancelar-descarga'),
                  onPressed: () => confirmCancelDownload(context, active!, _m),
                  icon: const Icon(Icons.close),
                  label: Text(tr('Cancelar')),
                ),
              ],
            );
    },
  );
}
