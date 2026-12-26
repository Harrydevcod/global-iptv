// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/source_diagnostics.dart' show formatBytes;
import '../core/xtream.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Indicador de carregamento do catálogo com os MB já recebidos, para as
/// listas grandes não parecerem paradas.
class CatalogLoading extends StatelessWidget {
  const CatalogLoading({super.key, this.client});
  final XtreamClient? client;

  @override
  Widget build(BuildContext context) {
    final active = client;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          if (active != null)
            ValueListenableBuilder<int>(
              valueListenable: active.received,
              builder: (context, bytes, _) => bytes < 256 * 1024
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        tr(
                          'A receber o catálogo: {0}\nFica guardado: na próxima visita abre logo.',
                          [formatBytes(bytes)],
                        ),
                        key: const ValueKey('catalogo-recebido'),
                        textAlign: TextAlign.center,
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}

/// Quando a lista desta secção veio do servidor, em palavras simples.
String catalogUpdatedLabel(DateTime at, {DateTime? now}) {
  final today = now ?? DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final time = '${two(at.hour)}:${two(at.minute)}';
  final sameDay =
      at.year == today.year && at.month == today.month && at.day == today.day;
  return sameDay
      ? tr('Atualizado às {0}', [time])
      : tr('Atualizado a {0}/{1} às {2}', [two(at.day), two(at.month), time]);
}

/// Erro de catálogo com o que fazer e "Tentar novamente" já com o foco
/// (no comando da TV basta carregar em OK).
class CatalogErrorView extends StatelessWidget {
  const CatalogErrorView({
    super.key,
    required this.message,
    required this.onRetry,
    this.hint = defaultHint,
  });
  final String message;
  final String hint;
  final VoidCallback onRetry;

  static const defaultHint =
      ('Confirme a internet. Se continuar, o servidor do fornecedor pode estar em baixo: tente de novo dentro de alguns minutos.');

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off, size: 40, color: Brand.accent),
          const SizedBox(height: 12),
          Text(
            tr(message),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            tr(hint),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const ValueKey('tentar-novamente'),
            autofocus: true,
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: Text(tr('Tentar novamente')),
          ),
        ],
      ),
    ),
  );
}
