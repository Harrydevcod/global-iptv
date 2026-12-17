// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/source_diagnostics.dart' show formatBytes;
import '../core/xtream.dart';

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
                        'A receber o catálogo: ${formatBytes(bytes)}\n'
                        'Fica guardado: na próxima visita abre logo.',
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
      ? 'Atualizado às $time'
      : 'Atualizado a ${two(at.day)}/${two(at.month)} às $time';
}
