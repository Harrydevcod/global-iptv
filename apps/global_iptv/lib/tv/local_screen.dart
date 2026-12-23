import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import 'brand.dart';
import '../core/audio_session.dart';
import '../core/downloads.dart' show formatBytes;
import '../core/local_library.dart';
import '../core/local_metadata.dart';
import '../core/m3u.dart';
import '../core/parental.dart';
import '../core/profile_scope.dart';
import '../l10n/strings.dart';
import 'focus_visuals.dart' show tvAccent, tvFocusGlow;
import 'audio_player_screen.dart';
import 'home_widgets.dart';
import 'local_tools.dart';
import 'pin_dialog.dart';
import 'tv_navigation.dart' show tvFocusColor;
import 'year_filter.dart';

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
  return codes.join('   ');
}

String _join(List<String?> parts) =>
    parts.where((s) => s != null && s.isNotEmpty).join('   ');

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

  // Filtros e vista.
  LocalCategory? category;
  bool showAdult = false;
  String query = '';
  YearRange? years;
  String? genre, collection;
  String quality = '', subs = '', sort = 'az', state = '';
  bool reviewOnly = false;
  bool listView = false;
  final search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    search.dispose();
    super.dispose();
  }

  /// Capas, géneros e sinopses do TMDB (só com a chave do utilizador).
  Future<void> fetchCovers() async {
    if (widget.library != null) return;
    if (localMetadata.hasKey) {
      await localMetadata.fetchMissing(
        lib.catalog,
        onFound: lib.refreshCatalog,
      );
    }
    // O que ficou sem capa nem TMDB: imagem tirada do próprio vídeo.
    await lib.makeThumbs();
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
    unawaited(fetchCovers());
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
            tr('Filmes, séries, documentários, cursos ou audiolivros'),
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
            tr('Escolher um ou mais vídeos ou áudios'),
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
        type: FileType.any,
      );
    } catch (_) {
      files = const [];
    }
    final paths = [
      for (final f in files)
        if (f.path != null && isMediaFile(f.path!)) f.path!,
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
    unawaited(fetchCovers());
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
              LocalKind.courses => Icons.school_outlined,
              LocalKind.audiobooks => Icons.headphones_outlined,
              LocalKind.music => Icons.music_note_outlined,
              LocalKind.adult => Icons.lock_outline,
            }),
            title: Text(tr(k.label)),
            subtitle: k == LocalKind.auto
                ? Text(
                    tr(
                      'A app separa filmes, séries, documentários, cursos e audiolivros',
                    ),
                  )
                : k == LocalKind.adult
                ? Text(tr('Tudo fica escondido atrás do PIN'))
                : null,
            onTap: () => Navigator.pop(context, k),
          ),
      ],
    ),
  );

  void showMessage(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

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
              unawaited(fetchCovers());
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

  // --- Tocar ---

  /// Vídeos adultos nunca ficam em "Vistos recentemente" nem "Continuar".
  void play(
    BuildContext context,
    List<PlaylistEntry> entries,
    int index, {
    bool private = false,
  }) {
    if (private) {
      privateStreams.addAll(entries.map((e) => e.url.toString()));
    }
    // Música e audiolivros: leitor de áudio (continua ao navegar).
    if (entries.isNotEmpty &&
        entries.every(
          (e) => e.url.scheme == 'file' && isAudioFile(e.url.path),
        )) {
      unawaited(playAudio(context, entries, index));
      return;
    }
    widget.onPlay(context, entries, index);
  }

  Future<void> playAudio(
    BuildContext context,
    List<PlaylistEntry> entries,
    int index,
  ) async {
    final byPath = <String, (LocalTitle, LocalVideo, LocalEpisode?)>{};
    for (final t in lib.catalog.titles) {
      if (t is LocalShow) {
        for (final e in t.episodes) {
          byPath[e.video.path] = (t, e.video, e);
        }
      } else {
        for (final v in t.videos) {
          byPath[v.path] = (t, v, null);
        }
      }
    }
    final tracks = <AudioTrack>[];
    for (final e in entries) {
      final path = e.url.toFilePath(windows: Platform.isWindows);
      final found = byPath[path];
      final t = found?.$1;
      final v = found?.$2;
      tracks.add(
        AudioTrack(
          path: path,
          title: found?.$3?.title ?? t?.title ?? e.title,
          subtitle: t?.displayTitle ?? '',
          group: t?.title ?? '',
          cover:
              v?.file.poster ??
              (v == null ? null : lib.thumbs.pathOf(v.file)) ??
              t?.cover,
        ),
      );
    }
    final first = byPath[tracks[index].path];
    final book = first?.$1.category == LocalCategory.audiobook;
    var resume = Duration.zero;
    if (book) {
      final w = lib.watchOf(tracks[index].path);
      if (w != null && !w.done) resume = w.position;
    }
    await audioSession.playQueue(
      tracks,
      index,
      audiobook: book,
      resume: resume,
    );
    if (context.mounted) await NowPlayingScreen.open(context);
  }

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
                    v.file.quality.details,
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
    play(
      context,
      [localEntry(movie.displayTitle, video.path)],
      0,
      private: movie.adult,
    );
  }

  void openShow(LocalShow show) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => LocalShowScreen(
        show: show,
        library: lib,
        onPlay: (context, entries, index) =>
            play(context, entries, index, private: show.adult),
      ),
    ),
  );

  void openTitle(LocalTitle t) {
    if (t is LocalMovie) {
      unawaited(openMovie(t));
    } else if (t is LocalShow) {
      openShow(t);
    }
  }

  /// Opções de um título (toque longo, clique direito ou tecla Menu):
  /// corrigir o tipo, marcar como adulto, ver detalhes.
  Future<void> titleOptions(LocalTitle t) async {
    final override = lib.overrides[t.key];
    final q = t.quality;
    final watchedAll = lib.progressOf(t) >= 1;
    final action = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(t.displayTitle),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              _join([
                tr(t.category.label),
                if (!q.isEmpty) q.details,
                formatBytes(t.totalSize),
                if (t.subtitleLanguages.isNotEmpty)
                  tr('legendas: {0}', [
                    t.subtitleLanguages
                        .map((l) => l.split('-').first.toUpperCase())
                        .toSet()
                        .join(', '),
                  ]),
                if (t.collections.isNotEmpty) t.collections.join(', '),
              ]),
              style: const TextStyle(color: Color(0xffb2bfd2)),
            ),
          ),
          ListTile(
            key: const Key('local-titulo-ver'),
            autofocus: true,
            leading: const Icon(Icons.play_arrow),
            title: Text(tr('Ver')),
            onTap: () => Navigator.pop(context, 'ver'),
          ),
          ListTile(
            key: const Key('local-titulo-visto'),
            leading: Icon(watchedAll ? Icons.remove_done : Icons.done_all),
            title: Text(
              watchedAll ? tr('Marcar como por ver') : tr('Marcar como visto'),
            ),
            onTap: () => Navigator.pop(context, 'visto'),
          ),
          if (t.needsReview)
            ListTile(
              key: const Key('local-titulo-certo'),
              leading: const Icon(Icons.check_circle_outline),
              title: Text(tr('Está certo')),
              subtitle: Text(tr('Sai da lista "Por rever"')),
              onTap: () => Navigator.pop(context, 'certo'),
            ),
          if (localMetadata.hasKey && LocalMetadata.eligible(t))
            ListTile(
              key: const Key('local-titulo-tmdb'),
              leading: const Icon(Icons.image_search),
              title: Text(tr('Escolher no TMDB…')),
              subtitle: Text(tr('Capa, ano e sinopse certos')),
              onTap: () => Navigator.pop(context, 'tmdb'),
            ),
          ListTile(
            key: const Key('local-titulo-pasta'),
            leading: const Icon(Icons.drive_file_move_outline),
            title: Text(tr('Corrigir a pasta inteira…')),
            subtitle: Text(tr('Tipo ou adulto para todos os títulos da pasta')),
            onTap: () => Navigator.pop(context, 'pasta'),
          ),
          ListTile(
            key: const Key('local-titulo-juntar'),
            leading: const Icon(Icons.merge),
            title: Text(tr('Juntar com outro título…')),
            subtitle: Text(tr('O mesmo filme ou série noutra pasta')),
            onTap: () => Navigator.pop(context, 'juntar'),
          ),
          if (lib.videoFolders(t).length > 1)
            ListTile(
              key: const Key('local-titulo-separar'),
              leading: const Icon(Icons.call_split),
              title: Text(tr('Separar…')),
              subtitle: Text(tr('Tirar daqui os vídeos de uma pasta')),
              onTap: () => Navigator.pop(context, 'separar'),
            ),
          if (t.merged.isNotEmpty)
            ListTile(
              key: const Key('local-titulo-desfazer-juntar'),
              leading: const Icon(Icons.undo),
              title: Text(tr('Desfazer junção')),
              onTap: () => Navigator.pop(context, 'desjuntar'),
            ),
          if (t.isSplit)
            ListTile(
              key: const Key('local-titulo-desfazer-separar'),
              leading: const Icon(Icons.undo),
              title: Text(tr('Desfazer separação')),
              onTap: () => Navigator.pop(context, 'dessep'),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
            child: Text(
              tr('Mudar tipo'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          for (final c in LocalCategory.values)
            RadioMenuButton<LocalCategory>(
              key: ValueKey('local-tipo-titulo-${c.name}'),
              value: c,
              groupValue: t.category,
              onChanged: (_) => Navigator.pop(context, 'cat:${c.name}'),
              child: Text(tr(c.label)),
            ),
          const Divider(),
          ListTile(
            key: const Key('local-titulo-adulto'),
            leading: Icon(t.adult ? Icons.lock_open : Icons.lock_outline),
            title: Text(
              t.adult ? tr('Não é conteúdo adulto') : tr('Marcar como adulto'),
            ),
            subtitle: t.adult
                ? null
                : Text(
                    tr('Fica escondido atrás do PIN e fora do perfil Crianças'),
                  ),
            onTap: () => Navigator.pop(context, 'adulto'),
          ),
          if (override != null)
            ListTile(
              key: const Key('local-titulo-repor'),
              leading: const Icon(Icons.auto_awesome),
              title: Text(tr('Deixar a app decidir')),
              onTap: () => Navigator.pop(context, 'repor'),
            ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'ver') {
      openTitle(t);
    } else if (action == 'visto') {
      await lib.setWatched(t.videos.map((v) => v.path), !watchedAll);
    } else if (action == 'certo') {
      await lib.markReviewed(t.key);
    } else if (action == 'tmdb') {
      await chooseTmdb(t);
    } else if (action == 'pasta') {
      await folderRule(t);
    } else if (action == 'juntar') {
      await mergeWith(t);
    } else if (action == 'separar') {
      await splitTitle(t);
    } else if (action == 'desjuntar') {
      await lib.unmerge(t.key);
    } else if (action == 'dessep') {
      await lib.unsplit(t.key.substring('split:'.length));
    } else if (action == 'adulto') {
      await lib.setOverride(t.key, adult: !t.adult);
    } else if (action == 'repor') {
      await lib.clearOverride(t.key);
    } else if (action.startsWith('cat:')) {
      await lib.setOverride(
        t.key,
        category: LocalCategory.byName(action.substring(4)),
      );
    }
  }

  /// Junta outro título a este (fica este, com os vídeos dos dois).
  Future<void> mergeWith(LocalTitle t) async {
    final other = await showDialog<LocalTitle>(
      context: context,
      builder: (_) => MergePicker(
        title: t,
        candidates: [
          for (final x in lib.catalog.titles)
            if (!identical(x, t) && (t.adult || !x.adult)) x,
        ],
      ),
    );
    if (other == null || !mounted) return;
    await lib.mergeTitles(other.key, t.key);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('"{0}" juntado a "{1}".', [other.displayTitle, t.displayTitle]),
        ),
      ),
    );
  }

  /// Tira os vídeos de uma pasta para um título à parte.
  Future<void> splitTitle(LocalTitle t) async {
    final folders = lib.videoFolders(t);
    final folder = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Que pasta fica à parte?')),
        children: [
          for (final (i, f) in folders.indexed)
            ListTile(
              key: ValueKey('local-separar-pasta-$i'),
              autofocus: i == 0,
              leading: const Icon(Icons.folder),
              title: Text(contextFor(f).basename(f)),
              subtitle: Text(
                tr('{0} vídeos   {1}', [
                  t.videos
                      .where((v) => contextFor(v.path).dirname(v.path) == f)
                      .length,
                  f,
                ]),
              ),
              onTap: () => Navigator.pop(context, f),
            ),
        ],
      ),
    );
    if (folder == null || !mounted) return;
    final suggested = cleanName(contextFor(folder).basename(folder));
    final controller = TextEditingController(
      text: suggested.year == null
          ? suggested.title
          : '${suggested.title} (${suggested.year})',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Nome do novo título')),
        content: TextField(
          key: const Key('local-separar-nome'),
          controller: controller,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            key: const Key('local-separar-ok'),
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(tr('Separar')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || !mounted) return;
    await lib.splitFolder(folder, name);
  }

  /// Procura no TMDB e deixa escolher a capa certa (filme ou série).
  Future<void> chooseTmdb(LocalTitle t) async {
    final picked = await showDialog<TmdbInfo>(
      context: context,
      builder: (_) => TmdbPicker(title: t),
    );
    if (picked == null || !mounted) return;
    await localMetadata.choose(t, picked);
    await lib.markReviewed(t.key);
  }

  /// Regra para uma pasta inteira: escolhe a pasta e depois o que fazer.
  Future<void> folderRule(LocalTitle t) async {
    if (t.videos.isEmpty) return;
    final folders = lib.foldersOf(t.videos.first.path);
    final folder = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Que pasta?')),
        children: [
          for (final (i, f) in folders.indexed)
            ListTile(
              key: ValueKey('local-pasta-regra-$i'),
              autofocus: i == 0,
              leading: const Icon(Icons.folder),
              title: Text(contextFor(f).basename(f)),
              subtitle: Text(f),
              onTap: () => Navigator.pop(context, f),
            ),
        ],
      ),
    );
    if (folder == null || !mounted) return;
    final current = lib.folderRules[folder];
    final action = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(contextFor(folder).basename(folder)),
        children: [
          for (final c in LocalCategory.values)
            ListTile(
              key: ValueKey('local-regra-tipo-${c.name}'),
              autofocus: c == LocalCategory.film,
              leading: Icon(categoryIcon(c)),
              title: Text(
                c == LocalCategory.film || c == LocalCategory.series
                    ? tr('Filmes e séries normais')
                    : tr(c.label),
              ),
              selected: current?.category == c,
              onTap: () => Navigator.pop(context, 'cat:${c.name}'),
            ),
          const Divider(),
          ListTile(
            key: const Key('local-regra-adulto'),
            leading: const Icon(Icons.lock_outline),
            title: Text(tr('Tudo é conteúdo adulto')),
            selected: current?.adult == true,
            onTap: () => Navigator.pop(context, 'adulto'),
          ),
          ListTile(
            key: const Key('local-regra-nao-adulto'),
            leading: const Icon(Icons.lock_open),
            title: Text(tr('Nada é conteúdo adulto')),
            selected: current?.adult == false,
            onTap: () => Navigator.pop(context, 'nao-adulto'),
          ),
          if (current != null)
            ListTile(
              key: const Key('local-regra-apagar'),
              leading: const Icon(Icons.delete_outline),
              title: Text(tr('Apagar a regra desta pasta')),
              onTap: () => Navigator.pop(context, 'apagar'),
            ),
        ],
      ),
    );
    if (action == null) return;
    await lib.setFolderRule(folder, switch (action) {
      'adulto' => const TitleOverride(adult: true),
      'nao-adulto' => const TitleOverride(adult: false),
      'apagar' => null,
      _ => TitleOverride(category: LocalCategory.byName(action.substring(4))),
    });
    if (action == 'apagar') return;
    showMessage(
      tr('Regra aplicada a "{0}".', [contextFor(folder).basename(folder)]),
    );
  }

  Widget folderRuleTile(String folder, TitleOverride rule) => ListTile(
    key: ValueKey('local-regra-${folder.hashCode}'),
    leading: const Icon(Icons.rule_folder_outlined),
    title: Text(contextFor(folder).basename(folder)),
    subtitle: Text(
      _join([
        if (rule.category != null)
          rule.category == LocalCategory.film ||
                  rule.category == LocalCategory.series
              ? tr('Filmes e séries normais')
              : tr(rule.category!.label),
        if (rule.adult == true) tr('Tudo é conteúdo adulto'),
        if (rule.adult == false) tr('Nada é conteúdo adulto'),
        folder,
      ]),
    ),
    trailing: IconButton(
      tooltip: tr('Apagar a regra desta pasta'),
      onPressed: () => unawaited(lib.setFolderRule(folder, null)),
      icon: const Icon(Icons.delete_outline),
    ),
  );

  // --- Filtros ---

  Future<void> toggleAdult() async {
    if (showAdult) {
      setState(() => showAdult = false);
      return;
    }
    if (!parentalControl.loaded) await parentalControl.load();
    if (!mounted) return;
    if (parentalControl.hasPin && !parentalControl.sessionUnlocked) {
      final pin = await askPin(context, title: tr('PIN do controlo parental'));
      if (pin == null || !mounted) return;
      if (!parentalControl.unlock(pin)) {
        showMessage(tr('PIN errado.'));
        return;
      }
    } else if (!parentalControl.hasPin) {
      showMessage(
        tr(
          'Dica: defina um PIN em Definições > Controlo parental para proteger esta secção.',
        ),
      );
    }
    setState(() {
      showAdult = true;
      category = null;
    });
  }

  bool get filtering =>
      category != null ||
      showAdult ||
      query.trim().isNotEmpty ||
      years != null ||
      genre != null ||
      collection != null ||
      quality.isNotEmpty ||
      subs.isNotEmpty ||
      state.isNotEmpty ||
      reviewOnly;

  void clearFilters() => setState(() {
    category = null;
    showAdult = false;
    query = '';
    search.clear();
    years = null;
    genre = null;
    collection = null;
    quality = '';
    subs = '';
    state = '';
    reviewOnly = false;
  });

  static const _kidsGenres = {'Infantil', 'Animação', 'Família'};

  bool forKids(LocalTitle t) =>
      t.genres.any(_kidsGenres.contains) || t.collections.any(looksForKids);

  /// Títulos que este perfil pode ver (sem adultos; Crianças só infantis).
  List<LocalTitle> allowed(LocalCatalog c) => [
    for (final t in c.titles)
      if (kidsProfileActive
          ? !t.adult && forKids(t)
          : showAdult
          ? t.adult
          : !t.adult)
        t,
  ];

  List<LocalTitle> applyFilters(List<LocalTitle> base) {
    final q = query.trim().toLowerCase();
    final list = [
      for (final t in base)
        if ((category == null || t.category == category) &&
            (q.isEmpty || t.searchText.contains(q)) &&
            (years == null || (t.year != null && years!.matches(t.year!))) &&
            (genre == null || t.genres.contains(genre)) &&
            (collection == null || t.collections.contains(collection)) &&
            matchesQuality(t) &&
            matchesSubs(t) &&
            matchesState(t) &&
            (!reviewOnly || t.needsReview))
          t,
    ];
    switch (sort) {
      case 'ano':
        list.sort((a, b) => (b.year ?? 0).compareTo(a.year ?? 0));
      case 'recentes':
        list.sort((a, b) => b.added.compareTo(a.added));
      case 'tamanho':
        list.sort((a, b) => b.totalSize.compareTo(a.totalSize));
      case 'qualidade':
        list.sort(
          (a, b) => (b.quality.resolution?.index ?? -1).compareTo(
            a.quality.resolution?.index ?? -1,
          ),
        );
      default:
        list.sort((a, b) => naturalCompare(a.title, b.title));
    }
    return list;
  }

  bool matchesState(LocalTitle t) {
    if (state.isEmpty) return true;
    final p = lib.progressOf(t);
    return switch (state) {
      'porver' => p == 0,
      'ameio' => p > 0 && p < 1,
      'vistos' => p >= 1,
      _ => true,
    };
  }

  bool matchesQuality(LocalTitle t) {
    if (quality.isEmpty) return true;
    final q = t.quality;
    if (quality == 'hdr') return q.hdr || q.dolbyVision;
    if (quality == 'desconhecida') return q.resolution == null;
    return q.resolution?.name == quality;
  }

  bool matchesSubs(LocalTitle t) => switch (subs) {
    'com' => t.hasSubtitles,
    'sem' => !t.hasSubtitles,
    'pt' => t.subtitleLanguages.any((l) => l.startsWith('pt')),
    'en' => t.subtitleLanguages.contains('en'),
    _ => true,
  };

  Widget menuButton(
    String key,
    IconData icon,
    String label,
    String value,
    List<(String, String)> options,
    ValueChanged<String> onSelected,
  ) {
    final active = value.isNotEmpty;
    final current = options.where((o) => o.$1 == value).firstOrNull;
    return PopupMenuButton<String>(
      key: ValueKey(key),
      tooltip: label,
      initialValue: value,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final o in options)
          PopupMenuItem(
            key: ValueKey('$key-${o.$1.isEmpty ? 'todos' : o.$1}'),
            value: o.$1,
            child: Text(o.$2),
          ),
      ],
      child: Chip(
        avatar: Icon(icon, size: 18, color: active ? tvAccent : null),
        label: Text(
          active && current != null ? current.$2 : label,
          overflow: TextOverflow.ellipsis,
        ),
        side: BorderSide(color: active ? tvAccent : const Color(0x33ffffff)),
      ),
    );
  }

  Widget categoryChips(LocalCatalog c, List<LocalTitle> base) {
    final counts = <LocalCategory, int>{};
    for (final t in base) {
      counts[t.category] = (counts[t.category] ?? 0) + 1;
    }
    final adultCount = c.adultTitles.length;
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              key: const Key('local-cat-tudo'),
              label: Text(tr('Tudo')),
              selected: category == null && !showAdult,
              onSelected: (_) => setState(() {
                category = null;
                showAdult = false;
              }),
            ),
          ),
          for (final cat in LocalCategory.values)
            if ((counts[cat] ?? 0) > 0)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  key: ValueKey('local-cat-${cat.name}'),
                  avatar: Icon(categoryIcon(cat), size: 18),
                  label: Text('${tr(cat.label)} (${counts[cat]})'),
                  selected: category == cat,
                  onSelected: (on) =>
                      setState(() => category = on ? cat : null),
                ),
              ),
          if (base.any((t) => t.needsReview))
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                key: const Key('local-cat-rever'),
                avatar: const Icon(Icons.rule, size: 18),
                label: Text(
                  tr('Por rever ({0})', [
                    base.where((t) => t.needsReview).length,
                  ]),
                ),
                selected: reviewOnly,
                onSelected: (on) => setState(() => reviewOnly = on),
              ),
            ),
          if (!kidsProfileActive && adultCount > 0)
            ChoiceChip(
              key: const Key('local-cat-adultos'),
              avatar: Icon(
                showAdult ? Icons.lock_open : Icons.lock_outline,
                size: 18,
              ),
              label: Text(
                showAdult ? tr('Adultos ({0})', [adultCount]) : tr('Adultos'),
              ),
              selected: showAdult,
              onSelected: (_) => unawaited(toggleAdult()),
            ),
        ],
      ),
    );
  }

  Widget filterBar(List<LocalTitle> base) {
    final genres = {for (final t in base) ...t.genres}.toList()
      ..sort(naturalCompare);
    final collections = {for (final t in base) ...t.collections}.toList()
      ..sort(naturalCompare);
    final phone = MediaQuery.sizeOf(context).width < 600;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children:
            [
              SizedBox(
                width: phone ? double.infinity : 260,
                child: TextField(
                  key: const Key('local-pesquisa'),
                  controller: search,
                  onChanged: (v) => setState(() => query = v),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search),
                    hintText: tr('Procurar no conteúdo local'),
                    border: const OutlineInputBorder(),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() {
                              query = '';
                              search.clear();
                            }),
                          ),
                  ),
                ),
              ),
              YearFilterButton(
                value: years,
                onChanged: (r) => setState(() => years = r),
              ),
              if (genres.isNotEmpty)
                menuButton(
                  'local-filtro-genero',
                  Icons.theater_comedy_outlined,
                  tr('Género'),
                  genre ?? '',
                  [
                    ('', tr('Todos os géneros')),
                    for (final g in genres) (g, tr(g)),
                  ],
                  (v) => setState(() => genre = v.isEmpty ? null : v),
                ),
              menuButton(
                'local-filtro-qualidade',
                Icons.high_quality_outlined,
                tr('Qualidade'),
                quality,
                [
                  ('', tr('Todas as qualidades')),
                  ('uhd', '4K'),
                  ('fullHd', '1080p'),
                  ('hd', '720p'),
                  ('sd', 'SD'),
                  ('hdr', 'HDR / Dolby Vision'),
                  ('desconhecida', tr('Desconhecida')),
                ],
                (v) => setState(() => quality = v),
              ),
              if (collections.isNotEmpty)
                menuButton(
                  'local-filtro-pasta',
                  Icons.folder_outlined,
                  tr('Coleção'),
                  collection ?? '',
                  [
                    ('', tr('Todas as pastas')),
                    for (final c in collections) (c, c),
                  ],
                  (v) => setState(() => collection = v.isEmpty ? null : v),
                ),
              menuButton(
                'local-filtro-legendas',
                Icons.subtitles_outlined,
                tr('Legendas'),
                subs,
                [
                  ('', tr('Com ou sem legendas')),
                  ('com', tr('Com legendas')),
                  ('pt', tr('Legendas em português')),
                  ('en', tr('Legendas em inglês')),
                  ('sem', tr('Sem legendas')),
                ],
                (v) => setState(() => subs = v),
              ),
              menuButton(
                'local-filtro-estado',
                Icons.visibility_outlined,
                tr('Visto'),
                state,
                [
                  ('', tr('Vistos e por ver')),
                  ('porver', tr('Por ver')),
                  ('ameio', tr('A meio')),
                  ('vistos', tr('Vistos')),
                ],
                (v) => setState(() => state = v),
              ),
              menuButton(
                'local-ordenar',
                Icons.sort,
                tr('Ordenar'),
                sort == 'az' ? '' : sort,
                [
                  ('', tr('Título (A–Z)')),
                  ('ano', tr('Ano (mais recentes)')),
                  ('recentes', tr('Adicionados recentemente')),
                  ('qualidade', tr('Melhor qualidade')),
                  ('tamanho', tr('Maiores ficheiros')),
                ],
                (v) => setState(() => sort = v.isEmpty ? 'az' : v),
              ),
              IconButton(
                key: const Key('local-vista'),
                tooltip: listView ? tr('Mosaico') : tr('Lista'),
                onPressed: () => setState(() => listView = !listView),
                icon: Icon(listView ? Icons.grid_view : Icons.view_list),
              ),
              if (filtering)
                TextButton.icon(
                  key: const Key('local-limpar-filtros'),
                  onPressed: clearFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: Text(tr('Limpar filtros')),
                ),
            ],
      ),
    );
  }

  // --- Disposição ---

  Widget card(LocalTitle t, {double width = 150, bool autofocus = false}) =>
      LocalPosterCard(
        key: ValueKey('local-titulo-${t.key}'),
        title: t,
        progress: lib.progressOf(t),
        width: width,
        autofocus: autofocus,
        onTap: () => openTitle(t),
        onMenu: () => unawaited(titleOptions(t)),
      );

  Widget posterRow(
    String title,
    List<LocalTitle> items, {
    VoidCallback? onAll,
    String? id,
  }) {
    final audio = items.isNotEmpty && items.every((t) => t.category.isAudio);
    const width = 150.0;
    final height = (audio ? width : width * 1.5) + 70;
    return HomeRow(
      title: '$title (${items.length})',
      height: height,
      action: onAll == null || items.length <= 6
          ? null
          : TextButton(
              key: ValueKey('local-ver-tudo-${id ?? title}'),
              onPressed: onAll,
              child: Text(tr('Ver tudo')),
            ),
      children: [for (final t in items.take(40)) card(t, width: width)],
    );
  }

  /// Ecrã inicial do conteúdo local: recentes, um tipo por fila e as
  /// coleções (pastas) com mais títulos.
  List<Widget> browse(List<LocalTitle> base) {
    final rows = <Widget>[];
    final going = lib.continueWatching(base);
    if (going.isNotEmpty) {
      rows.add(posterRow(tr('Continuar a ver'), going, id: 'continuar'));
    }
    if (base.length > 8) {
      final recent = [...base]..sort((a, b) => b.added.compareTo(a.added));
      rows.add(
        posterRow(
          tr('Adicionados recentemente'),
          recent.take(20).toList(),
          id: 'recentes',
        ),
      );
    }
    for (final cat in LocalCategory.values) {
      final items = [
        for (final t in base)
          if (t.category == cat) t,
      ]..sort((a, b) => naturalCompare(a.title, b.title));
      if (items.isEmpty) continue;
      rows.add(
        posterRow(
          tr(cat.label),
          items,
          id: cat.name,
          onAll: () => setState(() => category = cat),
        ),
      );
    }
    final review = [
      for (final t in base)
        if (t.needsReview) t,
    ];
    if (review.isNotEmpty) {
      rows.add(
        posterRow(
          tr('Por rever'),
          review,
          id: 'rever',
          onAll: () => setState(() => reviewOnly = true),
        ),
      );
    }
    final byCollection = <String, List<LocalTitle>>{};
    for (final t in base) {
      for (final c in t.collections) {
        (byCollection[c] ??= []).add(t);
      }
    }
    final groups =
        byCollection.entries.where((e) => e.value.length >= 2).toList()
          ..sort((a, b) => b.value.length.compareTo(a.value.length));
    for (final g in groups.take(12)) {
      rows.add(
        posterRow(
          tr('Pasta: {0}', [g.key]),
          g.value..sort((a, b) => naturalCompare(a.title, b.title)),
          id: 'pasta-${g.key}',
          onAll: () => setState(() => collection = g.key),
        ),
      );
    }
    return rows;
  }

  Widget results(List<LocalTitle> list) {
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Center(child: Text(tr('Nada encontrado com estes filtros.'))),
      );
    }
    if (listView) {
      return Column(
        children: [
          for (final (i, t) in list.indexed)
            LocalTitleTile(
              key: ValueKey('local-linha-${t.key}'),
              title: t,
              autofocus: i == 0,
              onTap: () => openTitle(t),
              onMenu: () => unawaited(titleOptions(t)),
            ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final phone = box.maxWidth < 600;
        final width = phone ? (box.maxWidth - 12) / 3 : 162.0;
        return Wrap(
          children: [
            for (final (i, t) in list.indexed)
              card(t, width: width - 12, autofocus: i == 0),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([lib, lib.progress]),
    builder: (context, _) {
      final c = lib.catalog;
      final progress = lib.progress.value;
      final base = allowed(c);
      final shown = filtering ? applyFilters(base) : base;
      return Scaffold(
        bottomNavigationBar: const AudioMiniBar(),
        appBar: AppBar(
          title: Text(tr('Conteúdo local')),
          actions: [
            if (lib.hasSources)
              IconButton(
                key: const Key('local-atualizar'),
                tooltip: tr('Ler de novo'),
                onPressed: progress == null
                    ? () => unawaited(lib.rescan().then((_) => fetchCovers()))
                    : null,
                icon: const Icon(Icons.refresh),
              ),
            if (lib.hasSources)
              PopupMenuButton<int>(
                key: const Key('local-ferramentas'),
                tooltip: tr('Ferramentas'),
                icon: const Icon(Icons.handyman_outlined),
                onSelected: (i) {
                  final Widget page = switch (i) {
                    0 => LocalDuplicatesScreen(library: lib),
                    1 => LocalRenameScreen(library: lib),
                    _ => LocalSubtitlesScreen(library: lib),
                  };
                  unawaited(
                    Navigator.of(
                      context,
                    ).push(MaterialPageRoute<void>(builder: (_) => page)),
                  );
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    key: const Key('local-ferr-duplicados'),
                    value: 0,
                    child: ListTile(
                      leading: const Icon(Icons.copy_all_outlined),
                      title: Text(tr('Duplicados e espaço')),
                    ),
                  ),
                  PopupMenuItem(
                    key: const Key('local-ferr-nomes'),
                    value: 1,
                    child: ListTile(
                      leading: const Icon(Icons.drive_file_rename_outline),
                      title: Text(tr('Arrumar nomes')),
                    ),
                  ),
                  PopupMenuItem(
                    key: const Key('local-ferr-legendas'),
                    value: 2,
                    child: ListTile(
                      leading: const Icon(Icons.subtitles_outlined),
                      title: Text(tr('Legendas em falta')),
                    ),
                  ),
                ],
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
              if (!c.isEmpty) ...[
                categoryChips(c, showAdult ? allowed(c) : base),
                filterBar(base),
                if (filtering) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      tr('{0} títulos', [shown.length]),
                      key: const Key('local-contagem'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  results(shown),
                ] else
                  ...browse(base),
              ],
              const SizedBox(height: 24),
              Text(
                tr('Pastas e discos'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final s in lib.sources) sourceTile(s),
              if (lib.folderRules.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  tr('Regras de pastas'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final e in lib.folderRules.entries)
                  folderRuleTile(e.key, e.value),
              ],
            ],
          ],
        ),
      );
    },
  );
}

IconData categoryIcon(LocalCategory c) => switch (c) {
  LocalCategory.film => Icons.movie_outlined,
  LocalCategory.series => Icons.video_library_outlined,
  LocalCategory.documentary => Icons.public,
  LocalCategory.course => Icons.school_outlined,
  LocalCategory.audiobook => Icons.headphones_outlined,
  LocalCategory.music => Icons.music_note_outlined,
};

/// Linha de texto por baixo da capa: ano, qualidade, episódios.
String titleCaption(LocalTitle t) => _join([
  t.year?.toString(),
  if (t is LocalShow)
    switch (t.category) {
      LocalCategory.course => tr('{0} aulas', [t.episodes.length]),
      LocalCategory.audiobook ||
      LocalCategory.music => tr('{0} faixas', [t.episodes.length]),
      _ =>
        t.seasons.where((n) => n > 0).length > 1
            ? tr('{0} temporadas', [t.seasons.where((n) => n > 0).length])
            : tr('{0} episódios', [t.episodes.length]),
    }
  else if (t is LocalMovie && t.versions.length > 1)
    tr('{0} versões', [t.versions.length]),
]);

/// Capa de um título: imagem da pasta, do TMDB, ou uma capa gerada com
/// as cores tiradas do nome.
class LocalCover extends StatelessWidget {
  const LocalCover({super.key, required this.title});
  final LocalTitle title;

  Widget generated() {
    return Container(
      color: Brand.monogramFor(title.title),
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(categoryIcon(title.category), color: Colors.white70, size: 26),
          const Spacer(),
          Text(
            title.title,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 16,
              height: 1.15,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          if (title.year != null)
            Text(
              '${title.year}',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cover = title.cover;
    if (cover == null) return generated();
    if (cover.startsWith('http')) {
      return Image.network(
        cover,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => generated(),
      );
    }
    final image = Image.file(
      File(cover),
      fit: BoxFit.cover,
      cacheWidth: 360,
      errorBuilder: (_, _, _) => generated(),
    );
    if (cover != title.thumb) return image;
    // Imagem tirada do vídeo: não traz o nome, por isso vai escrito por cima.
    return Stack(
      fit: StackFit.expand,
      children: [
        image,
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0.45, 1],
              colors: [Colors.transparent, Color(0xe6000000)],
            ),
          ),
        ),
        Positioned(
          left: 8,
          right: 8,
          bottom: 8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              if (title.year != null)
                Text(
                  '${title.year}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Selo de qualidade no canto da capa ("4K HDR", "1080p").
class QualityTag extends StatelessWidget {
  const QualityTag(
    this.text, {
    super.key,
    this.color = const Color(0xcc000000),
  });
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      ),
    ),
  );
}

/// Cartão de capa (mosaico): foca com o comando, toque longo, clique
/// direito ou tecla Menu abrem as opções.
class LocalPosterCard extends StatefulWidget {
  const LocalPosterCard({
    super.key,
    required this.title,
    required this.onTap,
    required this.onMenu,
    this.width = 150,
    this.autofocus = false,
    this.progress = 0,
  });
  final LocalTitle title;
  final VoidCallback onTap, onMenu;
  final double width;

  /// 0–1 visto (barra por baixo da capa; 1 = visto, mostra ✓).
  final double progress;
  final bool autofocus;

  @override
  State<LocalPosterCard> createState() => _LocalPosterCardState();
}

class _LocalPosterCardState extends State<LocalPosterCard> {
  bool focused = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.title;
    final q = t.quality;
    final audio = t.category.isAudio;
    final w = widget.width;
    return Padding(
      padding: const EdgeInsets.all(6),
      child: SizedBox(
        width: w,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedScale(
              scale: focused ? 1.06 : 1,
              duration: const Duration(milliseconds: 120),
              child: Container(
                width: w,
                height: audio ? w : w * 1.5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: focused ? tvFocusGlow : null,
                  border: Border.all(
                    color: focused ? tvFocusColor : const Color(0x22ffffff),
                    width: focused ? 3 : 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Material(
                    color: const Color(0xff1e2a42),
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.contextMenu):
                            widget.onMenu,
                        const SingleActivator(LogicalKeyboardKey.keyI):
                            widget.onMenu,
                      },
                      child: InkWell(
                        autofocus: widget.autofocus,
                        onFocusChange: (v) => setState(() => focused = v),
                        onTap: widget.onTap,
                        onLongPress: widget.onMenu,
                        onSecondaryTap: widget.onMenu,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            LocalCover(title: t),
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (q.label.isNotEmpty)
                                    QualityTag(
                                      q.label,
                                      color: q.resolution == VideoResolution.uhd
                                          ? const Color(0xddf59942)
                                          : const Color(0xcc000000),
                                    ),
                                  if (t.hasSubtitles) ...[
                                    const SizedBox(height: 4),
                                    const QualityTag('CC'),
                                  ],
                                ],
                              ),
                            ),
                            if (t.adult)
                              const Positioned(
                                top: 6,
                                left: 6,
                                child: QualityTag(
                                  '18+',
                                  color: Color(0xddc62828),
                                ),
                              ),
                            if (widget.progress > 0 && widget.progress < 1)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: LinearProgressIndicator(
                                  value: widget.progress,
                                  minHeight: 4,
                                  color: tvAccent,
                                  backgroundColor: const Color(0x66000000),
                                ),
                              ),
                            if (widget.progress >= 1)
                              const Positioned(
                                bottom: 6,
                                right: 6,
                                child: QualityTag(
                                  '✓',
                                  color: Color(0xdd2e7d32),
                                ),
                              ),
                            if (t.rating != null && t.rating! > 0)
                              Positioned(
                                bottom: 6,
                                left: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xcc000000),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: RatingText(t.rating!, size: 11),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              t.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              titleCaption(t),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Color(0xffb2bfd2)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Vista em lista: capa pequena, título e detalhes.
class LocalTitleTile extends StatelessWidget {
  const LocalTitleTile({
    super.key,
    required this.title,
    required this.onTap,
    required this.onMenu,
    this.autofocus = false,
  });
  final LocalTitle title;
  final VoidCallback onTap, onMenu;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final t = title;
    return GestureDetector(
      onSecondaryTap: onMenu,
      child: ListTile(
        autofocus: autofocus,
        onTap: onTap,
        onLongPress: onMenu,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            width: 44,
            height: t.category.isAudio ? 44 : 64,
            child: LocalCover(title: t),
          ),
        ),
        title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          _join([
            tr(t.category.label),
            titleCaption(t),
            t.quality.label,
            if (t.genres.isNotEmpty) t.genres.take(3).map(tr).join(', '),
            if (t.hasSubtitles) 'CC',
          ]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: IconButton(
          tooltip: tr('Opções'),
          onPressed: onMenu,
          icon: const Icon(Icons.more_vert),
        ),
      ),
    );
  }
}

/// Resultados do TMDB com capa para o utilizador escolher o certo.
class TmdbPicker extends StatefulWidget {
  const TmdbPicker({super.key, required this.title, this.metadata});
  final LocalTitle title;
  final LocalMetadata? metadata;

  @override
  State<TmdbPicker> createState() => _TmdbPickerState();
}

class _TmdbPickerState extends State<TmdbPicker> {
  late final query = TextEditingController(text: widget.title.title);
  List<(TmdbInfo, String, bool)> results = const [];
  bool loading = false, error = false;

  LocalMetadata get meta => widget.metadata ?? localMetadata;

  @override
  void initState() {
    super.initState();
    unawaited(search());
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> search() async {
    setState(() {
      loading = true;
      error = false;
    });
    try {
      final found = await meta.candidates(query.text, year: widget.title.year);
      if (!mounted) return;
      setState(() {
        results = found;
        loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return AlertDialog(
      title: Text(tr('Escolher no TMDB')),
      content: SizedBox(
        width: size.width.clamp(280, 640).toDouble(),
        height: size.height * 0.65,
        child: Column(
          children: [
            TextField(
              key: const Key('local-tmdb-pesquisa'),
              controller: query,
              onSubmitted: (_) => unawaited(search()),
              decoration: InputDecoration(
                isDense: true,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () => unawaited(search()),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : error
                  ? Center(child: Text(tr('Sem ligação ao TMDB.')))
                  : results.isEmpty
                  ? Center(child: Text(tr('Nada encontrado.')))
                  : ListView(
                      children: [
                        for (final (i, r) in results.indexed)
                          ListTile(
                            key: ValueKey('local-tmdb-$i'),
                            autofocus: i == 0,
                            leading: SizedBox(
                              width: 40,
                              height: 60,
                              child: r.$1.poster == null
                                  ? const Icon(Icons.movie_outlined)
                                  : Image.network(
                                      LocalMetadata.imageUrl(
                                        r.$1.poster!,
                                        size: 'w92',
                                      ),
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          const Icon(Icons.movie_outlined),
                                    ),
                            ),
                            title: Text(r.$2),
                            subtitle: Text(
                              _join([
                                r.$1.year?.toString(),
                                r.$3 ? tr('Série') : tr('Filme'),
                                r.$1.overview,
                              ]),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => Navigator.pop(context, r.$1),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancelar')),
        ),
      ],
    );
  }
}

/// Temporadas e episódios de uma série, módulos e aulas de um curso, ou
/// capítulos de um livro, com a capa e a sinopse por cima.
class LocalShowScreen extends StatefulWidget {
  const LocalShowScreen({
    super.key,
    required this.show,
    required this.onPlay,
    this.library,
  });
  final LocalShow show;
  final PlayLocal onPlay;
  final LocalLibrary? library;

  @override
  State<LocalShowScreen> createState() => _LocalShowScreenState();
}

class _LocalShowScreenState extends State<LocalShowScreen> {
  LocalLibrary get lib => widget.library ?? localLibrary;

  @override
  void initState() {
    super.initState();
    thumbsFor(season);
  }

  /// Miniaturas dos episódios da temporada/módulo mostrado.
  void thumbsFor(int n) => unawaited(
    lib.makeEpisodeThumbs(widget.show, [
      for (final e in widget.show.episodes)
        if (e.season == n) e.video,
    ]),
  );

  /// Imagem do episódio (tirada do vídeo) com o número por cima.
  Widget episodeLeading(LocalEpisode e) {
    final watched = lib.watched(e.video.path);
    final avatar = CircleAvatar(
      backgroundColor: watched
          ? const Color(0xff2e7d32)
          : const Color(0xff2a3a58),
      child: watched
          ? const Icon(Icons.check, color: Colors.white)
          : Text(
              e.episode == 0 ? '–' : '${e.episode}',
              style: const TextStyle(color: Colors.white),
            ),
    );
    final thumb = lib.thumbOf(widget.show, e.video);
    if (thumb == null) return avatar;
    final progress = lib.watchOf(e.video.path)?.fraction ?? 0;
    return SizedBox(
      width: 112,
      height: 63,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(
              File(thumb),
              fit: BoxFit.cover,
              cacheWidth: 240,
              errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black),
            ),
            Positioned(
              left: 4,
              top: 4,
              child: SizedBox(width: 26, height: 26, child: avatar),
            ),
            if (progress > 0 && !watched)
              Align(
                alignment: Alignment.bottomCenter,
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3,
                  backgroundColor: Colors.black54,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Abre na temporada/módulo do próximo a ver.
  late int season =
      lib.nextUp(widget.show)?.season ?? widget.show.seasons.first;

  bool get grouped =>
      widget.show.category == LocalCategory.course ||
      widget.show.category.isAudio;

  String seasonName(int n) {
    final named = widget.show.seasonNames[n];
    if (named != null) return named;
    return n == 0 ? tr('Especiais') : tr('Temporada {0}', [n]);
  }

  String entryTitle(LocalEpisode x) {
    final show = widget.show;
    if (grouped) return '${show.title}   ${x.title}';
    return '${show.title} ${x.code}'
        '${partText(x) == null ? '' : ' (${partText(x)})'}'
        '${x.title.isEmpty ? '' : '   ${x.title}'}';
  }

  void playFrom(List<LocalEpisode> all, LocalEpisode e) => widget.onPlay(
    context,
    [for (final x in all) localEntry(entryTitle(x), x.video.path)],
    all.indexOf(e),
  );

  Widget header(List<LocalEpisode> all) {
    final show = widget.show;
    final next = lib.nextUp(show);
    final phone = MediaQuery.sizeOf(context).width < 600;
    final coverWidth = phone ? 110.0 : 160.0;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          show.displayTitle,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          _join([
            tr(show.category.label),
            titleCaption(show),
            show.quality.label,
            if (show.genres.isNotEmpty) show.genres.take(3).map(tr).join(', '),
          ]),
          style: const TextStyle(color: Color(0xffb2bfd2)),
        ),
        if (show.overview != null) ...[
          const SizedBox(height: 8),
          Text(show.overview!, maxLines: 5, overflow: TextOverflow.ellipsis),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (next != null)
              FilledButton.icon(
                key: const Key('local-continuar'),
                autofocus: true,
                onPressed: () => playFrom(all, next),
                icon: const Icon(Icons.play_arrow),
                label: Text(
                  grouped
                      ? tr('Continuar: {0}', [next.title])
                      : tr('Continuar {0}', [next.code]),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            (next == null ? FilledButton.icon : OutlinedButton.icon)(
              key: const Key('local-ver-inicio'),
              autofocus: next == null,
              onPressed: all.isEmpty ? null : () => playFrom(all, all.first),
              icon: const Icon(Icons.replay),
              label: Text(
                show.category.isAudio
                    ? tr('Ouvir do início')
                    : tr('Ver do início'),
              ),
            ),
            if (show.category == LocalCategory.music && all.length > 1)
              OutlinedButton.icon(
                key: const Key('local-aleatorio'),
                onPressed: () {
                  if (!audioSession.shuffle) audioSession.toggleShuffle();
                  playFrom(all, all[Random().nextInt(all.length)]);
                },
                icon: const Icon(Icons.shuffle),
                label: Text(tr('Aleatório')),
              ),
          ],
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: coverWidth,
              height: show.category.isAudio ? coverWidth : coverWidth * 1.5,
              child: LocalCover(title: show),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(child: info),
        ],
      ),
    );
  }

  Future<void> toggleWatched(LocalEpisode e) =>
      lib.setWatched([e.video.path], !lib.watched(e.video.path));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([lib, audioSession]),
    builder: (context, _) => page(context),
  );

  Widget page(BuildContext context) {
    final show = widget.show;
    final all = show.ordered;
    final shown = all.where((e) => e.season == season).toList();
    return Scaffold(
      bottomNavigationBar: const AudioMiniBar(),
      appBar: AppBar(title: Text(show.displayTitle)),
      body: ListView(
        padding: homeSafePaddingOf(context),
        children: [
          header(all),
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
                    onSelected: (_) {
                      setState(() => season = n);
                      thumbsFor(n);
                    },
                  ),
              ],
            ),
          const SizedBox(height: 8),
          for (final e in shown)
            ListTile(
              key: ValueKey(
                'local-episodio-${e.code}-${e.video.path.hashCode}',
              ),
              leading: episodeLeading(e),
              title: Text(
                grouped
                    ? e.title
                    : e.title.isEmpty || e.title == e.code
                    ? tr('Episódio {0}', [e.episode])
                    : e.title,
                style: audioSession.current?.path == e.video.path
                    ? const TextStyle(
                        color: tvAccent,
                        fontWeight: FontWeight.w700,
                      )
                    : null,
              ),
              subtitle: Text(
                _join([
                  if (!grouped) e.code,
                  if (lib.watchOf(e.video.path) case final w?
                      when !w.done && w.position > Duration.zero)
                    tr('parou em {0}', [formatDuration(w.position)]),
                  partText(e),
                  if (e.video.file.duration != null)
                    formatDuration(e.video.file.duration!),
                  if (!e.video.file.isAudio) e.video.file.quality.label,
                  formatBytes(e.video.file.size),
                  subtitleSummary(e.video.file.subtitles),
                ]),
              ),
              trailing: IconButton(
                key: ValueKey('local-visto-${e.video.path.hashCode}'),
                tooltip: lib.watched(e.video.path)
                    ? tr('Marcar como por ver')
                    : tr('Marcar como visto'),
                onPressed: () => unawaited(toggleWatched(e)),
                icon: Icon(
                  lib.watched(e.video.path) ? Icons.remove_done : Icons.done,
                ),
              ),
              onLongPress: () => unawaited(toggleWatched(e)),
              onTap: () => playFrom(all, e),
            ),
        ],
      ),
    );
  }
}

String formatDuration(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  return h > 0
      ? '${h}h ${m.toString().padLeft(2, '0')}m'
      : '${d.inMinutes} min';
}

String? partText(LocalEpisode e) => e.part == null
    ? null
    : e.parts == null
    ? tr('Parte {0}', [e.part])
    : tr('Parte {0}/{1}', [e.part, e.parts]);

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
        } else if (e is File && isMediaFile(e.path)) {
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

/// Escolher o título a juntar: os parecidos (mesmas palavras) primeiro.
class MergePicker extends StatefulWidget {
  const MergePicker({super.key, required this.title, required this.candidates});
  final LocalTitle title;
  final List<LocalTitle> candidates;

  @override
  State<MergePicker> createState() => _MergePickerState();
}

class _MergePickerState extends State<MergePicker> {
  String query = '';

  static Set<String> words(String s) => {
    for (final w in s.toLowerCase().split(RegExp(r'[^a-z0-9à-ÿ]+')))
      if (w.length > 1) w,
  };

  @override
  Widget build(BuildContext context) {
    final mine = words(widget.title.title);
    int score(LocalTitle x) {
      var n = words(x.title).intersection(mine).length * 10;
      if (x.isShow == widget.title.isShow) n += 3;
      if (x.year != null && x.year == widget.title.year) n += 5;
      return n;
    }

    final q = query.trim().toLowerCase();
    final list =
        [
          for (final x in widget.candidates)
            if (q.isEmpty || x.searchText.contains(q)) x,
        ]..sort((a, b) {
          final c = score(b).compareTo(score(a));
          return c != 0 ? c : naturalCompare(a.title, b.title);
        });
    return AlertDialog(
      title: Text(tr('Juntar a "{0}"', [widget.title.displayTitle])),
      content: SizedBox(
        width: 520,
        height: 460,
        child: Column(
          children: [
            TextField(
              key: const Key('local-juntar-pesquisa'),
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: tr('Procurar título'),
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: list.length.clamp(0, 60),
                itemBuilder: (context, i) {
                  final x = list[i];
                  return ListTile(
                    key: ValueKey('local-juntar-$i'),
                    leading: Icon(categoryIcon(x.category)),
                    title: Text(x.displayTitle),
                    subtitle: Text(
                      tr('{0} vídeos   {1}', [
                        x.videos.length,
                        contextFor(
                          x.videos.first.path,
                        ).dirname(x.videos.first.path),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.pop(context, x),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancelar')),
        ),
      ],
    );
  }
}
