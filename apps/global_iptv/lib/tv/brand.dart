// Sistema visual (o mesmo da app Samsung, apps/global_iptv_web/DESIGN.md):
// azul + laranja da marca, fundos azul-ardósia, letra Noto Sans.
// Laranja só para foco, progresso e ação com foco; azul para seleção e botões.
// Valores medidos (2026-12-23): texto em APCA Lc >= 60 sobre `surface`,
// saturação <= 0,9 (as TVs exageram a cor), azul/laranja distinguíveis
// nos três tipos de daltonismo (ΔE >= 97).
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

abstract final class Brand {
  static const bg = Color(0xff141d2e);
  static const bgDeep = Color(0xff172238);
  static const surface = Color(0xff1e2a42);
  static const surfaceBar = Color(0xff1a2539);
  static const surfaceFocus = Color(0xff2a3a58);
  static const poster = Color(0xff24324d);

  /// Azul para texto e ícones (Lc 60 sobre surface).
  static const primary = Color(0xff89bcf5);

  /// Azul de preenchimento (botão principal sem foco).
  static const primaryFill = Color(0xff5aa1f2);
  static const primaryDim = Color(0xff2f78d6);
  static const primaryContainer = Color(0xff1d4378);
  static const onPrimary = Color(0xff04101f);
  static const accent = Color(0xfff59942);
  static const accentSoft = Color(0xffffb26b);
  static const onAccent = Color(0xff1a0c00);
  static const ink = Color(0xffe8edf5);
  static const ink2 = Color(0xffc9d3e2);
  static const muted = Color(0xffb2bfd2);
  static const dim = Color(0xffaebacb);
  static const outline = Color(0xff66768f);
  static const danger = Color(0xffff8a80);
  static const ok = Color(0xff9be7a5);

  static const font = 'NotoSans';

  /// Tons escuros fixos para iniciais de canais/capas sem imagem.
  static const monograms = [
    Color(0xff1d3557),
    Color(0xff3a2a4d),
    Color(0xff1f4a46),
    Color(0xff4a3320),
    Color(0xff2b3a55),
    Color(0xff4a2430),
  ];

  static Color monogramFor(String text) =>
      monograms[text.hashCode.abs() % monograms.length];
}

/// Nota com a estrela desenhada (nunca o carácter ★).
class RatingText extends StatelessWidget {
  const RatingText(this.rating, {super.key, this.size = 12, this.color});
  final double rating;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.star_rounded, size: size + 2, color: Brand.accentSoft),
      SizedBox(width: size / 4),
      Text(
        rating.toStringAsFixed(1),
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w700,
          color: color ?? Brand.ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}

/// Dados lado a lado com espaço (ano, duração, nota, género), nunca
/// "a · b · c".
class MetaLine extends StatelessWidget {
  const MetaLine(this.parts, {super.key, this.rating, this.style});
  final List<String> parts;
  final double? rating;
  final TextStyle? style;

  bool get isEmpty => parts.isEmpty && (rating ?? 0) <= 0;

  @override
  Widget build(BuildContext context) {
    final s = style ?? const TextStyle(color: Brand.ink2);
    return Wrap(
      spacing: 18,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final p in parts) Text(p, style: s),
        if ((rating ?? 0) > 0)
          RatingText(rating!, size: s.fontSize ?? 14, color: s.color),
      ],
    );
  }
}
