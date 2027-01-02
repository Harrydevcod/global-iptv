import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'cast_discovery.dart';
import 'cast_target.dart';
import '../l10n/strings.dart';

typedef CastDiscovery = Stream<CastTarget> Function();

/// "Enviar para a TV": procura TVs e Chromecasts na rede e devolve o
/// escolhido (null = cancelar). Também mostra como espelhar o ecrã.
Future<CastTarget?> pickCastTarget(
  BuildContext context, {
  CastDiscovery? discover,
}) => showDialog<CastTarget>(
  context: context,
  builder: (_) => CastPickerDialog(discover: discover ?? discoverTargets),
);

class CastPickerDialog extends StatefulWidget {
  const CastPickerDialog({super.key, required this.discover});

  final CastDiscovery discover;

  @override
  State<CastPickerDialog> createState() => _CastPickerDialogState();
}

class _CastPickerDialogState extends State<CastPickerDialog> {
  final found = <CastTarget>[];
  StreamSubscription<CastTarget>? search;
  bool searching = false;

  @override
  void initState() {
    super.initState();
    start();
  }

  void start() {
    unawaited(search?.cancel());
    setState(() {
      found.clear();
      searching = true;
    });
    search = widget.discover().listen(
      (t) {
        if (mounted && !found.any((f) => f.id == t.id)) {
          setState(() => found.add(t));
        }
      },
      onDone: () {
        if (mounted) setState(() => searching = false);
      },
      onError: (_) {},
    );
  }

  @override
  void dispose() {
    unawaited(search?.cancel());
    super.dispose();
  }

  bool get android => defaultTargetPlatform == TargetPlatform.android;
  bool get windows => defaultTargetPlatform == TargetPlatform.windows;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Enviar para a TV')),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (searching)
              ListTile(
                key: ValueKey('tv-a-procurar'),
                leading: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                title: Text(tr('A procurar TVs na rede…')),
                subtitle: Text(tr('Smart TV (DLNA), Chromecast ou Android TV')),
              ),
            for (final (i, target) in found.indexed)
              ListTile(
                key: ValueKey('tv-${target.id}'),
                autofocus: i == 0,
                leading: Icon(
                  target.kind == 'Chromecast' ? Icons.cast : Icons.tv,
                ),
                title: Text(target.name),
                subtitle: Text(target.kind),
                onTap: () => Navigator.pop(context, target),
              ),
            if (!searching && found.isEmpty)
              ListTile(
                key: ValueKey('tv-nenhuma'),
                leading: Icon(Icons.tv_off_outlined),
                title: Text(tr('Nenhuma TV encontrada')),
                subtitle: Text(
                  tr(
                    'Ligue a TV e confirme que está na mesma rede Wi-Fi. Nas Samsung/LG ative a partilha de ecrã/DLNA.',
                  ),
                ),
              ),
            const Divider(height: 24),
            ListTile(
              key: const ValueKey('espelhar-ecra'),
              leading: const Icon(Icons.screen_share_outlined),
              title: Text(tr('Espelhar o ecrã')),
              subtitle: Text(
                android
                    ? tr(
                        'Mostra todo o ecrã na TV (função "Transmitir" do Android).',
                      )
                    : windows
                    ? tr('No Windows: carregue em Win + K e escolha a TV.')
                    : tr('Usa a função de espelhar do sistema.'),
              ),
              onTap: android
                  ? () async {
                      final navigator = Navigator.of(context);
                      if (await openScreenMirroring()) navigator.pop();
                    }
                  : null,
            ),
          ],
        ),
      ),
      actions: [
        if (!searching)
          TextButton(
            key: const ValueKey('tv-procurar'),
            onPressed: start,
            child: Text(tr('Procurar outra vez')),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancelar')),
        ),
      ],
    );
  }
}
