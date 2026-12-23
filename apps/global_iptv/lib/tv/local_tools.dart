import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/downloads.dart' show formatBytes;
import '../core/local_library.dart';
import '../l10n/strings.dart';
import '../subtitles/movie_hash.dart';
import '../subtitles/subtitle_file.dart';
import '../subtitles/subtitle_providers.dart';
import '../subtitles/subtitle_search.dart';
import '../subtitles/subtitle_settings.dart';

String _join(List<String?> parts) =>
    parts.where((s) => s != null && s.isNotEmpty).join('   ');

/// Pede confirmação antes de mexer em ficheiros do disco.
Future<bool> confirmDisk(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            key: const Key('local-confirmar'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

// --- Duplicados e espaço ---

/// Filmes com várias versões e episódios repetidos: mostra a melhor (fica)
/// e as outras, com o tamanho, para libertar espaço.
class LocalDuplicatesScreen extends StatelessWidget {
  const LocalDuplicatesScreen({super.key, this.library});
  final LocalLibrary? library;

  LocalLibrary get lib => library ?? localLibrary;

  Future<void> delete(BuildContext context, LocalVideo v) async {
    final name = contextFor(v.path).basename(v.path);
    final ok = await confirmDisk(
      context,
      title: tr('Apagar do disco?'),
      message: tr(
        '"{0}" ({1}) vai ser apagado do disco, com as legendas e a capa com o mesmo nome. Não dá para desfazer.',
        [name, formatBytes(v.file.size)],
      ),
      action: tr('Apagar'),
    );
    if (!ok || !context.mounted) return;
    try {
      final freed = await lib.deleteVideo(v.path);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Libertado: {0}', [formatBytes(freed)]))),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Não consegui apagar (disco só de leitura?).')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: lib,
    builder: (context, _) {
      final groups = [
        for (final g in findDuplicates(lib.catalog))
          if (!g.title.adult) g,
      ];
      final total = groups.fold(0, (n, g) => n + g.extraBytes);
      return Scaffold(
        appBar: AppBar(title: Text(tr('Duplicados e espaço'))),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              groups.isEmpty
                  ? tr('Não há filmes nem episódios repetidos.')
                  : tr('{0} títulos repetidos. Pode libertar até {1}.', [
                      groups.length,
                      formatBytes(total),
                    ]),
              key: const Key('local-duplicados-resumo'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            for (final (i, g) in groups.indexed)
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        title: Text(
                          g.title.displayTitle,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          tr('Fica: {0}', [
                            _join([
                              g.keep.file.quality.label,
                              formatBytes(g.keep.file.size),
                              contextFor(g.keep.path).basename(g.keep.path),
                            ]),
                          ]),
                        ),
                        leading: const Icon(
                          Icons.star,
                          color: Color(0xfff59942),
                        ),
                      ),
                      for (final (j, v) in g.extra.indexed)
                        ListTile(
                          key: ValueKey('local-duplicado-$i-$j'),
                          leading: const Icon(Icons.content_copy),
                          title: Text(
                            contextFor(v.path).basename(v.path),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            _join([
                              v.file.quality.details,
                              formatBytes(v.file.size),
                              contextFor(v.path).dirname(v.path),
                            ]),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: TextButton.icon(
                            key: ValueKey('local-apagar-$i-$j'),
                            onPressed: () => unawaited(delete(context, v)),
                            icon: const Icon(Icons.delete_outline),
                            label: Text(tr('Apagar')),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

// --- Arrumar nomes ---

/// Propõe "Título (Ano)/Título (Ano).mkv" para os filmes e só renomeia os
/// que o utilizador deixar marcados, depois de confirmar.
class LocalRenameScreen extends StatefulWidget {
  const LocalRenameScreen({super.key, this.library});
  final LocalLibrary? library;

  @override
  State<LocalRenameScreen> createState() => _LocalRenameScreenState();
}

class _LocalRenameScreenState extends State<LocalRenameScreen> {
  LocalLibrary get lib => widget.library ?? localLibrary;
  late List<RenamePlan> plans = lib.renamePlans();
  late final chosen = <int>{for (var i = 0; i < plans.length; i++) i};
  bool working = false;

  Future<void> apply() async {
    final steps = [for (final i in chosen) ...plans[i].steps];
    if (steps.isEmpty) return;
    final ok = await confirmDisk(
      context,
      title: tr('Renomear {0} títulos?', [chosen.length]),
      message: tr(
        'A app muda os nomes de {0} ficheiros e pastas no disco. Os vídeos não são alterados. Outras apps que usem estes caminhos deixam de os encontrar.',
        [steps.length],
      ),
      action: tr('Renomear'),
    );
    if (!ok || !mounted) return;
    setState(() => working = true);
    final errors = await lib.applyRenames(steps);
    if (!mounted) return;
    setState(() {
      working = false;
      plans = lib.renamePlans();
      chosen
        ..clear()
        ..addAll([for (var i = 0; i < plans.length; i++) i]);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          errors.isEmpty
              ? tr('Nomes arrumados.')
              : tr(
                  '{0} não foram renomeados (já existe um com esse nome ou o disco não deixa).',
                  [errors.length],
                ),
        ),
      ),
    );
  }

  String short(String path) => contextFor(path).basename(path);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tr('Arrumar nomes')),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: FilledButton.icon(
            key: const Key('local-renomear'),
            onPressed: working || chosen.isEmpty
                ? null
                : () => unawaited(apply()),
            icon: const Icon(Icons.drive_file_rename_outline),
            label: Text(tr('Renomear ({0})', [chosen.length])),
          ),
        ),
      ],
    ),
    body: working
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                plans.isEmpty
                    ? tr('Os nomes dos filmes já estão arrumados.')
                    : tr(
                        'Nomes propostos no formato "Título (Ano)", que qualquer leitor (Plex, Jellyfin, Kodi) reconhece. Desmarque o que não quiser mudar.',
                      ),
              ),
              const SizedBox(height: 12),
              for (final (i, plan) in plans.indexed)
                CheckboxListTile(
                  key: ValueKey('local-renomear-$i'),
                  value: chosen.contains(i),
                  onChanged: (v) => setState(
                    () => v == true ? chosen.add(i) : chosen.remove(i),
                  ),
                  title: Text(plan.title.displayTitle),
                  subtitle: Text(
                    [
                      for (final s in plan.steps)
                        '${s.isFolder ? tr('Pasta: ') : ''}${short(s.from)}  →  ${short(s.to)}',
                    ].join('\n'),
                  ),
                ),
            ],
          ),
  );
}

// --- Legendas em falta ---

/// Vídeo sem legenda na língua preferida.
class MissingSubtitle {
  const MissingSubtitle(this.title, this.video, {this.episode});
  final LocalTitle title;
  final LocalVideo video;
  final LocalEpisode? episode;

  String get label =>
      episode == null ? title.displayTitle : '${title.title} ${episode!.code}';

  SubtitleQuery query(List<String> languages, String? hash) => SubtitleQuery(
    title: title.title,
    year: title.year,
    season: episode?.season,
    episode: episode?.episode,
    languages: languages,
    movieHash: hash,
  );
}

/// Vídeos (filmes, séries, documentários) sem legenda numa das [wanted].
List<MissingSubtitle> missingSubtitles(
  LocalCatalog catalog, {
  List<String> wanted = const ['pt', 'pt-BR'],
}) {
  bool has(LocalVideo v) =>
      v.file.subtitles.any((s) => wanted.contains(s.language));
  final out = <MissingSubtitle>[];
  for (final t in catalog.titles) {
    if (t.adult || t.category.isAudio) continue;
    if (t is LocalMovie) {
      if (!t.versions.any(has)) out.add(MissingSubtitle(t, t.versions.first));
    } else if (t is LocalShow) {
      for (final e in t.ordered) {
        if (!has(e.video)) out.add(MissingSubtitle(t, e.video, episode: e));
      }
    }
  }
  return out;
}

/// Código curto para o nome do ficheiro (`pt`, `pt-BR`, `en`).
String subtitleCode(String language) {
  final l = language.toLowerCase();
  if (l == 'pt-br' || l == 'pob' || l == 'pb') return 'pt-BR';
  if (l.startsWith('pt')) return 'pt';
  return l.split(RegExp('[-_]')).first;
}

/// Guarda a legenda ao lado do vídeo (`Filme.pt.srt`) e junta-a ao índice.
Future<String> saveSubtitleBeside(
  LocalLibrary lib,
  String video,
  SubtitleDocument doc, {
  String fallbackLanguage = 'pt',
}) async {
  final ctx = contextFor(video);
  final code = subtitleCode(
    doc.language.isEmpty ? fallbackLanguage : doc.language,
  );
  final base = ctx.join(
    ctx.dirname(video),
    ctx.basenameWithoutExtension(video),
  );
  var path = '$base.$code.srt';
  var n = 2;
  while (await File(path).exists()) {
    path = '$base.$code.$n.srt';
    n++;
  }
  await File(path).writeAsString(doc.toSrt());
  await lib.addSubtitle(video, parseSubtitle(path, suffix: '.$code'));
  return path;
}

class LocalSubtitlesScreen extends StatefulWidget {
  const LocalSubtitlesScreen({super.key, this.library, this.settings});
  final LocalLibrary? library;
  final SubtitleSettings? settings;

  @override
  State<LocalSubtitlesScreen> createState() => _LocalSubtitlesScreenState();
}

class _LocalSubtitlesScreenState extends State<LocalSubtitlesScreen> {
  LocalLibrary get lib => widget.library ?? localLibrary;
  SubtitleSettings get settings => widget.settings ?? subtitleSettings;
  String? status;
  bool running = false, stop = false;
  final failed = <String>{};

  List<String> get wanted =>
      appLanguage.value == 'en' ? const ['en'] : const ['pt', 'pt-BR'];

  Future<void> searchOne(MissingSubtitle m) async {
    final doc = await showSubtitleSearch(
      context,
      title: m.episode == null
          ? '${m.title.title}${m.title.year == null ? '' : ' (${m.title.year})'}'
          : '${m.title.title} ${m.episode!.code}',
      movieHash: osdbHashOfFile(m.video.path),
    );
    if (doc == null || !mounted) return;
    await save(m, doc);
  }

  Future<bool> save(MissingSubtitle m, SubtitleDocument doc) async {
    try {
      await saveSubtitleBeside(lib, m.video.path, doc);
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('Não consegui gravar a legenda nesta pasta.')),
          ),
        );
      }
      return false;
    }
  }

  /// Procura e grava a melhor legenda de cada vídeo, um de cada vez.
  Future<void> searchAll(List<MissingSubtitle> items) async {
    await settings.load();
    final providers = settings.providers();
    if (providers.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Ponha a chave do OpenSubtitles ou do SubDL em Definições > Legendas.',
            ),
          ),
        ),
      );
      return;
    }
    setState(() {
      running = true;
      stop = false;
    });
    var found = 0;
    for (final (i, m) in items.indexed) {
      if (stop || !mounted) break;
      setState(
        () => status = tr('A procurar {0} de {1}: {2}', [
          i + 1,
          items.length,
          m.label,
        ]),
      );
      String? hash;
      try {
        hash = await osdbHashOfFile(m.video.path);
      } catch (_) {}
      final results = <SubtitleResult>[];
      for (final p in providers) {
        try {
          results.addAll(await p.search(m.query(settings.languages, hash)));
        } catch (_) {}
      }
      int langRank(SubtitleResult r) {
        final i = settings.languages.indexOf(r.language.toLowerCase());
        return i < 0 ? 99 : i;
      }

      results.sort((a, b) {
        if (a.exactMatch != b.exactMatch) return a.exactMatch ? -1 : 1;
        final l = langRank(a).compareTo(langRank(b));
        return l != 0 ? l : b.downloads.compareTo(a.downloads);
      });
      final best = results.firstOrNull;
      if (best == null || langRank(best) == 99) {
        failed.add(m.video.path);
        continue;
      }
      try {
        final doc = await best.provider.download(best);
        if (await save(
          m,
          SubtitleDocument(
            cues: doc.cues,
            label: doc.label,
            language: doc.language.isEmpty ? best.language : doc.language,
          ),
        )) {
          found++;
        }
      } catch (_) {
        failed.add(m.video.path);
      }
    }
    if (!mounted) return;
    setState(() {
      running = false;
      status = tr('{0} legendas gravadas; {1} sem resultado.', [
        found,
        failed.length,
      ]);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: lib,
    builder: (context, _) {
      final items = missingSubtitles(lib.catalog, wanted: wanted);
      return Scaffold(
        appBar: AppBar(
          title: Text(tr('Legendas em falta')),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: running
                  ? TextButton(
                      onPressed: () => setState(() => stop = true),
                      child: Text(tr('Parar')),
                    )
                  : FilledButton.icon(
                      key: const Key('local-legendas-todas'),
                      onPressed: items.isEmpty
                          ? null
                          : () => unawaited(searchAll(items)),
                      icon: const Icon(Icons.subtitles),
                      label: Text(tr('Procurar todas')),
                    ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              items.isEmpty
                  ? tr('Todos os vídeos já têm legenda na sua língua.')
                  : tr('{0} vídeos sem legenda na sua língua.', [items.length]),
              key: const Key('local-legendas-resumo'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (status != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  if (running)
                    const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  Expanded(child: Text(status!)),
                ],
              ),
            ],
            const SizedBox(height: 8),
            for (final (i, m) in items.indexed)
              ListTile(
                key: ValueKey('local-sem-legenda-$i'),
                leading: Icon(
                  failed.contains(m.video.path)
                      ? Icons.error_outline
                      : Icons.subtitles_off_outlined,
                ),
                title: Text(m.label),
                subtitle: Text(
                  _join([
                    if (m.video.file.subtitles.isNotEmpty)
                      tr('tem: {0}', [
                        m.video.file.subtitles
                            .map((s) => s.language ?? '?')
                            .toSet()
                            .join(', '),
                      ]),
                    contextFor(m.video.path).basename(m.video.path),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: running ? null : () => unawaited(searchOne(m)),
                  child: Text(tr('Procurar')),
                ),
              ),
          ],
        ),
      );
    },
  );
}
