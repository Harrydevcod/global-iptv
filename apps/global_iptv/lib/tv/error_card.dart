import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import '../l10n/strings.dart';

/// Verifica se há internet resolvendo o nome do servidor da emissão (sem
/// contactar terceiros). Com um IP no URL, resolve um nome público.
Future<bool> internetAvailable(Uri streamUrl) async {
  final host = InternetAddress.tryParse(streamUrl.host) == null
      ? streamUrl.host
      : 'one.one.one.one';
  try {
    final result = await InternetAddress.lookup(
      host,
    ).timeout(const Duration(seconds: 3));
    return result.isNotEmpty;
  } catch (_) {
    return false;
  }
}

/// Cartão mostrado só quando a religação automática desiste.
class PlaybackErrorCard extends StatelessWidget {
  const PlaybackErrorCard({
    super.key,
    required this.offline,
    required this.onRetry,
    required this.onLeave,
    this.onPrevious,
    this.live = true,
  });

  /// null enquanto ainda se verifica a ligação.
  final bool? offline;
  final VoidCallback onRetry;
  final VoidCallback? onPrevious;

  /// Volta à lista ("Ver outro canal" ou "Voltar" num filme).
  final VoidCallback onLeave;
  final bool live;

  String get title => offline == true
      ? tr('Sem ligação à internet')
      : live
      ? tr('Este canal não está a responder')
      : tr('Não foi possível reproduzir este conteúdo');

  String get hint => offline == true
      ? tr('Verifique o router ou o cabo de rede e tente outra vez.')
      : live
      ? tr('Pode estar fora do ar. Tente outra vez ou veja outro canal.')
      : tr('Tente outra vez daqui a pouco.');

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      constraints: const BoxConstraints(maxWidth: 520),
      margin: const EdgeInsets.all(24),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: const Color(0xf0141d2e),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xfff59942)),
      ),
      child: FocusScope(
        autofocus: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              offline == true ? Icons.wifi_off : Icons.tv_off,
              size: 56,
              color: const Color(0xfff59942),
            ),
            const SizedBox(height: 12),
            Text(
              tr(title),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(tr(hint), textAlign: TextAlign.center),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  autofocus: true,
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: Text(tr('Tentar outra vez')),
                ),
                if (onPrevious != null)
                  OutlinedButton(
                    onPressed: onPrevious,
                    child: Text(tr('Canal anterior')),
                  ),
                OutlinedButton(
                  onPressed: onLeave,
                  child: Text(live ? 'Ver outro canal' : 'Voltar'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
