// Sistema visual (o mesmo da app Samsung, apps/global_iptv_web/DESIGN.md):
// azul + laranja da marca, fundos azul-ardósia, letra Noto Sans.
// Laranja só para foco, progresso e ação com foco; azul para seleção e botões.
// Valores medidos (2026-12-23): texto em APCA Lc >= 60 sobre `surface`,
// saturação <= 0,9 (as TVs exageram a cor), azul/laranja distinguíveis
// nos três tipos de daltonismo (ΔE >= 97).
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

abstract final class Brand {
  /// Modo noite (19h–7h): fundos castanho-escuros, texto creme, menos azul.
  /// Valores iguais aos de :root[data-night] na app Samsung.
  static bool night = false;
  static Color _c(int day, int nightValue) => Color(night ? nightValue : day);

  static Color get bg => _c(0xff141d2e, 0xff121111);
  static Color get bgDeep => _c(0xff172238, 0xff151312);
  static Color get surface => _c(0xff1e2a42, 0xff1c1a18);
  static Color get surfaceBar => _c(0xff1a2539, 0xff181615);
  static Color get surfaceFocus => _c(0xff2a3a58, 0xff2a2622);
  static Color get poster => _c(0xff24324d, 0xff221f1c);

  /// Azul para texto e ícones (Lc 60 sobre surface).
  static Color get primary => _c(0xff89bcf5, 0xffc9a46a);

  /// Azul de preenchimento (botão principal sem foco).
  static Color get primaryFill => _c(0xff5aa1f2, 0xffa7864f);
  static Color get primaryDim => _c(0xff2f78d6, 0xffa7864f);
  static Color get primaryContainer => _c(0xff1d4378, 0xff3a2f22);
  static Color get onPrimary => _c(0xff04101f, 0xff1a140c);
  static Color get accent => _c(0xfff59942, 0xffd9823a);
  static Color get accentSoft => _c(0xffffb26b, 0xffd9a070);
  static const onAccent = Color(0xff1a0c00);
  static Color get ink => _c(0xffe8edf5, 0xffddd3c4);
  static Color get ink2 => _c(0xffc9d3e2, 0xffc4b9a8);
  static Color get muted => _c(0xffb2bfd2, 0xffa69b8b);
  static Color get dim => _c(0xffaebacb, 0xff9a8f80);
  static Color get outline => _c(0xff66768f, 0xff6b6155);
  static Color get outlineVariant => _c(0xff34435e, 0xff3a342d);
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
    final s = style ?? TextStyle(color: Brand.ink2);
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
