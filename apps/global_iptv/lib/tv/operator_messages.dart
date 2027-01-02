// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/operator_config.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Janela com uma mensagem do operador (manutenção, pagamento…).
Future<void> showOperatorMessage(BuildContext context, OperatorMessage m) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: ValueKey('mensagem-operador-${m.id}'),
        icon: Icon(
          m.warning ? Icons.warning_amber_rounded : Icons.campaign_outlined,
          color: m.warning ? Brand.accent : Brand.primary,
        ),
        title: Text(m.title),
        content: SingleChildScrollView(child: Text(m.body)),
        actions: [
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Entendi')),
          ),
        ],
      ),
    );

/// Versão abaixo da mínima pedida pelo operador.
Future<void> showOutdatedNotice(
  BuildContext context,
  String minVersion,
) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    key: const ValueKey('versao-antiga'),
    icon: Icon(Icons.system_update, color: Brand.accent),
    title: Text(tr('Atualize a app')),
    content: Text(
      tr(
        'Esta versão já não é suportada. Instale a {0} ou mais recente em Definições > Sobre > Procurar atualizações.',
        [minVersion],
      ),
    ),
    actions: [
      FilledButton(
        autofocus: true,
        onPressed: () => Navigator.of(context).pop(),
        child: Text(tr('Entendi')),
      ),
    ],
  ),
);

/// Ao abrir: pede para atualizar se preciso e mostra, uma vez, cada
/// mensagem nova do operador.
Future<void> showPendingOperatorNotices(
  BuildContext context,
  OperatorConfigStore store, {
  required String version,
  DateTime? now,
}) async {
  final config = store.config;
  if (config.outdated(version) && context.mounted) {
    await showOutdatedNotice(context, config.minVersion!);
  }
  for (final m in store.unseen(now ?? DateTime.now(), currentPlatformName)) {
    if (!context.mounted) return;
    await showOperatorMessage(context, m);
    await store.markSeen(m.id);
  }
}
