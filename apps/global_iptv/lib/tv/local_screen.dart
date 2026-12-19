import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/downloads.dart' show formatBytes;
import '../core/local_library.dart';
import '../core/m3u.dart';
import '../l10n/strings.dart';
import 'home_widgets.dart';

/// Abre o leitor com [entries] a começar em [index] (episódios seguidos).
typedef PlayLocal =
    void Function(BuildContext context, List<PlaylistEntry> entries, int index);

/// Línguas das legendas de um vídeo, para mostrar no cartão ("PT · EN").
String subtitleSummary(List<LocalSubtitle> subs) {
  final codes = <String>{
    for (final s in subs)
      if (s.language != null) s.language!.split('-').first.toUpperCase(),
  };
  if (codes.isEmpty) return subs.isEmpty ? '' : tr('legendas');
  return codes.join(' · ');
}

String _join(List<String?> parts) =>
    parts.where((s) => s != null && s.isNotEmpty).join(' · ');

/// "Conteúdo local": filmes, séries e documentários de discos, pens e
/// cartões SD ligados a este aparelho.
class LocalLibraryScreen extends StatefulWidget {
  const LocalLibraryScreen({super.key, required this.onPlay, this.library});
  final PlayLocal onPlay;
  final LocalLibrary? library;

  @override
  State<LocalLibraryScreen> createState() => LocalLibraryScreenState();
}

class LocalLibraryScreenState extends State<LocalLibraryScreen>
    with WidgetsBindingObserver {
  LocalLibrary get lib => widget.library ?? localLibrary;
  bool access = true;
  List<LocalVolume> volumes = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Ao voltar das definições do Android (acesso) ou com um disco novo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  Future<void> refresh() async {
    await lib.load();
    final ok = await lib.hasStorageAccess();
    final found = ok ? await lib.volumes() : const <LocalVolume>[];
    await lib.refreshAvailability();
    if (!mounted) return;
    setState(() {
      access = ok;
      volumes = found;
    });
  }

  // --- Adicionar ---

  Future<void> add() async {
    if (!access) {
      await lib.requestStorageAccess();
      return;
    }
    final desktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Adicionar conteúdo')),
        children: [
          _option(
            context,
            'pasta',
            Icons.folder_open,
            tr('Uma pasta'),
            tr('Filmes, séries ou documentários dentro dela'),
            autofocus: true,
          ),
          _option(
            context,
            'disco',
            Icons.storage,
            tr('Um disco, pen ou cartão SD inteiro'),
            tr('A app procura em todas as pastas'),
          ),
          _option(
            context,
            'ficheiros',
            Icons.video_file_outlined,
            tr('Ficheiros soltos'),
            tr('Escolher um ou mais vídeos'),
          ),
          if (desktop)
            _option(
              context,
              'sistema',
              Icons.drive_folder_upload_outlined,
              tr('Pasta pelo seletor do sistema'),
              null,
            ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'pasta':
        final path = await showFolderBrowser(context, volumes: volumes);
        if (path != null) await addPath(path);
      case 'disco':
        final volume = await pickVolume();
        if (volume != null) await addPath(volume.path, kind: LocalKind.auto);
      case 'ficheiros':
        await addFiles();
      case 'sistema':
        String? path;
        try {
          // Só no PC, onde o caminho é sempre legível.
          // ignore: deprecated_member_use
          path = await FilePicker.getDirectoryPath(
            dialogTitle: tr('Escolher pasta'),
          );
        } catch (_) {}
        if (path != null) await addPath(path);
    }
  }

  Widget _option(
    BuildContext context,
    String value,
    IconData icon,
    String title,
    String? subtitle, {
    bool autofocus = false,
  }) => ListTile(
    key: ValueKey('local-opcao-$value'),
    autofocus: autofocus,
    leading: Icon(icon),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle),
    onTap: () => Navigator.pop(context, value),
  );

  Future<LocalVolume?> pickVolume() async {
    final list = volumes.isEmpty ? await lib.volumes() : volumes;
    if (!mounted) return null;
    if (list.isEmpty) {
      showMessage(tr('Não encontrei discos ligados a este aparelho.'));
      return null;
    }
    return showDialog<LocalVolume>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Escolher disco')),
        children: [
          for (final (i, v) in list.indexed)
            ListTile(
              key: ValueKey('local-disco-$i'),
              autofocus: i == 0,
              leading: Icon(v.removable ? Icons.usb : Icons.storage),
              title: Text(tr(v.label)),
              subtitle: Text(v.path),
              onTap: () => Navigator.pop(context, v),
            ),
        ],
      ),
    );
  }

  Future<void> addFiles() async {
    List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        dialogTitle: tr('Escolher vídeos'),
        type: FileType.video,
      );
    } catch (_) {
      files = const [];
    }
    final paths = [
      for (final f in files)
        if (f.path != null && isVideoFile(f.path!)) f.path!,
    ];
    if (paths.isEmpty) return;
    final kind = await pickKind();
    if (kind == null) return;
    for (final p in paths) {
      await lib.addSource(p, kind);
    }
    showAdded();
  }

  Future<void> addPath(String path, {LocalKind? kind}) async {
    final chosen = kind ?? await pickKind();
    if (chosen == null) return;
    await lib.addSource(path, chosen);
    showAdded();
  }

  void showAdded() {
    if (!mounted) return;
    final n = lib.catalog.videoCount;
    showMessage(tr('Conteúdo local: {0} vídeos.', [n]));
  }

  Future<LocalKind?> pickKind() => showDialog<LocalKind>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(tr('O que tem esta pasta?')),
      children: [
        for (final k in LocalKind.values)
          ListTile(
            key: ValueKey('local-tipo-${k.name}'),
            autofocus: k == LocalKind.auto,
            leading: Icon(switch (k) {
              LocalKind.auto => Icons.auto_awesome,
              LocalKind.movies => Icons.movie_outlined,
              LocalKind.series => Icons.video_library_outlined,
              LocalKind.documentaries => Icons.public,
            }),
            title: Text(tr(k.label)),
            subtitle: k == LocalKind.auto
                ? Text(tr('A app separa filmes, séries e documentários'))
                : null,
            onTap: () => Navigator.pop(context, k),
          ),
      ],
    ),
  );

  void showMessage(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  // --- Tocar ---

  Future<void> openMovie(LocalMovie movie) async {
    var video = movie.versions.first;
    if (movie.versions.length > 1) {
      final picked = await showDialog<LocalVideo>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(movie.displayTitle),
          children: [
            for (final (i, v) in movie.versions.indexed)
              ListTile(
                key: ValueKey('local-versao-$i'),
                autofocus: i == 0,
                leading: const Icon(Icons.play_arrow),
                title: Text(
                  v.label ??
                      contextFor(v.path).basenameWithoutExtension(v.path),
                ),
                subtitle: Text(
                  _join([
                    formatBytes(v.file.size),
                    subtitleSummary(v.file.subtitles),
                  ]),
                ),
                onTap: () => Navigator.pop(context, v),
              ),
          ],
        ),
      );
      if (picked == null) return;
      video = picked;
    }
    if (!mounted) return;
    widget.onPlay(context, [localEntry(movie.displayTitle, video.path)], 0);
  }

  void openShow(LocalShow show) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => LocalShowScreen(show: show, onPlay: widget.onPlay),
    ),
  );

  void openAll(String title, List<LocalMovie> movies, List<LocalShow> shows) =>
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => LocalGridScreen(
            title: title,
            tiles: [
              for (final s in shows) showTile(s, wide: true),
              for (final m in movies) movieTile(m, wide: true),
            ],
          ),
        ),
      );

  Widget movieTile(LocalMovie m, {bool wide = false}) {
    final v = m.versions.first;
    return HomeTile(
      key: ValueKey('local-filme-${m.key}'),
      width: wide ? double.infinity : 220,
      title: m.title,
      subtitle: _join([
        m.year?.toString(),
        if (m.versions.length > 1)
          tr('{0} versões', [m.versions.length])
        else
          v.label,
        subtitleSummary(v.file.subtitles),
      ]),
      icon: m.documentary ? Icons.public : Icons.movie_outlined,
      onPressed: () => unawaited(openMovie(m)),
    );
  }

  Widget showTile(LocalShow s, {bool wide = false}) => HomeTile(
    key: ValueKey('local-serie-${s.key}'),
    width: wide ? double.infinity : 220,
    title: s.title,
    subtitle: _join([
      s.year?.toString(),
      s.seasons.length > 1
          ? tr('{0} temporadas', [s.seasons.where((n) => n > 0).length])
          : null,
      tr('{0} episódios', [s.episodes.length]),
    ]),
    icon: s.documentary ? Icons.public : Icons.video_library_outlined,
    accent: const Color(0xffff9800),
    onPressed: () => openShow(s),
  );

  Widget row(String title, List<LocalMovie> movies, List<LocalShow> shows) {
    final tiles = [
      for (final s in shows) showTile(s),
      for (final m in movies) movieTile(m),
    ];
    return HomeRow(
      title: '${tr(title)} (${tiles.length})',
      action: tiles.length > 6
          ? TextButton(
              key: ValueKey('local-ver-tudo-$title'),
              onPressed: () => openAll(tr(title), movies, shows),
              child: Text(tr('Ver tudo')),
            )
          : null,
      children: tiles,
    );
  }

  // --- Fontes ---

  Widget sourceTile(LocalSource s) {
    final available = lib.isAvailable(s.id);
    final scanned = lib.scannedAt(s.id);
    return ListTile(
      key: ValueKey('local-fonte-${s.id}'),
      leading: Icon(
        available ? Icons.folder : Icons.usb_off,
        color: available ? null : Colors.white38,
      ),
      title: Text(s.name),
      subtitle: Text(
        _join([
          s.path,
          tr(s.kind.label),
          available
              ? tr('{0} vídeos', [lib.videosIn(s.id)])
              : tr('Disco desligado'),
          if (scanned != null && available)
            tr('lido às {0}', [
              '${scanned.hour.toString().padLeft(2, '0')}:'
                  '${scanned.minute.toString().padLeft(2, '0')}',
            ]),
        ]),
      ),
      trailing: PopupMenuButton<String>(
        key: ValueKey('local-fonte-menu-${s.id}'),
        tooltip: tr('Opções'),
        onSelected: (action) async {
          switch (action) {
            case 'ler':
              await lib.rescan(only: s.id);
            case 'remover':
              await lib.removeSource(s.id);
            default:
              await lib.setKind(s.id, LocalKind.byName(action));
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(value: 'ler', child: Text(tr('Ler de novo'))),
          for (final k in LocalKind.values)
            CheckedPopupMenuItem(
              value: k.name,
              checked: s.kind == k,
              child: Text(tr(k.label)),
            ),
          PopupMenuItem(
            value: 'remover',
            child: Text(tr('Tirar da biblioteca')),
          ),
        ],
      ),
    );
  }

  Widget accessCard() => Card(
    key: const Key('local-acesso'),
    color: const Color(0xff2a2140),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'A app precisa de autorização para ler discos, pens e cartões SD.',
            ),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'Toque em "Dar acesso" e ative "Permitir acesso a todos os ficheiros" para a GLOBAL IPTV. Depois volte aqui.',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('local-dar-acesso'),
            autofocus: true,
            onPressed: () => unawaited(lib.requestStorageAccess()),
            icon: const Icon(Icons.lock_open),
            label: Text(tr('Dar acesso')),
          ),
        ],
      ),
    ),
  );

  Widget emptyState() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Column(
      children: [
        const Icon(Icons.sd_storage_outlined, size: 64, color: Colors.white38),
        const SizedBox(height: 12),
        Text(
          tr(
            'Ligue um disco, uma pen ou um cartão SD e adicione as pastas com filmes, séries ou documentários.',
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('local-adicionar-vazio'),
          autofocus: access,
          onPressed: () => unawaited(add()),
          icon: const Icon(Icons.add),
          label: Text(tr('Adicionar conteúdo')),
        ),
        if (volumes.any((v) => v.removable)) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final v in volumes.where((v) => v.removable))
                ActionChip(
                  avatar: const Icon(Icons.usb, size: 18),
                  label: Text(tr('Usar {0}', [tr(v.label)])),
                  onPressed: () => unawaited(addPath(v.path)),
                ),
            ],
          ),
        ],
      ],
    ),
  );

  Widget scanning(ScanProgress p) => Padding(
    key: const Key('local-a-ler'),
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            tr('A ler {0}: {1} vídeos em {2} pastas', [
              p.source,
              p.videos,
              p.folders,
            ]),
          ),
        ),
        TextButton(onPressed: lib.cancelScan, child: Text(tr('Parar'))),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([lib, lib.progress]),
    builder: (context, _) {
      final c = lib.catalog;
      final progress = lib.progress.value;
      final docs = (c.documentaryFilms, c.documentarySeries);
      return Scaffold(
        appBar: AppBar(
          title: Text(tr('Conteúdo local')),
          actions: [
            if (lib.hasSources)
              IconButton(
                key: const Key('local-atualizar'),
                tooltip: tr('Ler de novo'),
                onPressed: progress == null
                    ? () => unawaited(lib.rescan())
                    : null,
                icon: const Icon(Icons.refresh),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                key: const Key('local-adicionar'),
                onPressed: () => unawaited(add()),
                icon: const Icon(Icons.add),
                label: Text(tr('Adicionar')),
              ),
            ),
          ],
        ),
        body: ListView(
          padding: homeSafePaddingOf(context),
          children: [
            if (!access) accessCard(),
            ?(progress == null ? null : scanning(progress)),
            if (!lib.hasSources)
              emptyState()
            else ...[
              if (c.isEmpty && progress == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    tr(
                      'Não há vídeos nas pastas escolhidas, ou o disco está desligado.',
                    ),
                  ),
                ),
              if (c.films.isNotEmpty) row('Filmes', c.films, const []),
              if (c.series.isNotEmpty) row('Séries', const [], c.series),
              if (docs.$1.isNotEmpty || docs.$2.isNotEmpty)
                row('Documentários', docs.$1, docs.$2),
              const SizedBox(height: 24),
              Text(
                tr('Pastas e discos'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final s in lib.sources) sourceTile(s),
            ],
          ],
        ),
      );
    },
  );
}

/// Todos os títulos de uma fila, em grelha.
class LocalGridScreen extends StatelessWidget {
  const LocalGridScreen({super.key, required this.title, required this.tiles});
  final String title;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = (width / 240).floor().clamp(2, 8);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: GridView.count(
        padding: homeSafePaddingOf(context),
        crossAxisCount: columns,
        childAspectRatio: 196 / 130,
        children: tiles,
      ),
    );
  }
}

/// Temporadas e episódios de uma série do conteúdo local.
class LocalShowScreen extends StatefulWidget {
  const LocalShowScreen({super.key, required this.show, required this.onPlay});
  final LocalShow show;
  final PlayLocal onPlay;

  @override
  State<LocalShowScreen> createState() => _LocalShowScreenState();
}

class _LocalShowScreenState extends State<LocalShowScreen> {
  late int season = widget.show.seasons.first;

  String seasonName(int n) =>
      n == 0 ? tr('Especiais') : tr('Temporada {0}', [n]);

  @override
  Widget build(BuildContext context) {
    final show = widget.show;
    final all = show.ordered;
    final shown = all.where((e) => e.season == season).toList();
    return Scaffold(
      appBar: AppBar(title: Text(show.displayTitle)),
      body: ListView(
        padding: homeSafePaddingOf(context),
        children: [
          if (show.seasons.length > 1)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in show.seasons)
                  ChoiceChip(
                    key: ValueKey('local-temporada-$n'),
                    label: Text(seasonName(n)),
                    selected: n == season,
                    onSelected: (_) => setState(() => season = n),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          for (final (i, e) in shown.indexed)
            ListTile(
              key: ValueKey(
                'local-episodio-${e.code}-${e.video.path.hashCode}',
              ),
              autofocus: i == 0,
              leading: CircleAvatar(
                backgroundColor: const Color(0xff222b45),
                child: Text(
                  e.episode == 0 ? '–' : '${e.episode}',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              title: Text(
                e.title.isEmpty || e.title == e.code
                    ? tr('Episódio {0}', [e.episode])
                    : e.title,
              ),
              subtitle: Text(
                _join([
                  e.code,
                  formatBytes(e.video.file.size),
                  subtitleSummary(e.video.file.subtitles),
                ]),
              ),
              trailing: const Icon(Icons.play_arrow),
              onTap: () => widget.onPlay(context, [
                for (final x in all)
                  localEntry(
                    '${show.title} ${x.code}'
                    '${x.title.isEmpty ? '' : ' · ${x.title}'}',
                    x.video.path,
                  ),
              ], all.indexOf(e)),
            ),
        ],
      ),
    );
  }
}

/// Navegador de pastas que funciona com o comando da TV (o seletor do
/// sistema não existe em muitas boxes). Devolve a pasta escolhida.
Future<String?> showFolderBrowser(
  BuildContext context, {
  required List<LocalVolume> volumes,
}) => showDialog<String>(
  context: context,
  builder: (_) => FolderBrowser(volumes: volumes),
);

class FolderBrowser extends StatefulWidget {
  const FolderBrowser({super.key, required this.volumes, this.start});
  final List<LocalVolume> volumes;
  final String? start;

  @override
  State<FolderBrowser> createState() => _FolderBrowserState();
}

class _FolderBrowserState extends State<FolderBrowser> {
  String? path;
  List<String> folders = const [];
  int videos = 0;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.start != null) unawaited(open(widget.start));
  }

  Future<void> open(String? next) async {
    setState(() {
      path = next;
      loading = next != null;
      folders = const [];
      videos = 0;
    });
    if (next == null) return;
    final found = <String>[];
    var v = 0;
    try {
      await for (final e in Directory(next).list(followLinks: false)) {
        final name = contextFor(e.path).basename(e.path);
        if (e is Directory && !isSkippedFolder(name)) {
          found.add(e.path);
        } else if (e is File && isVideoFile(e.path)) {
          v++;
        }
      }
    } catch (_) {}
    found.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (!mounted || path != next) return;
    setState(() {
      folders = found;
      videos = v;
      loading = false;
    });
  }

  String? get parent {
    final current = path;
    if (current == null) return null;
    if (widget.volumes.any((v) => v.path == current)) return null;
    final ctx = contextFor(current);
    final up = ctx.dirname(current);
    return up == current ? null : up;
  }

  @override
  Widget build(BuildContext context) {
    final current = path;
    final size = MediaQuery.sizeOf(context);
    return AlertDialog(
      title: Text(current ?? tr('Escolher pasta')),
      content: SizedBox(
        width: size.width.clamp(280, 640).toDouble(),
        height: size.height * 0.6,
        child: current == null
            ? ListView(
                children: [
                  for (final (i, v) in widget.volumes.indexed)
                    ListTile(
                      key: ValueKey('local-raiz-$i'),
                      autofocus: i == 0,
                      leading: Icon(v.removable ? Icons.usb : Icons.storage),
                      title: Text(tr(v.label)),
                      subtitle: Text(v.path),
                      onTap: () => unawaited(open(v.path)),
                    ),
                  if (widget.volumes.isEmpty)
                    Text(tr('Não encontrei discos ligados a este aparelho.')),
                ],
              )
            : loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                children: [
                  ListTile(
                    key: const Key('local-pasta-acima'),
                    leading: const Icon(Icons.arrow_upward),
                    title: Text(tr('Voltar')),
                    onTap: () => unawaited(open(parent)),
                  ),
                  for (final (i, f) in folders.indexed)
                    ListTile(
                      key: ValueKey('local-pasta-$i'),
                      autofocus: i == 0,
                      leading: const Icon(Icons.folder),
                      title: Text(contextFor(f).basename(f)),
                      onTap: () => unawaited(open(f)),
                    ),
                  if (videos > 0)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(tr('{0} vídeos nesta pasta', [videos])),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancelar')),
        ),
        if (current != null)
          FilledButton(
            key: const Key('local-usar-pasta'),
            onPressed: () => Navigator.pop(context, current),
            child: Text(tr('Adicionar esta pasta')),
          ),
      ],
    );
  }
}
