// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/category_info.dart';
import '../core/featured_prefs.dart';
import '../core/search.dart';

/// Texto curto da escolha atual ("Automático" ou "Portugal, Brasil").
String featuredCountriesLabel(Set<String> codes) {
  if (codes.isEmpty) return 'Automático (todos os países e línguas)';
  final names = [for (final c in codes) countryByCode(c)?.name ?? c]..sort();
  if (names.length <= 3) return names.join(', ');
  return '${names.take(3).join(', ')} e mais ${names.length - 3}';
}

/// Escolhe os países/línguas dos destaques. Devolve null se cancelar.
Future<Set<String>?> pickFeaturedCountries(
  BuildContext context,
  Set<String> current,
) => showDialog<Set<String>>(
  context: context,
  builder: (_) => _FeaturedCountriesDialog(current: current),
);

class _FeaturedCountriesDialog extends StatefulWidget {
  const _FeaturedCountriesDialog({required this.current});
  final Set<String> current;

  @override
  State<_FeaturedCountriesDialog> createState() =>
      _FeaturedCountriesDialogState();
}

class _FeaturedCountriesDialogState extends State<_FeaturedCountriesDialog> {
  late final Set<String> chosen = {...widget.current};
  String query = '';

  @override
  Widget build(BuildContext context) {
    final q = normalizeForSearch(query);
    final list = [
      for (final c in allCountries())
        if (q.isEmpty || normalizeForSearch('${c.name} ${c.code}').contains(q))
          c,
    ];
    String? lastRegion;
    return AlertDialog(
      title: const Text('Destaques: país / língua'),
      content: SizedBox(
        width: 460,
        height: 460,
        child: Column(
          children: [
            const Text(
              'Os destaques de Filmes e Séries passam a vir só das '
              'categorias destes países (ex.: |PT|, |BR|, EN). '
              'Sem escolha, vêm de todo o catálogo.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('destaques-pesquisa'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Procurar país ou língua',
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  for (final c in list) ...[
                    if (c.region != lastRegion)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(
                          lastRegion = c.region,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Color(0xffff9800),
                          ),
                        ),
                      ),
                    CheckboxListTile(
                      key: ValueKey('destaques-${c.code}'),
                      dense: true,
                      value: chosen.contains(c.code),
                      title: Text(c.name),
                      secondary: Text(c.code),
                      onChanged: (v) => setState(
                        () => v == true
                            ? chosen.add(c.code)
                            : chosen.remove(c.code),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('destaques-automatico'),
          onPressed: () => Navigator.pop(context, <String>{}),
          child: const Text('Automático'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('destaques-guardar'),
          onPressed: () => Navigator.pop(context, chosen),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

/// Abre a escolha e guarda-a no perfil ativo.
Future<bool> editFeaturedCountries(BuildContext context) async {
  await featuredPrefs.load();
  if (!context.mounted) return false;
  final result = await pickFeaturedCountries(context, featuredPrefs.countries);
  if (result == null) return false;
  await featuredPrefs.setCountries(result);
  return true;
}
