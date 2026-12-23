// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import '../l10n/strings.dart';

/// Intervalo de anos de lançamento ("2025", "2010–2019", "Antes de 1990").
class YearRange {
  const YearRange(this.from, this.to, this.label);
  final int from, to;
  final String label;

  bool matches(int year) => year >= from && year <= to;

  @override
  bool operator ==(Object other) =>
      other is YearRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

/// Marcador de "Todos os anos" no menu.
final allYears = YearRange(0, 9999, tr('Todos os anos'));

/// Opções do filtro: os últimos 6 anos um a um, depois por décadas.
List<YearRange> yearRanges([DateTime? now]) {
  final year = (now ?? DateTime.now()).year;
  final out = [for (var y = year; y > year - 6; y--) YearRange(y, y, '$y')];
  // Resto da década atual (ex.: 2020–2020 quando 2026–2021 já estão acima).
  var top = year - 6;
  final decadeStart = top - top % 10;
  if (top >= decadeStart && top % 10 != 9) {
    out.add(
      YearRange(
        decadeStart,
        top,
        top == decadeStart ? '$top' : '$decadeStart–$top',
      ),
    );
    top = decadeStart - 1;
  }
  for (var d = top - top % 10; d >= 1990; d -= 10) {
    out.add(YearRange(d, d + 9, '$d–${d + 9}'));
  }
  out.add(YearRange(1900, 1989, tr('Antes de 1990')));
  return out;
}

/// Botão "Ano: Todos ▾" com a lista de anos e décadas.
class YearFilterButton extends StatelessWidget {
  const YearFilterButton({
    super.key,
    required this.value,
    required this.onChanged,
    this.now,
  });

  final YearRange? value;
  final ValueChanged<YearRange?> onChanged;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final current = value;
    return PopupMenuButton<YearRange?>(
      key: const ValueKey('filtro-ano'),
      tooltip: tr('Filtrar por ano de lançamento'),
      initialValue: current,
      // Um valor nulo no menu conta como "cancelar": "Todos" usa um marcador.
      onSelected: (r) => onChanged(r == allYears ? null : r),
      itemBuilder: (_) => [
        PopupMenuItem<YearRange?>(
          key: ValueKey('ano-todos'),
          value: allYears,
          child: Text(tr('Todos os anos')),
        ),
        const PopupMenuDivider(),
        for (final r in yearRanges(now))
          PopupMenuItem<YearRange?>(
            key: ValueKey('ano-${r.label}'),
            value: r,
            child: Text(tr(r.label)),
          ),
      ],
      child: IgnorePointer(
        child: OutlinedButton.icon(
          onPressed: () {},
          icon: const Icon(Icons.event, size: 18),
          label: Text(
            current == null
                ? tr('Ano: Todos')
                : tr('Ano: {0}', [tr(current.label)]),
          ),
          style: current == null
              ? null
              : OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xfff59942),
                  side: const BorderSide(color: Color(0xfff59942)),
                ),
        ),
      ),
    );
  }
}
