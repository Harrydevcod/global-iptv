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
