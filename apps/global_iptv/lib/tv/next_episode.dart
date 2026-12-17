// ignore: deprecated_member_use
import 'package:flutter/material.dart';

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
      color: const Color(0xf0090e1c),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xffff9800)),
    ),
    child: FocusScope(
      autofocus: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Próximo episódio em $seconds s',
            style: const TextStyle(color: Color(0xffff9800)),
          ),
          const SizedBox(height: 6),
          Text(
            title,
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
                label: const Text('Ver agora'),
              ),
              OutlinedButton(
                onPressed: onCancel,
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
