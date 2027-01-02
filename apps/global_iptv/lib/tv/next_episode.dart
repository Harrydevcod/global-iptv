// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// "1:02:05" ou "12:34".
String formatPosition(Duration d) {
  String two(int v) => v.toString().padLeft(2, '0');
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// Cartão no fim de um episódio: o seguinte começa sozinho na contagem.
class NextEpisodeCard extends StatelessWidget {
  const NextEpisodeCard({
    super.key,
    required this.title,
    required this.seconds,
    required this.onPlay,
    required this.onCancel,
  });
  final String title;
  final int seconds;
  final VoidCallback onPlay, onCancel;

  @override
  Widget build(BuildContext context) => Container(
    width: 420,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Brand.bg.withAlpha(0xf0),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Brand.accent),
    ),
    child: FocusScope(
      autofocus: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Próximo episódio em {0} s', [seconds]),
            style: TextStyle(color: Brand.accent),
          ),
          const SizedBox(height: 6),
          Text(
            tr(title),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                autofocus: true,
                onPressed: onPlay,
                icon: const Icon(Icons.skip_next),
                label: Text(tr('Ver agora')),
              ),
              OutlinedButton(onPressed: onCancel, child: Text(tr('Cancelar'))),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Depois de 3 episódios seguidos sem tocar no comando: pausa e pergunta
/// (não gasta dados nem a conta com a TV a falar para ninguém).
class StillWatchingCard extends StatelessWidget {
  const StillWatchingCard({
    super.key,
    required this.onContinue,
    required this.onExit,
  });
  final VoidCallback onContinue, onExit;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Brand.bg.withAlpha(0xe6),
    child: Center(
      child: FocusScope(
        autofocus: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr('Ainda está a ver?'),
              key: const ValueKey('ainda-a-ver'),
              style: TextStyle(
                fontSize: MediaQuery.sizeOf(context).width < 600 ? 22 : 28,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  autofocus: true,
                  onPressed: onContinue,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(tr('Continuar a ver')),
                ),
                OutlinedButton(onPressed: onExit, child: Text(tr('Sair'))),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
