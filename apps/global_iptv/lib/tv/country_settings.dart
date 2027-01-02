import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/category_info.dart';
import '../core/content_language.dart';
import '../core/user_country.dart';
import '../l10n/strings.dart';

String countryLabel(String code) =>
    code.isEmpty ? tr('Desconhecido') : (countryByCode(code)?.name ?? code);

String _resultText(LocationResult r) => switch (r) {
  LocationResult.ok => '',
  LocationResult.denied => tr(
    'Sem autorização para a localização. Ficou o país do fuso horário.',
  ),
  LocationResult.off => tr(
    'A localização está desligada neste aparelho. Ficou o país do fuso '
    'horário.',
  ),
  LocationResult.failed => tr(
    'Não foi possível saber o país pela localização. Ficou o país do fuso '
    'horário.',
  ),
};

/// Depois de saber o país pela localização, sugere a língua dos títulos.
Future<void> _offerLanguage(BuildContext context, UserCountry country) async {
  final suggested = contentLanguageForCountry(country.code);
  if (suggested == contentLanguage.code || !context.mounted) return;
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr('Títulos e descrições')),
      content: Text(
        tr('Mostrar os títulos e descrições dos filmes e séries em {0}?', [
          contentLanguages[suggested] ?? suggested,
        ]),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Manter')),
        ),
        FilledButton(
          key: const Key('pais-mudar-lingua'),
          autofocus: true,
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr('Mudar')),
        ),
      ],
    ),
  );
  if (yes == true) await contentLanguage.setCode(suggested);
}

Future<void> _locate(BuildContext context, UserCountry country) async {
  final result = await country.useLocation();
  if (!context.mounted) return;
  if (result == LocationResult.ok) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('País: {0}. Os conteúdos deste país aparecem primeiro.', [
            countryLabel(country.code),
          ]),
        ),
      ),
    );
    await _offerLanguage(context, country);
  } else {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(_resultText(result))));
  }
}

/// Pergunta uma vez (1.º arranque) se pode usar a localização.
Future<void> askForCountry(BuildContext context, {UserCountry? prefs}) async {
  final country = prefs ?? userCountry;
  if (country.asked) return;
  final yes = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.place_outlined),
      title: Text(tr('Conteúdos do seu país')),
      content: Text(
        tr(
          'Pode usar a localização aproximada para mostrar primeiro os '
          'canais, rádios e podcasts do seu país? Só guardamos o país, '
          'nunca a posição.',
        ),
      ),
      actions: [
        TextButton(
          key: const Key('pais-agora-nao'),
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Agora não')),
        ),
        FilledButton(
          key: const Key('pais-usar-localizacao'),
          autofocus: true,
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr('Usar localização')),
        ),
      ],
    ),
  );
  if (!context.mounted) return;
  if (yes == true) {
    await _locate(context, country);
  } else {
    await country.decline();
  }
}

/// Definições > País.
class CountryPanel extends StatelessWidget {
  const CountryPanel({super.key, UserCountry? prefs}) : _prefs = prefs;
  final UserCountry? _prefs;

  @override
  Widget build(BuildContext context) {
    final p = _prefs ?? userCountry;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            key: const Key('pais-atual'),
            leading: const Icon(Icons.flag_outlined),
            title: Text(countryLabel(p.code)),
            subtitle: Text(
              p.source == CountrySource.none
                  ? tr('Os conteúdos do seu país aparecem primeiro.')
                  : tr(
                      'Origem: {0}. Os conteúdos deste país aparecem '
                      'primeiro.',
                      [tr(p.source.label)],
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('pais-localizacao'),
                  onPressed: () => unawaited(_locate(context, p)),
                  icon: const Icon(Icons.my_location),
                  label: Text(tr('Usar localização')),
                ),
                OutlinedButton.icon(
                  key: const Key('pais-fuso'),
                  onPressed: () => unawaited(p.detectFromTimezone()),
                  icon: const Icon(Icons.schedule),
                  label: Text(tr('Pelo fuso horário')),
                ),
                OutlinedButton.icon(
                  key: const Key('pais-escolher'),
                  onPressed: () => unawaited(_pick(context, p)),
                  icon: const Icon(Icons.public),
                  label: Text(tr('Escolher país')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pick(BuildContext context, UserCountry p) async {
    final countries = allCountries().where((c) => c.code.length == 2).toList();
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Escolher país')),
        children: [
          for (final c in countries)
            SimpleDialogOption(
              key: Key('pais-opcao-${c.code}'),
              onPressed: () => Navigator.pop(context, c.code),
              child: Text('${c.name} (${c.code})'),
            ),
        ],
      ),
    );
    if (picked != null) await p.choose(picked);
  }
}
