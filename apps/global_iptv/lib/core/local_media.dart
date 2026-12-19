import 'package:path/path.dart' as p;

/// Conteúdo local (disco, pen, cartão SD): leitura dos nomes de ficheiros
/// e pastas, como fazem o Jellyfin e o Plex.
///
/// Convenções reconhecidas:
/// - Filme: `Título (Ano)/Título (Ano).mkv`, ou só `Título.2021.1080p.mkv`.
/// - Série: `Série (Ano)/Season 01/Série S01E01.mkv`, `1x01`, `Temporada 1`.
/// - Várias versões: `Título (Ano) - 1080p.mkv` e `Título (Ano) - 4K.mkv`.
/// - Legendas ao lado: `Título (Ano).pt.srt`, `.en.forced.srt`, `.en.sdh.srt`.
enum LocalKind {
  auto('Automático'),
  movies('Filmes'),
  series('Séries'),
  documentaries('Documentários');

  const LocalKind(this.label);
  final String label;

  static LocalKind byName(String? name) => LocalKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => LocalKind.auto,
  );
}

const videoExtensions = {
  'mkv', 'mp4', 'm4v', 'avi', 'mov', 'wmv', 'ts', 'm2ts', 'mts', 'webm', //
  'mpg', 'mpeg', 'flv', '3gp', 'ogv', 'vob', 'rmvb', 'divx',
};

const subtitleExtensions = {'srt', 'ass', 'ssa', 'vtt', 'sub'};

/// Pastas que nunca têm o conteúdo principal.
const _skippedFolders = {
  'extras',
  'featurettes',
  'trailers',
  'samples',
  'sample',
  'behind the scenes',
  'deleted scenes',
  r'$recycle.bin',
  'system volume information',
  'lost.dir',
  '.thumbnails',
  'android',
  'thumbs',
};

/// Pastas de legendas ao lado do vídeo.
const subtitleFolders = {'subs', 'subtitles', 'legendas', 'sub', 'legenda'};

bool isVideoFile(String path) =>
    videoExtensions.contains(_ext(path)) && !_isSample(path);

bool isSubtitleFile(String path) => subtitleExtensions.contains(_ext(path));

bool isSkippedFolder(String name) {
  final n = name.toLowerCase();
  return n.startsWith('.') || _skippedFolders.contains(n);
}

String _ext(String path) {
  final e = p.extension(path);
  return e.isEmpty ? '' : e.substring(1).toLowerCase();
}

bool _isSample(String path) => RegExp(
  r'(^|[ ._\-\[(])sample([ ._\-\])]|$)',
  caseSensitive: false,
).hasMatch(p.basenameWithoutExtension(path));

/// Separador de caminhos que vale para Windows e Android/Linux.
bool isWindowsPath(String path) =>
    path.contains(r'\') || RegExp(r'^[A-Za-z]:').hasMatch(path);

p.Context contextFor(String path) => isWindowsPath(path) ? p.windows : p.posix;

// --- Nomes ---

const _junk = {
  '2160p',
  '1080p',
  '1080i',
  '720p',
  '576p',
  '480p',
  '4k',
  'uhd',
  'hdr',
  'hdr10',
  'dv',
  'bluray',
  'blu-ray',
  'brrip',
  'bdrip',
  'webrip',
  'web-dl',
  'webdl',
  'web',
  'hdtv',
  'dvdrip',
  'dvd',
  'remux',
  'x264',
  'x265',
  'h264',
  'h265',
  'h.264',
  'h.265',
  'hevc',
  'avc',
  'av1',
  'xvid',
  'divx',
  '10bit',
  'aac',
  'ac3',
  'eac3',
  'dts',
  'dd5',
  'atmos',
  'truehd',
  'proper',
  'repack',
  'extended',
  'unrated',
  'remastered',
  'dublado',
  'legendado',
  'dual',
  'multi',
  'nf',
  'amzn',
  'dsnp',
  'hmax',
  'imax',
  'hdrip',
  'camrip',
  'cam',
  'ts',
  'hc',
  'internal',
  'limited',
};

final _yearRe = RegExp(r'(?<![0-9])(19[0-9]{2}|20[0-9]{2})(?![0-9])');
final _idRe = RegExp(
  r'[\[{(]\s*(imdbid|tmdbid|tvdbid|imdb|tmdb|tvdb)\s*[-=: ]\s*(tt\d+|\d+)\s*[\]})]',
  caseSensitive: false,
);
final _qualityRe = RegExp(
  r'(?<![a-z0-9])(2160p|1080p|720p|576p|480p|4k|uhd)(?![a-z0-9])',
  caseSensitive: false,
);

/// Título, ano e IDs tirados de um nome de ficheiro ou pasta.
class CleanName {
  const CleanName(this.title, {this.year, this.ids = const {}});
  final String title;
  final int? year;

  /// `{'imdb': 'tt123', 'tmdb': '456'}` quando o nome os traz.
  final Map<String, String> ids;
}

CleanName cleanName(String raw) {
  var s = raw;
  final ids = <String, String>{};
  for (final m in _idRe.allMatches(s)) {
    final key = m.group(1)!.toLowerCase().replaceAll('id', '');
    ids[key] = m.group(2)!;
  }
  s = s.replaceAll(_idRe, ' ');
  // Pontos e sublinhados como espaços (nomes de "release").
  if (!s.contains(' ') || RegExp(r'\w\.\w+\.\w').hasMatch(s)) {
    s = s.replaceAll(RegExp(r'[._]'), ' ');
  } else {
    s = s.replaceAll('_', ' ');
  }
  // Ano: o último que não esteja no início (assim "1917 (2019)" dá 1917).
  int? year;
  var cut = s.length;
  for (final m in _yearRe.allMatches(s)) {
    if (m.start == 0 && s.trim().length == 4) break;
    if (m.start == 0) continue;
    year = int.parse(m.group(1)!);
    cut = m.start;
  }
  // Também corta no primeiro termo técnico.
  final words = RegExp(r'[^\s\[\]()]+').allMatches(s);
  for (final w in words) {
    if (w.start == 0) continue;
    if (_junk.contains(w.group(0)!.toLowerCase()) && w.start < cut) {
      cut = w.start;
      break;
    }
  }
  var title = s.substring(0, cut);
  title = title
      .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
      .replaceAll(RegExp(r'[(\[{]\s*$'), ' ')
      .replaceAll(RegExp(r'\s+-\s*$'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  title = title.replaceAll(RegExp(r'[\s\-–(]+$'), '').trim();
  if (title.isEmpty) title = raw.trim();
  return CleanName(title, year: year, ids: ids);
}

/// Etiqueta de versão (`1080p`, `4K`, ou o texto depois de " - ").
String? versionLabelOf(String fileBase, {String? movieBase}) {
  if (movieBase != null &&
      fileBase.length > movieBase.length &&
      fileBase.toLowerCase().startsWith(movieBase.toLowerCase())) {
    final rest = fileBase
        .substring(movieBase.length)
        .replaceFirst(RegExp(r'^[\s\-_.\[]+'), '')
        .replaceFirst(RegExp(r'\]$'), '')
        .trim();
    if (rest.isNotEmpty) return rest;
  }
  final q = _qualityRe.firstMatch(fileBase);
  if (q == null) return null;
  final v = q.group(1)!.toLowerCase();
  return v == 'uhd' || v == '4k' || v == '2160p' ? '4K' : v;
}

/// Episódio reconhecido no nome.
class EpisodeRef {
  const EpisodeRef(this.season, this.episode, {this.lastEpisode, this.prefix});
  final int season, episode;
  final int? lastEpisode;

  /// Texto antes do código (normalmente o nome da série).
  final String? prefix;
}

final _sxe = RegExp(
  r'(?<![a-z0-9])s(\d{1,2})[ ._\-]*e(\d{1,3})(?:[ ._\-]*(?:e|-)(\d{1,3}))?(?![0-9])',
  caseSensitive: false,
);
final _nxn = RegExp(
  r'(?<![0-9a-z])(\d{1,2})x(\d{2,3})(?![0-9])',
  caseSensitive: false,
);
final _epOnly = RegExp(
  r'(?<![a-z])(?:e|ep|episode|episódio|episodio|cap|capítulo|capitulo)[ ._\-]*(\d{1,3})(?![0-9])',
  caseSensitive: false,
);
final _seasonFolder = RegExp(
  r'^(?:season|temporada|saison|staffel|series|s)[ ._\-]*(\d{1,2})$',
  caseSensitive: false,
);

/// Número da temporada pelo nome da pasta (`Season 01`, `Temporada 2`,
/// `S03`, `Specials` = 0).
int? seasonOfFolder(String name) {
  final n = name.trim();
  if (RegExp(
    r'^(specials|especiais|extras especiais)$',
    caseSensitive: false,
  ).hasMatch(n)) {
    return 0;
  }
  final m = _seasonFolder.firstMatch(n);
  return m == null ? null : int.parse(m.group(1)!);
}

EpisodeRef? episodeOf(String fileBase, {int? folderSeason}) {
  final m = _sxe.firstMatch(fileBase);
  if (m != null) {
    return EpisodeRef(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      lastEpisode: m.group(3) == null ? null : int.parse(m.group(3)!),
      prefix: fileBase.substring(0, m.start),
    );
  }
  final n = _nxn.firstMatch(fileBase);
  if (n != null) {
    return EpisodeRef(
      int.parse(n.group(1)!),
      int.parse(n.group(2)!),
      prefix: fileBase.substring(0, n.start),
    );
  }
  if (folderSeason != null) {
    final e = _epOnly.firstMatch(fileBase);
    if (e != null) {
      return EpisodeRef(
        folderSeason,
        int.parse(e.group(1)!),
        prefix: fileBase.substring(0, e.start),
      );
    }
    // "01 - Piloto.mkv" dentro de "Season 01".
    final lead = RegExp(r'^(\d{1,3})(?![0-9])').firstMatch(fileBase.trim());
    if (lead != null) {
      return EpisodeRef(folderSeason, int.parse(lead.group(1)!));
    }
  }
  return null;
}

// --- Legendas ---

class LocalSubtitle {
  const LocalSubtitle({
    required this.path,
    this.language,
    this.forced = false,
    this.sdh = false,
    this.isDefault = false,
  });
  final String path;

  /// Código ISO 639-1 (`pt`, `pt-BR`, `en`), ou null se o nome não diz.
  final String? language;
  final bool forced, sdh, isDefault;

  String get label {
    final name = languageName(language) ?? 'Legenda';
    final tags = [if (forced) 'forçada', if (sdh) 'SDH'];
    return tags.isEmpty ? name : '$name (${tags.join(', ')})';
  }

  Map<String, Object?> toJson() => {
    'path': path,
    if (language != null) 'lang': language,
    if (forced) 'forced': true,
    if (sdh) 'sdh': true,
    if (isDefault) 'default': true,
  };

  static LocalSubtitle? fromJson(Object? data) {
    if (data is! Map || data['path'] is! String) return null;
    return LocalSubtitle(
      path: data['path'] as String,
      language: data['lang'] is String ? data['lang'] as String : null,
      forced: data['forced'] == true,
      sdh: data['sdh'] == true,
      isDefault: data['default'] == true,
    );
  }
}

const _languages = <String, String>{
  'pt': 'pt',
  'por': 'pt',
  'portuguese': 'pt',
  'português': 'pt',
  'portugues': 'pt',
  'pt-pt': 'pt',
  'ptpt': 'pt',
  'pt_pt': 'pt',
  'pob': 'pt-BR',
  'pt-br': 'pt-BR',
  'ptbr': 'pt-BR',
  'pt_br': 'pt-BR',
  'brazilian': 'pt-BR',
  'brasileiro': 'pt-BR',
  'en': 'en',
  'eng': 'en',
  'english': 'en',
  'inglês': 'en',
  'ingles': 'en',
  'es': 'es',
  'spa': 'es',
  'spanish': 'es',
  'español': 'es',
  'espanol': 'es',
  'espanhol': 'es',
  'fr': 'fr',
  'fre': 'fr',
  'fra': 'fr',
  'french': 'fr',
  'français': 'fr',
  'francais': 'fr',
  'francês': 'fr',
  'it': 'it',
  'ita': 'it',
  'italian': 'it',
  'italiano': 'it',
  'de': 'de',
  'ger': 'de',
  'deu': 'de',
  'german': 'de',
  'deutsch': 'de',
  'alemão': 'de',
  'nl': 'nl',
  'dut': 'nl',
  'nld': 'nl',
  'dutch': 'nl',
  'ru': 'ru',
  'rus': 'ru',
  'russian': 'ru',
  'ar': 'ar',
  'ara': 'ar',
  'arabic': 'ar',
  'zh': 'zh',
  'chi': 'zh',
  'zho': 'zh',
  'chinese': 'zh',
  'ja': 'ja',
  'jpn': 'ja',
  'japanese': 'ja',
  'ko': 'ko',
  'kor': 'ko',
  'korean': 'ko',
  'tr': 'tr',
  'tur': 'tr',
  'turkish': 'tr',
  'pl': 'pl',
  'pol': 'pl',
  'polish': 'pl',
  'ro': 'ro',
  'rum': 'ro',
  'ron': 'ro',
  'romanian': 'ro',
  'el': 'el',
  'gre': 'el',
  'ell': 'el',
  'greek': 'el',
  'hi': 'hi',
  'hin': 'hi',
  'hindi': 'hi',
};

const _languageNames = {
  'pt': 'Português',
  'pt-BR': 'Português (Brasil)',
  'en': 'English',
  'es': 'Español',
  'fr': 'Français',
  'it': 'Italiano',
  'de': 'Deutsch',
  'nl': 'Nederlands',
  'ru': 'Русский',
  'ar': 'العربية',
  'zh': '中文',
  'ja': '日本語',
  'ko': '한국어',
  'tr': 'Türkçe',
  'pl': 'Polski',
  'ro': 'Română',
  'el': 'Ελληνικά',
  'hi': 'हिन्दी',
};

String? languageName(String? code) =>
    code == null ? null : _languageNames[code] ?? code;

/// Lê língua e etiquetas do que vem depois do nome do vídeo
/// (`.pt.forced`, `_English`, `.en.sdh`). [hint] = o nome inteiro, quando
/// a legenda está numa pasta "Subs" e não começa pelo nome do vídeo.
LocalSubtitle parseSubtitle(String path, {String suffix = ''}) {
  final tokens = suffix
      .toLowerCase()
      .split(RegExp(r'[.\s_\[\]()]+|(?<![a-z]{2})-'))
      .where((t) => t.isNotEmpty)
      .toList();
  String? language;
  var forced = false, sdh = false, isDefault = false, hearing = false;
  for (final raw in tokens) {
    // "2_English" (pastas Subs da Netflix/YTS): ignora o número.
    final t = raw.replaceFirst(RegExp(r'^\d+_?'), '');
    if (t.isEmpty) continue;
    switch (t) {
      case 'forced' || 'foreign' || 'forcada' || 'forçada' || 'forcadas':
        forced = true;
      case 'sdh' || 'cc':
        sdh = true;
      case 'default' || 'padrao' || 'padrão':
        isDefault = true;
      case 'hi':
        // "hi" sozinho é hindi; com outra língua é "hearing impaired".
        hearing = true;
      default:
        final lang = _languages[t];
        if (lang != null && language == null) language = lang;
    }
  }
  if (hearing) {
    if (language == null) {
      language = 'hi';
    } else {
      sdh = true;
    }
  }
  return LocalSubtitle(
    path: path,
    language: language,
    forced: forced,
    sdh: sdh,
    isDefault: isDefault,
  );
}

/// Legendas que acompanham [video]: na mesma pasta com o mesmo nome, numa
/// pasta Subs/Legendas ao lado, ou qualquer legenda da pasta quando o
/// vídeo é o único lá (pasta de filme).
List<LocalSubtitle> subtitlesForVideo(
  String video, {
  required List<String> siblings,
  required Map<String, List<String>> subFolders,
  required bool onlyVideo,
}) {
  final ctx = contextFor(video);
  final base = ctx.basenameWithoutExtension(video).toLowerCase();
  final found = <LocalSubtitle>[];
  void consider(String path, {required bool loose}) {
    final name = ctx.basenameWithoutExtension(path);
    final lower = name.toLowerCase();
    if (lower == base ||
        lower.startsWith('$base.') ||
        lower.startsWith('${base}_') ||
        lower.startsWith('$base ')) {
      found.add(parseSubtitle(path, suffix: name.substring(base.length)));
    } else if (loose) {
      found.add(parseSubtitle(path, suffix: name));
    }
  }

  for (final s in siblings) {
    if (isSubtitleFile(s)) consider(s, loose: onlyVideo);
  }
  for (final entry in subFolders.entries) {
    final folder = entry.key.toLowerCase();
    // Subs/<nome do episódio>/2_English.srt
    final perVideo = folder == base;
    for (final s in entry.value) {
      consider(s, loose: onlyVideo || perVideo);
    }
  }
  found.sort((a, b) => a.path.compareTo(b.path));
  return found;
}

// --- Índice ---

/// Um ficheiro de vídeo encontrado numa fonte.
class LocalFile {
  const LocalFile({
    required this.path,
    required this.size,
    required this.modified,
    this.subtitles = const [],
  });
  final String path;
  final int size;
  final DateTime modified;
  final List<LocalSubtitle> subtitles;

  Map<String, Object?> toJson() => {
    'path': path,
    'size': size,
    'mod': modified.millisecondsSinceEpoch,
    if (subtitles.isNotEmpty) 'subs': [for (final s in subtitles) s.toJson()],
  };

  static LocalFile? fromJson(Object? data) {
    if (data is! Map || data['path'] is! String) return null;
    return LocalFile(
      path: data['path'] as String,
      size: data['size'] is int ? data['size'] as int : 0,
      modified: DateTime.fromMillisecondsSinceEpoch(
        data['mod'] is int ? data['mod'] as int : 0,
      ),
      subtitles: [
        if (data['subs'] is List)
          for (final s in data['subs'] as List) ?LocalSubtitle.fromJson(s),
      ],
    );
  }
}

/// Uma versão de um filme ou um episódio, pronto a tocar.
class LocalVideo {
  const LocalVideo(this.file, {this.label});
  final LocalFile file;

  /// "1080p", "4K", "Versão do realizador"…
  final String? label;
  String get path => file.path;
}

class LocalMovie {
  LocalMovie({
    required this.key,
    required this.title,
    this.year,
    this.ids = const {},
    required this.documentary,
    required this.sourceId,
  });
  final String key, title, sourceId;
  final int? year;
  final Map<String, String> ids;
  final bool documentary;
  final versions = <LocalVideo>[];

  DateTime get added => versions
      .map((v) => v.file.modified)
      .reduce((a, b) => a.isAfter(b) ? a : b);
  String get displayTitle => year == null ? title : '$title ($year)';
}

class LocalEpisode {
  const LocalEpisode({
    required this.season,
    required this.episode,
    this.lastEpisode,
    required this.title,
    required this.video,
  });
  final int season, episode;
  final int? lastEpisode;
  final String title;
  final LocalVideo video;

  String get code {
    final s = season.toString().padLeft(2, '0');
    final e = episode.toString().padLeft(2, '0');
    final last = lastEpisode == null
        ? ''
        : '-E${lastEpisode.toString().padLeft(2, '0')}';
    return 'S${s}E$e$last';
  }
}

class LocalShow {
  LocalShow({
    required this.key,
    required this.title,
    this.year,
    this.ids = const {},
    required this.documentary,
    required this.sourceId,
  });
  final String key, title, sourceId;
  final int? year;
  final Map<String, String> ids;
  final bool documentary;
  final episodes = <LocalEpisode>[];

  /// Temporadas por ordem; os especiais (0) ficam no fim.
  List<int> get seasons {
    final all = {for (final e in episodes) e.season}.toList()
      ..sort((a, b) => a == 0 ? 1 : (b == 0 ? -1 : a.compareTo(b)));
    return all;
  }

  /// Episódios por ordem de ver (temporada, episódio; especiais no fim).
  List<LocalEpisode> get ordered => [
    for (final s in seasons)
      ...episodes.where((e) => e.season == s).toList()
        ..sort((a, b) => a.episode.compareTo(b.episode)),
  ];

  DateTime get added => episodes
      .map((e) => e.video.file.modified)
      .reduce((a, b) => a.isAfter(b) ? a : b);
  String get displayTitle => year == null ? title : '$title ($year)';
}

/// Biblioteca organizada a partir dos ficheiros de todas as fontes.
class LocalCatalog {
  final movies = <LocalMovie>[];
  final shows = <LocalShow>[];

  List<LocalMovie> get films => movies.where((m) => !m.documentary).toList();
  List<LocalShow> get series => shows.where((s) => !s.documentary).toList();
  List<LocalMovie> get documentaryFilms =>
      movies.where((m) => m.documentary).toList();
  List<LocalShow> get documentarySeries =>
      shows.where((s) => s.documentary).toList();

  int get videoCount =>
      movies.fold(0, (n, m) => n + m.versions.length) +
      shows.fold(0, (n, s) => n + s.episodes.length);

  bool get isEmpty => movies.isEmpty && shows.isEmpty;
}

String _key(String title, int? year) =>
    '${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9à-ÿ]+'), ' ').trim()}'
    '|${year ?? ''}';

final _documentaryRe = RegExp(
  r'document|docu|documentário|documentario',
  caseSensitive: false,
);

/// Organiza os ficheiros de uma fonte em filmes e séries.
///
/// [root] = a pasta da fonte (os nomes acima dela não contam).
void addToCatalog(
  LocalCatalog catalog, {
  required String sourceId,
  required String root,
  required LocalKind kind,
  required List<LocalFile> files,
}) {
  final ctx = contextFor(root);
  final movieByKey = {for (final m in catalog.movies) m.key: m};
  final showByKey = {for (final s in catalog.shows) s.key: s};
  // Quantos vídeos há em cada pasta (pasta de filme = 1 vídeo, ou versões).
  final perFolder = <String, int>{};
  for (final f in files) {
    final dir = ctx.dirname(f.path);
    perFolder[dir] = (perFolder[dir] ?? 0) + 1;
  }

  for (final f in files) {
    final rel = ctx.isWithin(root, f.path)
        ? ctx.relative(f.path, from: root)
        : ctx.basename(f.path);
    final parts = ctx.split(rel);
    final folders = parts.sublist(0, parts.length - 1);
    final base = ctx.basenameWithoutExtension(f.path);
    final documentary =
        kind == LocalKind.documentaries ||
        (kind == LocalKind.auto &&
            (_documentaryRe.hasMatch(ctx.basename(root)) ||
                folders.any(_documentaryRe.hasMatch)));

    // Temporada pela pasta mais próxima com esse nome.
    int? folderSeason;
    var seasonIndex = -1;
    for (var i = folders.length - 1; i >= 0; i--) {
      final s = seasonOfFolder(folders[i]);
      if (s != null) {
        folderSeason = s;
        seasonIndex = i;
        break;
      }
    }
    var ep = episodeOf(base, folderSeason: folderSeason);
    final asSeries =
        kind == LocalKind.series ||
        (kind != LocalKind.movies && (ep != null || folderSeason != null));
    if (asSeries) {
      // Nome da série: pasta acima da temporada, a pasta do ficheiro, o
      // texto antes de S01E01, ou o nome da própria fonte.
      String? showFolder;
      if (seasonIndex > 0) {
        showFolder = folders[seasonIndex - 1];
      } else if (seasonIndex < 0 && folders.isNotEmpty) {
        showFolder = folders.last;
      }
      final prefix = ep?.prefix?.trim() ?? '';
      final showName = showFolder != null
          ? cleanName(showFolder)
          : prefix.length > 1
          ? cleanName(prefix.replaceAll(RegExp(r'[\s\-_.]+$'), ''))
          : cleanName(ctx.basename(root));
      ep ??= EpisodeRef(folderSeason ?? 1, 0);
      final key = _key(showName.title, showName.year);
      final show = showByKey[key] ??= LocalShow(
        key: key,
        title: showName.title,
        year: showName.year,
        ids: showName.ids,
        documentary: documentary,
        sourceId: sourceId,
      );
      if (!catalog.shows.contains(show)) catalog.shows.add(show);
      // Título do episódio: o que vem depois do código, se houver.
      var epTitle = base;
      final code = _sxe.firstMatch(base) ?? _nxn.firstMatch(base);
      if (code != null) {
        epTitle = base
            .substring(code.end)
            .replaceAll(RegExp(r'[._]'), ' ')
            .replaceFirst(RegExp(r'^[\s\-–]+'), '')
            .trim();
        epTitle = cleanName(epTitle.isEmpty ? '' : epTitle).title;
      }
      show.episodes.add(
        LocalEpisode(
          season: ep.season,
          episode: ep.episode,
          lastEpisode: ep.lastEpisode,
          title: epTitle,
          video: LocalVideo(f),
        ),
      );
      continue;
    }

    // Filme: a pasta dá o nome quando tem ano ou é a pasta do filme.
    final parent = folders.isEmpty ? null : folders.last;
    final parentName = parent == null ? null : cleanName(parent);
    final fileName = cleanName(base);
    final useFolder =
        parentName != null &&
        (parentName.year != null || parentName.ids.isNotEmpty) &&
        (perFolder[ctx.dirname(f.path)] ?? 0) <= 4;
    final name = useFolder ? parentName : fileName;
    final ids = {...fileName.ids, ...name.ids};
    final key = ids['imdb'] != null
        ? 'imdb|${ids['imdb']}'
        : ids['tmdb'] != null
        ? 'tmdb|${ids['tmdb']}'
        : _key(name.title, name.year ?? fileName.year);
    final movie = movieByKey[key] ??= LocalMovie(
      key: key,
      title: name.title,
      year: name.year ?? fileName.year,
      ids: ids,
      documentary: documentary,
      sourceId: sourceId,
    );
    if (!catalog.movies.contains(movie)) catalog.movies.add(movie);
    movie.versions.add(
      LocalVideo(
        f,
        label: versionLabelOf(base, movieBase: useFolder ? parent : null),
      ),
    );
  }
}

/// Ordena filmes e séries por título.
void sortCatalog(LocalCatalog catalog) {
  int byTitle(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
  catalog.movies.sort((a, b) => byTitle(a.title, b.title));
  catalog.shows.sort((a, b) => byTitle(a.title, b.title));
  for (final m in catalog.movies) {
    m.versions.sort((a, b) => b.file.size.compareTo(a.file.size));
  }
}
