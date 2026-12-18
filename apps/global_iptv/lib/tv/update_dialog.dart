// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_update.dart';
import '../l10n/strings.dart';

/// Diálogo "Nova versão": notas, descarregar com progresso e instalar.
Future<void> showUpdateDialog(
  BuildContext context,
  AppRelease release, {
  AppUpdater? updater,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      UpdateDialog(release: release, updater: updater ?? appUpdater),
);

/// "Procurar atualizações" em Definições: procura e diz o resultado.
Future<void> checkForUpdatesNow(
  BuildContext context,
  String currentVersion, {
  AppUpdater? updater,
}) async {
  final u = updater ?? appUpdater;
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.showSnackBar(
    SnackBar(content: Text(tr('A procurar atualizações…'))),
  );
  final release = await u.check(currentVersion);
  if (!context.mounted) return;
  messenger?.hideCurrentSnackBar();
  if (release == null) {
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          tr('Já tem a versão mais recente ({0}).', [currentVersion]),
        ),
      ),
    );
    return;
  }
  await showUpdateDialog(context, release, updater: u);
}

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.release, required this.updater});

  final AppRelease release;
  final AppUpdater updater;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool busy = false;
  double? progress;
  String? message;

  Future<void> update() async {
    setState(() {
      busy = true;
      progress = null;
      message = tr('A descarregar…');
    });
    try {
      final file = await widget.updater.download(
        widget.release,
        onProgress: (received, total) {
          if (!mounted || total <= 0) return;
          setState(() {
            progress = received / total;
            message = tr('A descarregar… {0}%', [
              (received * 100 / total).floor(),
            ]);
          });
        },
      );
      if (!mounted) return;
      setState(() => message = tr('A abrir o instalador…'));
      final result = await widget.updater.install(
        file,
        language: appLanguage.value,
      );
      if (!mounted) return;
      setState(() {
        busy = false;
        progress = null;
        message = switch (result) {
          InstallResult.started => tr(
            'Confirme "Instalar" no ecrã do Android.',
          ),
          InstallResult.needsPermission => tr(
            'Autorize "Instalar apps desconhecidas" para a GLOBAL IPTV, volte e carregue de novo em Atualizar.',
          ),
          InstallResult.failed => tr(
            'Não foi possível abrir o instalador. Pode descarregar a versão na página.',
          ),
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        busy = false;
        progress = null;
        message = tr(
          'A transferência falhou. Confirme a internet e tente outra vez.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final release = widget.release;
    return AlertDialog(
      key: const ValueKey('dialogo-atualizacao'),
      icon: const Icon(Icons.system_update, size: 36),
      title: Text(tr('Nova versão {0}', [release.version])),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (release.notes.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  child: Text(
                    release.notes.replaceAll('**', '').replaceAll('`', ''),
                  ),
                ),
              ),
            if (message != null) ...[
              const SizedBox(height: 16),
              Text(
                message!,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
            if (busy) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(value: progress),
            ],
          ],
        ),
      ),
      actions: [
        if (release.page.isNotEmpty)
          TextButton(
            onPressed: busy
                ? null
                : () => launchUrl(
                    Uri.parse(release.page),
                    mode: LaunchMode.externalApplication,
                  ),
            child: Text(tr('Ver na página')),
          ),
        TextButton(
          onPressed: busy ? null : () => Navigator.of(context).pop(),
          child: Text(tr('Mais tarde')),
        ),
        FilledButton(
          key: const ValueKey('atualizar-agora'),
          autofocus: true,
          onPressed: busy ? null : update,
          child: Text(tr('Atualizar')),
        ),
      ],
    );
  }
}
