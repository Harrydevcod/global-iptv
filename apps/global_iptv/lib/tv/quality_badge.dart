// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/stream_quality.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Selo SD/HD/FHD/4K na lista de canais. [upgraded] = vai tocar uma
/// versão melhor do que a do nome (Definições > Qualidade: Automática).
class QualityBadge extends StatelessWidget {
  const QualityBadge({super.key, required this.tier, this.upgraded = false});

  final VideoTier tier;
  final bool upgraded;

  Color get color => switch (tier) {
    VideoTier.uhd => Brand.accent,
    VideoTier.fhd => const Color(0xFF2F80ED),
    VideoTier.hd => const Color(0xFF27AE60),
    VideoTier.sd => const Color(0xFF828282),
  };

  @override
  Widget build(BuildContext context) {
    final label = upgraded ? '${tier.label} ↑' : tier.label;
    return Tooltip(
      message: upgraded
          ? tr('Toca a versão {0} deste canal', [tier.label])
          : 'Qualidade ${tier.label}',
      child: Container(
        key: ValueKey('qualidade-${tier.label}'),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 1.5),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          tr(label),
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}

/// Nome do canal com o selo de qualidade ao lado (se o nome a indicar).
class ChannelTitle extends StatelessWidget {
  const ChannelTitle({super.key, required this.name, required this.best});

  final String name;
  final Map<String, VideoTier> best;

  @override
  Widget build(BuildContext context) {
    final tier = playbackTier(name, best, qualityPrefs.mode);
    final own = tierOf(name);
    return Row(
      children: [
        Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
        if (tier != null) ...[
          const SizedBox(width: 8),
          QualityBadge(
            tier: tier,
            upgraded: own != null && tier.rank > own.rank,
          ),
        ],
      ],
    );
  }
}
