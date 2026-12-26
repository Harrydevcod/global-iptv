// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/category_info.dart';
import '../core/featured_prefs.dart';
import '../core/search.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Texto curto da escolha atual ("Automático" ou "Portugal, Brasil").
String featuredCountriesLabel(Set<String> codes) {
  if (codes.isEmpty) return tr('Automático (todos os países e línguas)');
  final names = [for (final c in codes) countryByCode(c)?.name ?? c]..sort();
  if (names.length <= 3) return names.join(', ');
  return '${names.take(3).join(', ')} e mais ${names.length - 3}';
}

/// Escolha de países/línguas e se vale para todo o conteúdo.
typedef CountryChoice = ({Set<String> codes, bool limitContent});

/// Escolhe os países/línguas de Filmes e Séries. Devolve null se cancelar.
Future<CountryChoice?> pickFeaturedCountries(
  BuildContext context,
  Set<String> current, {
  bool limitContent = true,
}) => showDialog<CountryChoice>(
  context: context,
  builder: (_) =>
      _FeaturedCountriesDialog(current: current, limitContent: limitContent),
);

class _FeaturedCountriesDialog extends StatefulWidget {
  const _FeaturedCountriesDialog({
    required this.current,
    required this.limitContent,
  });
  final Set<String> current;
  final bool limitContent;

  @override
  State<_FeaturedCountriesDialog> createState() =>
      _FeaturedCountriesDialogState();
}

class _FeaturedCountriesDialogState extends State<_FeaturedCountriesDialog> {
  late final Set<String> chosen = {...widget.current};
  late bool limit = widget.limitContent;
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
      title: Text(tr('Filmes e séries: países e línguas')),
      content: SizedBox(
        width: 460,
        height: 460,
        child: Column(
          children: [
            Text(
              tr(
                'Filmes e Séries abrem com as categorias destes países (ex.: |PT|, |BR|, EN). Sem escolha, mostra o catálogo todo.',
              ),
            ),
            SwitchListTile(
              key: const ValueKey('paises-todo-conteudo'),
              contentPadding: EdgeInsets.zero,
              value: limit,
              onChanged: (v) => setState(() => limit = v),
              title: Text(tr('Aplicar a todo o conteúdo')),
              subtitle: Text(
                limit
                    ? tr('Categorias, filas e destaques')
                    : tr('Só os destaques do topo'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('destaques-pesquisa'),
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: tr('Procurar país ou língua'),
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
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Brand.accent,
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
          onPressed: () =>
              Navigator.pop(context, (codes: <String>{}, limitContent: limit)),
          child: Text(tr('Automático')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancelar')),
        ),
        FilledButton(
          key: const ValueKey('destaques-guardar'),
          onPressed: () =>
              Navigator.pop(context, (codes: chosen, limitContent: limit)),
          child: Text(tr('Guardar')),
        ),
      ],
    );
  }
}

/// Abre a escolha e guarda-a no perfil ativo.
Future<bool> editFeaturedCountries(BuildContext context) async {
  await featuredPrefs.load();
  if (!context.mounted) return false;
  final result = await pickFeaturedCountries(
    context,
    featuredPrefs.countries,
    limitContent: featuredPrefs.limitContent,
  );
  if (result == null) return false;
  await featuredPrefs.setCountries(
    result.codes,
    limitContent: result.limitContent,
  );
  return true;
}
