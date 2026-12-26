import '../core/error_log.dart';
import '../core/api_keys.dart';
import '../tv/api_keys_screen.dart';
import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'subtitle_file.dart';
import 'subtitle_providers.dart';
import 'subtitle_settings.dart';
import '../l10n/strings.dart';

/// Abre a pesquisa de legendas online. Devolve a legenda descarregada, ou
/// null se o utilizador fechar.
Future<SubtitleDocument?> showSubtitleSearch(
  BuildContext context, {
  required String title,
  SubtitleSettings? settings,
  SubtitleHttp? http,
  Future<String?>? movieHash,
}) => showDialog<SubtitleDocument>(
  context: context,
  builder: (_) => SubtitleSearchDialog(
    title: title,
    movieHash: movieHash,
    settings: settings ?? subtitleSettings,
    http: http,
  ),
);

class SubtitleSearchDialog extends StatefulWidget {
  const SubtitleSearchDialog({
    super.key,
    required this.title,
    required this.settings,
    this.http,
    this.movieHash,
  });
  final String title;

  /// Hash do vídeo a calcular (procura exata, como o VLsub do VLC).
  final Future<String?>? movieHash;
  final SubtitleSettings settings;
  final SubtitleHttp? http;
  @override
  State<SubtitleSearchDialog> createState() => _SubtitleSearchDialogState();
}

class _SubtitleSearchDialogState extends State<SubtitleSearchDialog> {
  late final query = SubtitleQuery.fromTitle(widget.title);
  late final titleField = TextEditingController(text: query.title);
  late final osKey = TextEditingController();
  late final subdlKey = TextEditingController();
  bool loading = true;
  bool editingKeys = false;
  bool busy = false;
  Set<String> languages = {};
  List<SubtitleResult>? results;
  List<String> problems = const [];

  SubtitleSettings get settings => widget.settings;

  @override
  void initState() {
    super.initState();
    unawaited(
      settings.load().then((_) {
        if (!mounted) return;
        setState(() {
          loading = false;
          languages = settings.languages.toSet();
          osKey.text = settings.openSubtitlesKey;
          subdlKey.text = settings.subdlKey;
          editingKeys = settings.providers().isEmpty;
        });
      }),
    );
  }

  @override
  void dispose() {
    titleField.dispose();
    osKey.dispose();
    subdlKey.dispose();
    super.dispose();
  }

  Future<void> saveKeys() async {
    final before = keysSnapshot(apiKeys);
    settings
      ..openSubtitlesKey = osKey.text.trim()
      ..subdlKey = subdlKey.text.trim();
    await settings.save();
    if (!mounted) return;
    setState(() => editingKeys = settings.providers().isEmpty);
    final changed = changedKeys(before, apiKeys);
    // Só confirma com o cofre global (os testes usam definições próprias).
    if (identical(settings, subtitleSettings)) {
      await showKeysSaved(context, changed);
    }
  }

  Future<void> search() async {
    final providers = settings.providers(http: widget.http);
    if (providers.isEmpty || languages.isEmpty) return;
    settings.languages = [
      for (final l in subtitleLanguages.keys)
        if (languages.contains(l)) l,
    ];
    unawaited(settings.save());
    final hash = await widget.movieHash
        ?.timeout(const Duration(seconds: 20), onTimeout: () => null)
        .catchError((Object _) => null);
    if (!mounted) return;
    final typed = titleField.text.trim();
    final q = SubtitleQuery(
      title: typed,
      year: query.year,
      season: query.season,
      episode: query.episode,
      languages: settings.languages,
      movieHash: hash,
    );
    setState(() {
      busy = true;
      results = null;
      problems = const [];
    });
    var found = <SubtitleResult>[];
    var errors = <String>[];
    Future<void> run(SubtitleQuery q) => Future.wait([
      for (final p in providers)
        p
            .search(q)
            .then(found.addAll)
            .catchError(
              (Object e) => errors.add(
                '${p.name}: ${SubtitleProviderException.describe(e)}',
              ),
            ),
    ]);
    await run(q);
    // Nada encontrado e a app tirou siglas do título: talvez a sigla fizesse
    // parte do nome (ex.: "IT"). Procura de novo com o nome como estava.
    final whole = SubtitleQuery.fromTitle(widget.title, keepTags: true).title;
    if (found.isEmpty && typed == query.title && whole != typed) {
      found = <SubtitleResult>[];
      errors = <String>[];
      await run(
        SubtitleQuery(
          title: whole,
          year: query.year,
          season: query.season,
          episode: query.episode,
          languages: settings.languages,
          movieHash: hash,
        ),
      );
    }
    // Idioma preferido primeiro; depois as mais descarregadas.
    final order = settings.languages;
    int rank(SubtitleResult r) {
      final i = order.indexWhere(
        (l) => r.language.toLowerCase().startsWith(l.split('-').first),
      );
      return i < 0 ? order.length : i;
    }

    found.sort((a, b) {
      // Sincronizadas com este vídeo primeiro.
      if (a.exactMatch != b.exactMatch) return a.exactMatch ? -1 : 1;
      final byLang = rank(a).compareTo(rank(b));
      return byLang != 0 ? byLang : b.downloads.compareTo(a.downloads);
    });
    if (!mounted) return;
    setState(() {
      busy = false;
      results = found;
      problems = errors;
    });
  }

  Future<void> pick(SubtitleResult result) async {
    setState(() => busy = true);
    try {
      final doc = await result.provider.download(result);
      if (mounted) Navigator.pop(context, doc);
    } catch (e, stack) {
      // Fica no registo de erros (sem chaves nem endereços) para o suporte.
      unawaited(
        errorLog.record(
          'Legenda ${result.provider.name}: $e',
          e is SubtitleProviderException ? null : stack,
          context: 'legendas',
        ),
      );
      if (!mounted) return;
      setState(() {
        busy = false;
        problems = [
          '${result.provider.name}: ${SubtitleProviderException.describe(e)}'
              '${e is SubtitleProviderException ? '' : ' (${e.runtimeType})'}',
        ];
      });
    }
  }

  Widget keysForm() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        tr(
          'Para procurar legendas, cole a chave gratuita de pelo menos um fornecedor. Fica guardada só neste aparelho.',
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: osKey,
        decoration: InputDecoration(
          labelText: tr('Chave OpenSubtitles'),
          helperText: OpenSubtitlesProvider(apiKey: '').keyHelp,
          helperMaxLines: 2,
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: subdlKey,
        decoration: InputDecoration(
          labelText: tr('Chave SubDL'),
          helperText: SubDlProvider(apiKey: '').keyHelp,
          helperMaxLines: 2,
        ),
      ),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton(onPressed: saveKeys, child: Text(tr('Guardar'))),
      ),
    ],
  );

  Widget searchForm() {
    final list = results;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: titleField,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => search(),
                decoration: InputDecoration(
                  labelText: tr('Título'),
                  helperText: query.season != null
                      ? tr('Temporada {0}, episódio {1}', [
                          query.season,
                          query.episode,
                        ])
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: busy ? null : search,
              icon: const Icon(Icons.search),
              label: Text(tr('Procurar')),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in subtitleLanguages.entries)
              FilterChip(
                label: Text(tr(e.value)),
                selected: languages.contains(e.key),
                onSelected: (on) => setState(
                  () => on ? languages.add(e.key) : languages.remove(e.key),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (final p in problems)
          Text(p, style: const TextStyle(color: Color(0xffff8a65))),
        if (busy) const LinearProgressIndicator(),
        Expanded(
          child: list == null
              ? Center(child: Text(tr('Escreva o título e procure.')))
              : list.isEmpty
              ? Center(child: Text(tr('Nenhuma legenda encontrada.')))
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final r = list[i];
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        r.exactMatch
                            ? Icons.verified
                            : Icons.subtitles_outlined,
                        color: r.exactMatch ? const Color(0xff4caf50) : null,
                      ),
                      title: Text(
                        r.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          if (r.exactMatch) tr('Sincronizada com este vídeo'),
                          r.language,
                          r.provider.name,
                          if (r.downloads > 0) '${r.downloads} descargas',
                        ].where((s) => s.isNotEmpty).join('   '),
                      ),
                      onTap: busy ? null : () => pick(r),
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720, maxHeight: 640),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Procurar legendas'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (!loading && !editingKeys)
                  TextButton.icon(
                    onPressed: () => setState(() => editingKeys = true),
                    icon: const Icon(Icons.key, size: 18),
                    label: Text(tr('Chaves')),
                  ),
                IconButton(
                  tooltip: tr('Fechar'),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : editingKeys
                  ? SingleChildScrollView(child: keysForm())
                  : searchForm(),
            ),
          ],
        ),
      ),
    ),
  );
}
