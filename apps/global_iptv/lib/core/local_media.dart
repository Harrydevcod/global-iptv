import 'package:path/path.dart' as p;

/// Conteúdo local (disco, pen, cartão SD): leitura dos nomes de ficheiros
/// e pastas, como fazem o Jellyfin e o Plex, mais os casos que aparecem
/// em discos reais (nomes de "release", pastas YTS, vídeo-aulas, livros).
///
/// Convenções reconhecidas:
/// - Filme: `Título (Ano)/Título (Ano).mkv`, ou só `Título.2021.1080p.mkv`.
/// - Série: `Série (Ano)/Season 01/Série S01E01.mkv`, `1x01`, `Temporada 1`,
///   `Série S01 (1080p)/…`, `Série EP.1 [14]` (parte 1 de 4).
/// - Curso: `Cursos/Excel/Módulo 01/Aula 01.mp4`, `Curso de Python/…`.
/// - Audiolivro: pasta com ficheiros de áudio (`Livro/01.mp3`, `.m4b`).
/// - Várias versões: `Título (Ano) - 1080p.mkv` e `Título (Ano) - 4K.mkv`.
/// - Legendas ao lado: `Título (Ano).pt.srt`, `.en.forced.srt`, `Subs/`.
/// - Capas: `poster.jpg`, `folder.jpg`, `cover.jpg`, `<vídeo>.jpg`.
enum LocalKind {
  auto('Automático'),
  movies('Filmes'),
  series('Séries'),
  documentaries('Documentários'),
  courses('Cursos e vídeo-aulas'),
  audiobooks('Audiolivros'),
  music('Música'),
  adult('Adultos');

  const LocalKind(this.label);
  final String label;

  static LocalKind byName(String? name) => LocalKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => LocalKind.auto,
  );
}

/// Tipo de cada título no catálogo.
enum LocalCategory {
  film('Filmes'),
  series('Séries'),
  documentary('Documentários'),
  course('Cursos e vídeo-aulas'),
  audiobook('Audiolivros'),
  music('Música');

  const LocalCategory(this.label);
  final String label;

  static LocalCategory? byName(String? name) =>
      LocalCategory.values.where((c) => c.name == name).firstOrNull;

  /// Áudio: toca sem imagem, capa quadrada.
  bool get isAudio => this == audiobook || this == music;
}

const videoExtensions = {
  'mkv', 'mp4', 'm4v', 'avi', 'mov', 'wmv', 'ts', 'm2ts', 'mts', 'webm', //
  'mpg', 'mpeg', 'flv', '3gp', 'ogv', 'vob', 'rmvb', 'divx',
};

const audioExtensions = {
  'mp3', 'm4a', 'm4b', 'aac', 'flac', 'ogg', 'oga', 'opus', 'wma', 'wav', //
  'aax', 'mka',
};

const imageExtensions = {'jpg', 'jpeg', 'png', 'webp'};

const subtitleExtensions = {'srt', 'ass', 'ssa', 'vtt', 'sub'};

/// Pastas que nunca têm o conteúdo principal.
const _skippedFolders = {
  'extras',
  'featurettes',
  'trailers',
  'trailer',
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
  'screens',
  'screenshots',
  'artwork',
};

/// Pastas de legendas ao lado do vídeo.
const subtitleFolders = {'subs', 'subtitles', 'legendas', 'sub', 'legenda'};

bool isVideoFile(String path) =>
    videoExtensions.contains(_ext(path)) && !_isSkippedName(path);

bool isAudioFile(String path) =>
    audioExtensions.contains(_ext(path)) && !_isSkippedName(path);

/// Vídeo ou áudio que entra no catálogo.
bool isMediaFile(String path) => isVideoFile(path) || isAudioFile(path);

bool isImageFile(String path) => imageExtensions.contains(_ext(path));

bool isSubtitleFile(String path) => subtitleExtensions.contains(_ext(path));

bool isSkippedFolder(String name) {
  final n = name.toLowerCase();
  return n.startsWith('.') || _skippedFolders.contains(n);
}

String _ext(String path) {
  final e = p.extension(path);
  return e.isEmpty ? '' : e.substring(1).toLowerCase();
}

/// Amostras e trailers que vêm junto com o filme/episódio.
final _skippedNameRe = RegExp(
  r'(^|[ ._\-\[(])(sample|trailer|teaser|official trailer|trailer oficial)'
  r'([ ._\-\])]|$)|ตัวอย่าง|予告',
  caseSensitive: false,
);

bool _isSkippedName(String path) =>
    _skippedNameRe.hasMatch(contextFor(path).basenameWithoutExtension(path));

/// Separador de caminhos que vale para Windows e Android/Linux.
bool isWindowsPath(String path) =>
    path.contains(r'\') || RegExp(r'^[A-Za-z]:').hasMatch(path);

p.Context contextFor(String path) => isWindowsPath(path) ? p.windows : p.posix;

/// Chave de comparação para caminhos de ficheiros, sem mudar o caminho
/// apresentado ou passado ao sistema. O Windows aceita ambos os separadores.
String localPathKey(String path) {
  final normalized = contextFor(path).normalize(path);
  return isWindowsPath(path) ? normalized.toLowerCase() : normalized;
}

/// Ordem "natural": "Aula 2" antes de "Aula 10".
int naturalCompare(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final x = re.allMatches(a.toLowerCase()).toList();
  final y = re.allMatches(b.toLowerCase()).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final s = x[i].group(0)!, t = y[i].group(0)!;
    final n = x[i].group(1), m = y[i].group(1);
    final c = n != null && m != null
        ? BigInt.parse(n).compareTo(BigInt.parse(m))
        : s.compareTo(t);
    if (c != 0) return c;
  }
  return x.length.compareTo(y.length);
}

// --- Qualidade ---

enum VideoResolution {
  sd('SD'),
  hd('720p'),
  fullHd('1080p'),
  uhd('4K');

  const VideoResolution(this.label);
  final String label;

  static VideoResolution? byName(String? name) =>
      VideoResolution.values.where((r) => r.name == name).firstOrNull;

  /// Pelo tamanho real da imagem (aceita vídeos cortados, ex. 1920x800).
  static VideoResolution ofSize(int width, int height) {
    if (width >= 3200 || height >= 1600) return uhd;
    if (width >= 1800 || height >= 1000) return fullHd;
    if (width >= 1200 || height >= 700) return hd;
    return sd;
  }
}

/// Qualidade de um ficheiro: pelo nome e, quando foi possível ler o
/// ficheiro, pelo tamanho real da imagem.
class VideoQuality {
  const VideoQuality({
    this.resolution,
    this.hdr = false,
    this.dolbyVision = false,
    this.codec,
    this.source,
    this.width,
    this.height,
  });
  final VideoResolution? resolution;
  final bool hdr, dolbyVision;

  /// HEVC, H.264, AV1, XviD…
  final String? codec;

  /// BluRay, WEB, HDTV, DVD, CAM.
  final String? source;
  final int? width, height;

  bool get isEmpty =>
      resolution == null && !hdr && !dolbyVision && codec == null;

  /// "4K HDR", "1080p", "720p · CAM".
  String get label {
    final parts = [
      if (resolution != null) resolution!.label,
      if (dolbyVision) 'Dolby Vision' else if (hdr) 'HDR',
    ];
    if (source == 'CAM') parts.add('CAM');
    return parts.join(' ');
  }

  /// Texto completo para o painel de detalhes.
  String get details => [
    if (resolution != null) resolution!.label,
    if (width != null && height != null) '${width}x$height',
    if (dolbyVision) 'Dolby Vision' else if (hdr) 'HDR',
    ?codec,
    ?source,
  ].join(' · ');

  VideoQuality merge(VideoQuality other) => VideoQuality(
    resolution: other.resolution ?? resolution,
    hdr: hdr || other.hdr,
    dolbyVision: dolbyVision || other.dolbyVision,
    codec: other.codec ?? codec,
    source: source ?? other.source,
    width: other.width ?? width,
    height: other.height ?? height,
  );
}

final _resolutionRe = RegExp(
  r'(?<![a-z0-9])(4320p|2160p|1440p|1080p|1080i|720p|576p|540p|480p|360p|8k|4k|uhd|fhd|full ?hd|hd)(?![a-z0-9])',
  caseSensitive: false,
);
final _hdrRe = RegExp(
  r'(?<![a-z0-9])(hdr10\+?|hdr|hlg|dolby ?vision|dovi|dv)(?![a-z0-9])',
  caseSensitive: false,
);
final _codecRe = RegExp(
  r'(?<![a-z0-9])(x265|h\.?265|hevc|x264|h\.?264|avc|av1|xvid|divx|vp9)(?![a-z0-9])',
  caseSensitive: false,
);
final _sourceRe = RegExp(
  r'(?<![a-z0-9])(blu-?ray|bdrip|brrip|bdremux|remux|web-?dl|webrip|web|hdtv|dvdrip|dvd|hdcam|camrip|cam|telesync|hdts|ts)(?![a-z0-9])',
  caseSensitive: false,
);

/// Qualidade lida do nome do ficheiro e das pastas.
VideoQuality qualityOfName(String name) {
  final n = name.replaceAll('_', ' ');
  VideoResolution? res;
  final r = _resolutionRe.firstMatch(n)?.group(1)?.toLowerCase();
  if (r != null) {
    res = switch (r) {
      '4320p' || '2160p' || '8k' || '4k' || 'uhd' => VideoResolution.uhd,
      '1440p' || '1080p' || '1080i' || 'fhd' => VideoResolution.fullHd,
      'full hd' || 'fullhd' => VideoResolution.fullHd,
      '720p' || 'hd' => VideoResolution.hd,
      _ => VideoResolution.sd,
    };
  }
  final h = _hdrRe.firstMatch(n)?.group(1)?.toLowerCase();
  final dv = h != null && (h.startsWith('dolby') || h == 'dovi' || h == 'dv');
  final c = _codecRe.firstMatch(n)?.group(1)?.toLowerCase().replaceAll('.', '');
  final codec = switch (c) {
    null => null,
    'x265' || 'h265' || 'hevc' => 'HEVC',
    'x264' || 'h264' || 'avc' => 'H.264',
    'av1' => 'AV1',
    'vp9' => 'VP9',
    _ => 'XviD',
  };
  final s = _sourceRe.firstMatch(n)?.group(1)?.toLowerCase();
  final source = switch (s) {
    null => null,
    'bluray' || 'blu-ray' || 'bdrip' || 'brrip' => 'BluRay',
    'bdremux' || 'remux' => 'Remux',
    'web-dl' || 'webdl' || 'webrip' || 'web' => 'WEB',
    'hdtv' => 'HDTV',
    'dvdrip' || 'dvd' => 'DVD',
    // "TS" sozinho só conta junto de outros sinais de "release".
    'ts' => res != null || codec != null ? 'CAM' : null,
    _ => 'CAM',
  };
  return VideoQuality(
    resolution: res,
    hdr: h != null && !dv,
    dolbyVision: dv,
    codec: codec,
    source: source,
  );
}

// --- Nomes ---

const _junk = {
  '4320p', '2160p', '1440p', '1080p', '1080i', '720p', '576p', '540p', //
  '480p', '360p', '8k', '4k', 'uhd', 'fhd', 'hdr', 'hdr10', 'hdr10+', 'hlg',
  'dv', 'dovi', 'sdr', 'bluray', 'blu-ray', 'brrip', 'bdrip', 'bdremux',
  'webrip', 'web-dl', 'webdl', 'web', 'hdtv', 'dvdrip', 'dvd', 'remux',
  'x264', 'x265', 'h264', 'h265', 'h.264', 'h.265', 'hevc', 'avc', 'av1',
  'xvid', 'divx', 'vp9', '10bit', '8bit', 'aac', 'aac2', 'aac5', 'ac3',
  'eac3', 'dts', 'dd5', 'ddp', 'ddp5', 'dd', 'atmos', 'truehd', '6ch', '2ch',
  'proper', 'repack', 'extended', 'unrated', 'remastered', 'dublado',
  'legendado', 'dual', 'multi', 'nf', 'amzn', 'dsnp', 'hmax', 'atvp',
  'imax', 'hdrip', 'camrip', 'cam', 'hdcam', 'hc', 'internal', 'limited',
  'yts', 'yts.mx', 'yts.am', 'yts.lt', 'yify', 'rarbg', 'galaxyrg', 'psa',
  'retail', 'dksubs', 'nordic', 'esub', 'esubs', 'msubs', 'hybrid', 'mp4',
  'mkv', 'avi', 'complete', 'completa', 'completo',
};

final _yearRe = RegExp(r'(?<![0-9])(19[0-9]{2}|20[0-9]{2})(?![0-9])');
final _idRe = RegExp(
  r'[\[{(]\s*(imdbid|tmdbid|tvdbid|imdb|tmdb|tvdb)\s*[-=: ]\s*(tt\d+|\d+)\s*[\]})]',
  caseSensitive: false,
);

/// "- Libreflix", "- YouTube" e afins no fim do nome.
final _siteTail = RegExp(
  r'\s*[-–|]\s*(libreflix|youtube|netflix|vimeo|archive\.org|dailymotion|legendado|dublado)\s*$',
  caseSensitive: false,
);

/// "Ação ‧ 1h 34m", "Musical-Infantil": durações ignoradas.
final _durationRe = RegExp(
  r'^\d+\s*h(\s*\d+\s*m(in)?)?$|^\d+\s*m(in)?$',
  caseSensitive: false,
);

/// Título, ano, IDs e etiquetas tirados de um nome de ficheiro ou pasta.
class CleanName {
  const CleanName(
    this.title, {
    this.year,
    this.ids = const {},
    this.tags = const [],
  });
  final String title;
  final int? year;

  /// `{'imdb': 'tt123', 'tmdb': '456'}` quando o nome os traz.
  final Map<String, String> ids;

  /// Texto depois de "‧" ou "|" (normalmente géneros).
  final List<String> tags;
}

CleanName cleanName(String raw) {
  var s = raw.replaceAll('꞉', ':').replaceAll('：', ':');
  final ids = <String, String>{};
  for (final m in _idRe.allMatches(s)) {
    final key = m.group(1)!.toLowerCase().replaceAll('id', '');
    ids[key] = m.group(2)!;
  }
  s = s.replaceAll(_idRe, ' ');
  // Etiquetas: "Anastasia 1997 ‧ Musical-Infantil ‧ 1h 34m".
  final tags = <String>[];
  final pieces = s.split(RegExp(r'\s*[‧•|]\s*'));
  if (pieces.length > 1) {
    s = pieces.first;
    for (final t in pieces.skip(1)) {
      final tag = t.trim();
      if (tag.isNotEmpty && !_durationRe.hasMatch(tag)) tags.add(tag);
    }
  }
  // "[Eng Sub] Título", "[Grupo] Título".
  s = s.replaceFirst(RegExp(r'^\s*(\[[^\]]*\]\s*)+'), '');
  s = s.replaceFirst(_siteTail, '');
  // Cópias: "Título(1)", "Título - Cópia".
  s = s
      .replaceFirst(RegExp(r'\s*\(\d\)\s*$'), '')
      .replaceFirst(
        RegExp(
          r'\s*-\s*(c[óo]pia|copy)(\s*\(\d+\))?\s*$',
          caseSensitive: false,
        ),
        '',
      );
  // Pontos e sublinhados como espaços (nomes de "release"); "..." fica.
  if (!s.contains(' ') || RegExp(r'\w\.\w+\.\w').hasMatch(s)) {
    s = s
        .replaceAll('...', '\u0000')
        .replaceAll(RegExp(r'[._]'), ' ')
        .replaceAll('\u0000', '...');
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
  // Também corta no primeiro termo técnico ou no primeiro "[".
  final bracket = s.indexOf('[');
  if (bracket > 0 && bracket < cut) cut = bracket;
  final words = RegExp(r'[^\s\[\]()]+').allMatches(s);
  for (final w in words) {
    if (w.start == 0) continue;
    final word = w.group(0)!.toLowerCase().replaceFirst(RegExp(r'[,;]$'), '');
    if (_junk.contains(word) && w.start < cut) {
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
  title = title.replaceAll(RegExp(r'[\s\-–(:]+$'), '').trim();
  if (title.isEmpty) title = raw.trim();
  return CleanName(_tidyCase(title), year: year, ids: ids, tags: tags);
}

/// "REVAMP THE UNDEAD STORY" → "Revamp The Undead Story" (siglas e
/// numerais romanos ficam).
String _tidyCase(String title) {
  final letters = title.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '');
  if (letters.length < 4 || letters != letters.toUpperCase()) return title;
  return title.replaceAllMapped(RegExp(r'[A-Za-zÀ-ÿ]+'), (m) {
    final w = m.group(0)!;
    if (RegExp(r'^[IVXLC]+$').hasMatch(w) && w.length <= 4) return w;
    if (w.length <= 2 && m.start > 0) return w.toLowerCase();
    return w[0] + w.substring(1).toLowerCase();
  });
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
  final q = qualityOfName(fileBase);
  return q.resolution == null ? null : q.label;
}

// --- Episódios ---

/// Episódio reconhecido no nome.
class EpisodeRef {
  const EpisodeRef(
    this.season,
    this.episode, {
    this.lastEpisode,
    this.prefix,
    this.part,
    this.parts,
  });
  final int season, episode;
  final int? lastEpisode;

  /// Texto antes do código (normalmente o nome da série).
  final String? prefix;

  /// Parte de um episódio dividido (`[14]` = parte 1 de 4).
  final int? part, parts;
}

final _sxe = RegExp(
  r'(?<![a-z0-9])s(\d{1,2})[ ._\-]*e(\d{1,3})(?:[ ._\-]*(?:e|-)(\d{1,3}))?(?![0-9])',
  caseSensitive: false,
);
final _nxn = RegExp(
  r'(?<![0-9a-z])(\d{1,2})x(\d{2,3})(?![0-9])',
  caseSensitive: false,
);

/// "EP.1", "Episode 3", "Episódio 12", "Capítulo 4": conta mesmo sem
/// pasta de temporada quando há mais de um na mesma pasta.
final _epWord = RegExp(
  r'(?<![a-z])(?:ep|episode|episódio|episodio|capítulo|capitulo|cap)[ ._\-]*(\d{1,4})(?![0-9])',
  caseSensitive: false,
);

/// "E05" sozinho: só dentro de uma pasta de temporada.
final _eOnly = RegExp(r'(?<![a-z])e(\d{1,3})(?![0-9])', caseSensitive: false);

final _specialRe = RegExp(
  r'(?<![a-z])(special|especial|ova|sp)(?![a-z])',
  caseSensitive: false,
);
final _seasonFolder = RegExp(
  r'^(?:season|temporada|saison|staffel|series|s)[ ._\-]*(\d{1,2})$',
  caseSensitive: false,
);
final _seasonInName = RegExp(
  r'(?<![a-z0-9])(?:s(\d{1,2})(?![0-9e])|(?:season|temporada|saison|staffel)[ ._\-]*(\d{1,2})(?![0-9]))',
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

/// Temporada dentro de um nome mais longo: `Alien Earth (2025) S01 (1080p)`
/// ou `Paradise Season 1 Mp4 1080p`. Devolve o nome da série e o número.
(String, int)? seasonInFolderName(String name) {
  if (seasonOfFolder(name) != null) return null;
  final m = _seasonInName.firstMatch(name);
  if (m == null || m.start == 0) return null;
  // "S01E01" num nome de pasta é um episódio, não uma temporada.
  if (_sxe.hasMatch(name)) return null;
  final season = int.parse(m.group(1) ?? m.group(2)!);
  final show = name.substring(0, m.start).trim();
  if (show.isEmpty) return null;
  return (show, season);
}

/// Parte de um ficheiro dividido: `[14]` (1 de 4), `(2/4)`, `Parte 2`,
/// `CD1`, `Disc 2`.
(int, int?)? partOf(String name) {
  final pack = RegExp(r'\[(\d)(\d)\]').firstMatch(name);
  if (pack != null) {
    final a = int.parse(pack.group(1)!), b = int.parse(pack.group(2)!);
    if (a >= 1 && b >= 2 && a <= b) return (a, b);
  }
  final slash = RegExp(
    r'[(\[]\s*(\d{1,2})\s*(?:/|de|of)\s*(\d{1,2})\s*[)\]]',
  ).firstMatch(name);
  if (slash != null) {
    final a = int.parse(slash.group(1)!), b = int.parse(slash.group(2)!);
    if (a >= 1 && a <= b) return (a, b);
  }
  final word = RegExp(
    r'(?<![a-z])(?:part|parte|pt|cd|disc|disco)[ ._\-]*(\d{1,2})(?![0-9])',
    caseSensitive: false,
  ).firstMatch(name);
  if (word != null) return (int.parse(word.group(1)!), null);
  return null;
}

/// Episódio pelo nome. [folderSeason] = temporada da pasta (se houver);
/// [looseEpisodes] = a pasta tem vários ficheiros com "EP 1", "EP 2"…
EpisodeRef? episodeOf(
  String fileBase, {
  int? folderSeason,
  bool looseEpisodes = false,
}) {
  final part = partOf(fileBase);
  final m = _sxe.firstMatch(fileBase);
  if (m != null) {
    return EpisodeRef(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      lastEpisode: m.group(3) == null ? null : int.parse(m.group(3)!),
      prefix: fileBase.substring(0, m.start),
      part: part?.$1,
      parts: part?.$2,
    );
  }
  final n = _nxn.firstMatch(fileBase);
  if (n != null) {
    return EpisodeRef(
      int.parse(n.group(1)!),
      int.parse(n.group(2)!),
      prefix: fileBase.substring(0, n.start),
      part: part?.$1,
      parts: part?.$2,
    );
  }
  if (folderSeason != null || looseEpisodes) {
    final w = _epWord.firstMatch(fileBase);
    if (w != null) {
      return EpisodeRef(
        folderSeason ?? 1,
        int.parse(w.group(1)!),
        prefix: fileBase.substring(0, w.start),
        part: part?.$1,
        parts: part?.$2,
      );
    }
  }
  if (folderSeason != null) {
    final e = _eOnly.firstMatch(fileBase);
    if (e != null) {
      return EpisodeRef(
        folderSeason,
        int.parse(e.group(1)!),
        prefix: fileBase.substring(0, e.start),
        part: part?.$1,
        parts: part?.$2,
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

// --- Tipos de conteúdo pelo nome ---

final _documentaryRe = RegExp(
  r'documentár|documentar|documentaire|documentary|documentaries|(?<![a-z])docu(?![a-z])|(?<![a-z])docs?(?![a-z])',
  caseSensitive: false,
);

/// Pasta que junta vários cursos ("Cursos", "Vídeo-aulas", "Udemy").
final _courseContainerRe = RegExp(
  r'^(meus |my )?(cursos?|courses?|v[íi]deo[ -]?aulas?|aulas|treinamentos?|trainings?|tutori(al|ais|als)|forma[çc][õo]es|formações|udemy|coursera|alura|domestika|skillshare|hotmart|masterclass(es)?|webinars?|palestras|bootcamps?)$',
  caseSensitive: false,
);

/// Pasta de um curso ("Curso de Excel", "Python Course", "Masterclass X").
final _courseRe = RegExp(
  r'(?<![a-z])(curso|course|video ?aulas?|vídeo[ -]?aulas?|masterclass|bootcamp|treinamento|training|tutorial|workshop|forma[çc][ãa]o|mentoria|webinar|udemy|alura|coursera|domestika|skillshare)(?![a-z])',
  caseSensitive: false,
);

/// Módulos e aulas: "Módulo 01", "Section 2", "Aula 3", "Lesson 4".
final _moduleRe = RegExp(
  r'^\s*(\d{1,3}\s*[-._)]\s*)?(m[óo]dulo|module|section|se[çc][ãa]o|sec[çc][ãa]o|unidade|unit|cap[íi]tulo|chapter|semana|week|parte|part|n[íi]vel|level)[ ._\-]*\d',
  caseSensitive: false,
);
final _lessonRe = RegExp(
  r'^\s*(\d{1,3}\s*[-._)]\s*)?(aula|lesson|li[çc][ãa]o|lecture|class|video ?aula|vídeo ?aula|tutorial|exerc[íi]cio|exercise)[ ._\-]*\d',
  caseSensitive: false,
);

final _audiobookRe = RegExp(
  r'(?<![a-z])(audio ?books?|audiolivros?|áudio ?livros?|audio ?livros?|livros?|books?|narrado|narrated|unabridged|abridged|podcasts?)(?![a-z])',
  caseSensitive: false,
);
final _musicRe = RegExp(
  r'(?<![a-z])(m[úu]sicas?|music|songs?|can[çc][õo]es|[áa]lbum|album|discografia|discography|playlist|mp3|flac|ost|soundtrack|banda sonora)(?![a-z])',
  caseSensitive: false,
);

/// Conteúdo adulto pelo nome da pasta ou do ficheiro.
final _adultRe = RegExp(
  r'(?<![a-z])(xxx|porn[a-z]*|pornô|porno|pornografia|adult[oa]s?|adults? only|só adultos|para adultos|\+18|18\+|nsfw|onlyfans|hentai|er[óo]tic[oa]s?|erotica|sexo|sex tape|brazzers|bangbros|pornhub|xvideos|xhamster|redtube|youporn|naughty ?america|reality ?kings|private ?gold|hustler|vixen|blacked|tushy|evil ?angel|playboy ?tv|camgirl|cam4|chaturbate|stripchat|milf|jav)(?![a-z])',
  caseSensitive: false,
);

bool looksAdultName(String name) => _adultRe.hasMatch(name);

/// Sinais de documentário no nome do ficheiro (produtoras e séries
/// conhecidas, "A história de…", "Making of").
final _documentaryNameRe = RegExp(
  r'(?<![a-z])(bbc ?(earth|four|two)?|national geographic|nat ?geo|discovery( channel)?|history channel|pbs|frontline|nova pbs|curiosity ?stream|smithsonian|dw documentary|al jazeera|planet earth|our planet|blue planet|making of|the story of|a hist[óo]ria d[aoe]s?|la historia de|the rise and fall|hist[óo]ria real)(?![a-z])',
  caseSensitive: false,
);

/// Documentário pelo nome das pastas e do ficheiro.
bool looksDocumentary(List<String> folders, String fileBase) =>
    folders.any(_documentaryRe.hasMatch) ||
    _documentaryRe.hasMatch(fileBase) ||
    _documentaryNameRe.hasMatch(fileBase.replaceAll(RegExp(r'[._]'), ' '));

/// Pastas sem significado para coleções.
final _genericFolder = RegExp(
  r'^(nova pasta|new folder|novo|nova|pasta|folder|downloads?|transfer[êe]ncias|filmes?|movies?|s[ée]ries|tv shows?|shows?|v[íi]deos?|media|m[íi]dia|multim[ée]dia|conte[úu]do|content|torrents?|completed|completos?|temp|tmp|backup|disco|hd|usb)(\s*\(\d+\))?$',
  caseSensitive: false,
);

const _genreWords = <String, String>{
  'ação': 'Ação',
  'acao': 'Ação',
  'action': 'Ação',
  'aventura': 'Aventura',
  'adventure': 'Aventura',
  'animação': 'Animação',
  'animacao': 'Animação',
  'animation': 'Animação',
  'animated': 'Animação',
  'anime': 'Animação',
  'desenhos': 'Animação',
  'cartoon': 'Animação',
  'cartoons': 'Animação',
  'infantil': 'Infantil',
  'infantis': 'Infantil',
  'kids': 'Infantil',
  'crianças': 'Infantil',
  'criancas': 'Infantil',
  'children': 'Infantil',
  'comédia': 'Comédia',
  'comedia': 'Comédia',
  'comedy': 'Comédia',
  'drama': 'Drama',
  'dramas': 'Drama',
  'terror': 'Terror',
  'horror': 'Terror',
  'suspense': 'Suspense',
  'thriller': 'Suspense',
  'ficção': 'Ficção científica',
  'ficcao': 'Ficção científica',
  'sci-fi': 'Ficção científica',
  'scifi': 'Ficção científica',
  'romance': 'Romance',
  'romântico': 'Romance',
  'romantico': 'Romance',
  'romantic': 'Romance',
  'musical': 'Musical',
  'musicais': 'Musical',
  'fantasia': 'Fantasia',
  'fantasy': 'Fantasia',
  'crime': 'Crime',
  'policial': 'Crime',
  'policiais': 'Crime',
  'guerra': 'Guerra',
  'war': 'Guerra',
  'western': 'Western',
  'faroeste': 'Western',
  'biografia': 'Biografia',
  'biográfico': 'Biografia',
  'biography': 'Biografia',
  'biopic': 'Biografia',
  'história': 'História',
  'historia': 'História',
  'histórico': 'História',
  'history': 'História',
  'família': 'Família',
  'familia': 'Família',
  'family': 'Família',
  'mistério': 'Mistério',
  'misterio': 'Mistério',
  'mystery': 'Mistério',
  'documentário': 'Documentário',
  'documentario': 'Documentário',
  'documentary': 'Documentário',
  'desporto': 'Desporto',
  'esporte': 'Desporto',
  'sports': 'Desporto',
  'clássicos': 'Clássicos',
  'classicos': 'Clássicos',
  'classics': 'Clássicos',
  'inspiradores': 'Inspiradores',
  'inspiracionais': 'Inspiradores',
  'tecnologia': 'Tecnologia',
  'tecnologias': 'Tecnologia',
  'technology': 'Tecnologia',
  'natureza': 'Natureza',
  'nature': 'Natureza',
  'religioso': 'Religioso',
  'gospel': 'Religioso',
  'stand-up': 'Comédia',
};

/// Géneros que aparecem num nome de pasta ou nas etiquetas do nome.
Set<String> genresIn(String text) {
  final found = <String>{};
  final lower = text.toLowerCase();
  if (lower.contains('ficção científica') ||
      lower.contains('ficcao cientifica') ||
      lower.contains('science fiction')) {
    found.add('Ficção científica');
  }
  for (final w in lower.split(
    RegExp(r'[^a-zà-ÿ+\-]+|(?<=[a-zà-ÿ])-(?=[a-zà-ÿ]{3})'),
  )) {
    final g = _genreWords[w];
    if (g != null) found.add(g);
  }
  return found;
}

/// Géneros do TMDB (IDs fixos) em português.
const tmdbGenres = <int, String>{
  28: 'Ação',
  12: 'Aventura',
  16: 'Animação',
  35: 'Comédia',
  80: 'Crime',
  99: 'Documentário',
  18: 'Drama',
  10751: 'Família',
  14: 'Fantasia',
  36: 'História',
  27: 'Terror',
  10402: 'Musical',
  9648: 'Mistério',
  10749: 'Romance',
  878: 'Ficção científica',
  10770: 'Filme de TV',
  53: 'Suspense',
  10752: 'Guerra',
  37: 'Western',
  10759: 'Ação',
  10762: 'Infantil',
  10763: 'Notícias',
  10764: 'Reality',
  10765: 'Ficção científica',
  10766: 'Novela',
  10767: 'Talk show',
  10768: 'Guerra',
};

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

/// Códigos ISO 639-1/639-2 e nomes (inglês e nativos) → código curto.
const _languageAliases = <String, List<String>>{
  'pt': [
    'pt',
    'por',
    'portuguese',
    'português',
    'portugues',
    'pt-pt',
    'ptpt',
    'pt_pt',
    'european',
  ],
  'pt-BR': [
    'pob',
    'pt-br',
    'ptbr',
    'pt_br',
    'brazilian',
    'brasileiro',
    'brazil',
  ],
  'en': ['en', 'eng', 'english', 'inglês', 'ingles'],
  'es': [
    'es',
    'spa',
    'spanish',
    'español',
    'espanol',
    'espanhol',
    'latin',
    'castellano',
    'es-419',
    'esl',
  ],
  'fr': [
    'fr',
    'fre',
    'fra',
    'french',
    'français',
    'francais',
    'francês',
    'canadian',
  ],
  'it': ['it', 'ita', 'italian', 'italiano'],
  'de': ['de', 'ger', 'deu', 'german', 'deutsch', 'alemão'],
  'nl': ['nl', 'dut', 'nld', 'dutch', 'nederlands', 'flemish'],
  'ru': ['ru', 'rus', 'russian'],
  'ar': ['ar', 'ara', 'arabic'],
  'zh': ['zh', 'chi', 'zho', 'chinese', 'chs', 'cht', 'mandarin', 'cantonese'],
  'ja': ['ja', 'jpn', 'japanese'],
  'ko': ['ko', 'kor', 'korean'],
  'tr': ['tr', 'tur', 'turkish'],
  'pl': ['pl', 'pol', 'polish'],
  'ro': ['ro', 'rum', 'ron', 'romanian'],
  'el': ['el', 'gre', 'ell', 'greek'],
  'hi': ['hin', 'hindi'],
  'cs': ['cs', 'cze', 'ces', 'czech'],
  'da': ['da', 'dan', 'danish'],
  'fi': ['fi', 'fin', 'finnish'],
  'sv': ['sv', 'swe', 'swedish'],
  'no': ['no', 'nor', 'nob', 'nno', 'norwegian'],
  'hu': ['hu', 'hun', 'hungarian'],
  'hr': ['hr', 'hrv', 'scr', 'croatian'],
  'sr': ['sr', 'srp', 'scc', 'serbian'],
  'sl': ['sl', 'slv', 'slovenian'],
  'sk': ['sk', 'slo', 'slk', 'slovak'],
  'bg': ['bg', 'bul', 'bulgarian'],
  'uk': ['uk', 'ukr', 'ukrainian'],
  'he': ['he', 'heb', 'hebrew'],
  'th': ['th', 'tha', 'thai'],
  'vi': ['vi', 'vie', 'vietnamese'],
  'id': ['id', 'ind', 'indonesian'],
  'ms': ['ms', 'may', 'msa', 'malay'],
  'ml': ['ml', 'mal', 'malayalam'],
  'ta': ['ta', 'tam', 'tamil'],
  'te': ['te', 'tel', 'telugu'],
  'bn': ['bn', 'ben', 'bengali'],
  'fil': ['fil', 'tl', 'tgl', 'filipino', 'tagalog'],
  'fa': ['fa', 'per', 'fas', 'persian', 'farsi'],
  'et': ['et', 'est', 'estonian'],
  'lv': ['lv', 'lav', 'latvian'],
  'lt': ['lt', 'lit', 'lithuanian'],
  'is': ['is', 'ice', 'isl', 'icelandic'],
  'ca': ['ca', 'cat', 'catalan', 'català'],
  'eu': ['eu', 'baq', 'eus', 'basque'],
  'gl': ['gl', 'glg', 'galician'],
};

final _languages = {
  for (final e in _languageAliases.entries)
    for (final alias in e.value) alias: e.key,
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
  'cs': 'Čeština',
  'da': 'Dansk',
  'fi': 'Suomi',
  'sv': 'Svenska',
  'no': 'Norsk',
  'hu': 'Magyar',
  'hr': 'Hrvatski',
  'sr': 'Srpski',
  'sl': 'Slovenščina',
  'sk': 'Slovenčina',
  'bg': 'Български',
  'uk': 'Українська',
  'he': 'עברית',
  'th': 'ไทย',
  'vi': 'Tiếng Việt',
  'id': 'Bahasa Indonesia',
  'ms': 'Bahasa Melayu',
  'ml': 'മലയാളം',
  'ta': 'தமிழ்',
  'te': 'తెలుగు',
  'bn': 'বাংলা',
  'fil': 'Filipino',
  'fa': 'فارسی',
  'et': 'Eesti',
  'lv': 'Latviešu',
  'lt': 'Lietuvių',
  'is': 'Íslenska',
  'ca': 'Català',
  'eu': 'Euskara',
  'gl': 'Galego',
};

String? languageName(String? code) =>
    code == null ? null : _languageNames[code] ?? code;

/// Lê língua e etiquetas do que vem depois do nome do vídeo
/// (`.pt.forced`, `_English`, `.en.sdh`, `Brazilian (Forced).por`).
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

// --- Capas ---

const _posterNames = {
  'poster', 'folder', 'cover', 'capa', 'front', 'movie', 'show', 'default', //
  'albumart', 'albumartsmall', 'thumb', 'thumbnail', 'artwork',
};

/// Imagem de capa de uma pasta: `poster.jpg`, `folder.jpg`, `cover.jpg`…
String? folderPoster(List<String> images) {
  String? best;
  var bestRank = 99;
  for (final img in images) {
    final n = contextFor(img).basenameWithoutExtension(img).toLowerCase();
    final rank = _posterNames.toList().indexOf(n);
    if (rank >= 0 && rank < bestRank) {
      best = img;
      bestRank = rank;
    }
  }
  return best;
}

/// Capa de um vídeo: `<vídeo>.jpg`, `<vídeo>-poster.jpg`, a capa da pasta,
/// ou a única imagem quando o vídeo está sozinho na pasta.
String? posterForVideo(
  String video, {
  required List<String> images,
  required bool onlyVideo,
}) {
  final ctx = contextFor(video);
  final base = ctx.basenameWithoutExtension(video).toLowerCase();
  for (final suffix in ['', '-poster', '.poster', '-cover', '-thumb']) {
    for (final img in images) {
      if (ctx.basenameWithoutExtension(img).toLowerCase() == '$base$suffix') {
        return img;
      }
    }
  }
  final folder = folderPoster(images);
  if (folder != null) return folder;
  if (onlyVideo) {
    final rest = images
        .where(
          (i) => !RegExp(
            r'(fanart|backdrop|banner|logo|clearart|landscape|screen)',
            caseSensitive: false,
          ).hasMatch(ctx.basename(i)),
        )
        .toList();
    if (rest.length == 1) return rest.first;
  }
  return null;
}

// --- Índice ---

/// Um ficheiro de vídeo ou áudio encontrado numa fonte.
class LocalFile {
  const LocalFile({
    required this.path,
    required this.size,
    required this.modified,
    this.subtitles = const [],
    this.poster,
    this.probe,
    this.duration,
  });
  final String path;
  final int size;
  final DateTime modified;
  final List<LocalSubtitle> subtitles;

  /// Imagem de capa encontrada ao lado.
  final String? poster;

  /// Qualidade lida do próprio ficheiro (tamanho da imagem, HDR, codec).
  final VideoQuality? probe;

  /// Duração lida do ficheiro, quando o formato a traz no cabeçalho.
  final Duration? duration;

  bool get isAudio => audioExtensions.contains(_ext(path));

  /// Qualidade pelo nome do ficheiro e da pasta, corrigida pelo ficheiro.
  VideoQuality get quality {
    final ctx = contextFor(path);
    final named = qualityOfName(
      '${ctx.basename(ctx.dirname(path))} ${ctx.basenameWithoutExtension(path)}',
    );
    return probe == null ? named : named.merge(probe!);
  }

  LocalFile copyWith({
    VideoQuality? probe,
    Duration? duration,
    List<LocalSubtitle>? subtitles,
  }) => LocalFile(
    path: path,
    size: size,
    modified: modified,
    subtitles: subtitles ?? this.subtitles,
    poster: poster,
    probe: probe ?? this.probe,
    duration: duration ?? this.duration,
  );

  Map<String, Object?> toJson() => {
    'path': path,
    'size': size,
    'mod': modified.millisecondsSinceEpoch,
    if (subtitles.isNotEmpty) 'subs': [for (final s in subtitles) s.toJson()],
    if (poster != null) 'poster': poster,
    if (probe != null)
      'probe': {
        if (probe!.width != null) 'w': probe!.width,
        if (probe!.height != null) 'h': probe!.height,
        if (probe!.hdr) 'hdr': true,
        if (probe!.dolbyVision) 'dv': true,
        if (probe!.codec != null) 'codec': probe!.codec,
      },
    if (duration != null) 'dur': duration!.inSeconds,
  };

  static LocalFile? fromJson(Object? data) {
    if (data is! Map || data['path'] is! String) return null;
    VideoQuality? probe;
    final pr = data['probe'];
    if (pr is Map) {
      final w = pr['w'] is int ? pr['w'] as int : null;
      final h = pr['h'] is int ? pr['h'] as int : null;
      probe = VideoQuality(
        width: w,
        height: h,
        resolution: w != null && h != null
            ? VideoResolution.ofSize(w, h)
            : null,
        hdr: pr['hdr'] == true,
        dolbyVision: pr['dv'] == true,
        codec: pr['codec'] is String ? pr['codec'] as String : null,
      );
    }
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
      poster: data['poster'] is String ? data['poster'] as String : null,
      probe: probe,
      duration: data['dur'] is int
          ? Duration(seconds: data['dur'] as int)
          : null,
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

/// Filme, série, curso ou livro do catálogo.
abstract class LocalTitle {
  LocalTitle({
    required this.key,
    required this.title,
    this.year,
    this.ids = const {},
    required this.category,
    required this.sourceId,
    this.adult = false,
  });
  final String key, sourceId;
  String title;
  int? year;
  final Map<String, String> ids;
  LocalCategory category;

  /// Adulto: só aparece com o PIN, nunca no perfil Crianças nem no
  /// histórico.
  bool adult;

  /// O TMDB foi procurado e não encontrou nada (vai para "Por rever").
  bool tmdbMissing = false;

  /// O utilizador já confirmou ou corrigiu este título.
  bool reviewed = false;

  /// Título duvidoso: sem ano (filmes), nome muito curto ou sem resultado
  /// no TMDB. Cursos, livros e música não entram.
  bool get needsReview {
    if (reviewed) return false;
    if (category == LocalCategory.course || category.isAudio) return false;
    final letters = title.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '');
    return tmdbMissing ||
        letters.length < 3 ||
        (!isShow && year == null && poster == null);
  }

  /// Documentário por escolha do utilizador (tipo da fonte ou pasta
  /// "Documentários"): o TMDB não o muda.
  bool documentaryByFolder = false;

  /// Pastas onde o utilizador o arrumou ("FILMES 2024", "Underworld").
  final collections = <String>{};
  final genres = <String>{};

  /// Capa (ficheiro local ou endereço do TMDB) e texto do TMDB.
  String? poster, backdrop, overview;
  double? rating;

  List<LocalVideo> get videos;
  bool get isShow;

  bool get documentary => category == LocalCategory.documentary;

  DateTime get added =>
      videos.map((v) => v.file.modified).reduce((a, b) => a.isAfter(b) ? a : b);

  String get displayTitle => year == null ? title : '$title ($year)';

  bool get hasSubtitles => videos.any((v) => v.file.subtitles.isNotEmpty);

  Set<String> get subtitleLanguages => {
    for (final v in videos)
      for (final s in v.file.subtitles) ?s.language,
  };

  /// Melhor qualidade entre as versões/episódios.
  VideoQuality get quality {
    VideoQuality? best;
    for (final v in videos) {
      final q = v.file.quality;
      if (best == null ||
          (q.resolution?.index ?? -1) > (best.resolution?.index ?? -1) ||
          (q.resolution == best.resolution && q.hdr && !best.hdr)) {
        best = q;
      }
    }
    return best ?? const VideoQuality();
  }

  /// Miniatura tirada do próprio vídeo (só sem capa nem TMDB).
  String? thumb;

  /// Chaves dos títulos juntados a este (para "Desfazer junção").
  final merged = <String>{};

  /// Título criado por "Separar" (chave `split:<pasta>`).
  bool get isSplit => key.startsWith('split:');

  /// Capa: a do TMDB/escolhida, senão a primeira imagem ao lado, senão a
  /// miniatura tirada do vídeo.
  String? get cover =>
      poster ?? videos.map((v) => v.file.poster).nonNulls.firstOrNull ?? thumb;

  /// O vídeo de onde se tira a miniatura: o 1.º episódio ou a melhor versão.
  LocalVideo? get thumbSource {
    if (adult || videos.isEmpty) return null;
    // Música/livros: a capa que vem dentro do 1.º ficheiro (MP3/M4A/FLAC).
    if (category.isAudio) return videos.first;
    for (final v in videos) {
      if (!v.file.isAudio) return v;
    }
    return null;
  }

  int get totalSize => videos.fold(0, (n, v) => n + v.file.size);

  /// Texto para a pesquisa.
  String get searchText =>
      '$title ${year ?? ''} ${collections.join(' ')} ${genres.join(' ')}'
          .toLowerCase();
}

class LocalMovie extends LocalTitle {
  LocalMovie({
    required super.key,
    required super.title,
    super.year,
    super.ids,
    required super.category,
    required super.sourceId,
    super.adult,
  });
  final versions = <LocalVideo>[];

  @override
  List<LocalVideo> get videos => versions;
  @override
  bool get isShow => false;
}

class LocalEpisode {
  LocalEpisode({
    required this.season,
    required this.episode,
    this.lastEpisode,
    this.part,
    this.parts,
    required this.title,
    required this.video,
    this.group,
  });
  int season, episode;
  final int? lastEpisode, part, parts;
  final String title;
  final LocalVideo video;

  /// Módulo de um curso ou disco de um livro (pasta); vira "temporada".
  final String? group;

  String get code {
    final s = season.toString().padLeft(2, '0');
    final e = episode.toString().padLeft(2, '0');
    final last = lastEpisode == null
        ? ''
        : '-E${lastEpisode.toString().padLeft(2, '0')}';
    return 'S${s}E$e$last';
  }

  /// "Parte 1/4".
  String? get partLabel => part == null
      ? null
      : parts == null
      ? 'Parte $part'
      : 'Parte $part/$parts';
}

class LocalShow extends LocalTitle {
  LocalShow({
    required super.key,
    required super.title,
    super.year,
    super.ids,
    required super.category,
    required super.sourceId,
    super.adult,
  });
  final episodes = <LocalEpisode>[];

  /// Nomes dos módulos (cursos) ou discos (livros) por número.
  final seasonNames = <int, String>{};

  @override
  List<LocalVideo> get videos => [for (final e in episodes) e.video];
  @override
  bool get isShow => true;

  /// Temporadas por ordem; os especiais (0) ficam no fim.
  List<int> get seasons {
    final all = {for (final e in episodes) e.season}.toList()
      ..sort((a, b) => a == 0 ? 1 : (b == 0 ? -1 : a.compareTo(b)));
    return all;
  }

  /// Episódios por ordem de ver (temporada, episódio, parte; especiais no
  /// fim).
  List<LocalEpisode> get ordered => [
    for (final s in seasons)
      ...episodes.where((e) => e.season == s).toList()..sort((a, b) {
        final c = a.episode.compareTo(b.episode);
        if (c != 0) return c;
        final d = (a.part ?? 0).compareTo(b.part ?? 0);
        return d != 0 ? d : naturalCompare(a.video.path, b.video.path);
      }),
  ];

  /// "Temporada 1", "Módulo: Introdução", "Especiais".
  String seasonLabel(int n) {
    final named = seasonNames[n];
    if (named != null) return named;
    if (n == 0) return 'Especiais';
    return 'Temporada $n';
  }
}

/// Correção feita à mão num título (tipo, adulto).
class TitleOverride {
  const TitleOverride({this.category, this.adult, this.reviewed = false});
  final LocalCategory? category;
  final bool? adult;

  /// "Está certo": sai da fila "Por rever".
  final bool reviewed;

  bool get isEmpty => category == null && adult == null && !reviewed;

  Map<String, Object?> toJson() => {
    if (category != null) 'cat': category!.name,
    if (adult != null) 'adult': adult,
    if (reviewed) 'ok': true,
  };

  static TitleOverride? fromJson(Object? data) {
    if (data is! Map) return null;
    return TitleOverride(
      category: LocalCategory.byName(data['cat'] as String?),
      adult: data['adult'] is bool ? data['adult'] as bool : null,
      reviewed: data['ok'] == true,
    );
  }
}

/// Biblioteca organizada a partir dos ficheiros de todas as fontes.
class LocalCatalog {
  final movies = <LocalMovie>[];
  final shows = <LocalShow>[];

  List<LocalTitle> get titles => [...movies, ...shows];

  /// Títulos de um tipo; os adultos só com [adult].
  List<LocalTitle> inCategory(LocalCategory c, {bool adult = false}) => [
    for (final t in titles)
      if (t.category == c && (adult || !t.adult)) t,
  ];

  List<LocalTitle> get adultTitles => [
    for (final t in titles)
      if (t.adult) t,
  ];

  List<LocalMovie> get films => [
    for (final m in movies)
      if (m.category == LocalCategory.film && !m.adult) m,
  ];
  List<LocalShow> get series => [
    for (final s in shows)
      if (s.category == LocalCategory.series && !s.adult) s,
  ];
  List<LocalMovie> get documentaryFilms => [
    for (final m in movies)
      if (m.documentary && !m.adult) m,
  ];
  List<LocalShow> get documentarySeries => [
    for (final s in shows)
      if (s.documentary && !s.adult) s,
  ];

  int get videoCount =>
      movies.fold(0, (n, m) => n + m.versions.length) +
      shows.fold(0, (n, s) => n + s.episodes.length);

  bool get isEmpty => movies.isEmpty && shows.isEmpty;

  LocalTitle? byKey(String key) =>
      titles.where((t) => t.key == key).firstOrNull;

  /// Separar e juntar feitos à mão. [splits]: pasta → nome do novo título
  /// (os vídeos dessa pasta saem do título onde estavam). [merges]: chave
  /// do título que desaparece → chave do título que fica com os vídeos.
  void applyGrouping({
    Map<String, String> splits = const {},
    Map<String, String> merges = const {},
  }) {
    // Separar: a pasta mais funda ganha.
    final folders = splits.keys.toList()..sort((a, b) => b.length - a.length);
    final made = <String, LocalTitle>{};
    for (final t in titles) {
      if (t.key.startsWith('split:')) continue;
      for (final v in [...t.videos]) {
        final ctx = contextFor(v.path);
        final folder = folders
            .where((f) => ctx.isWithin(f, v.path))
            .firstOrNull;
        if (folder == null) continue;
        final key = 'split:$folder';
        final into = made[key] ??= _newLike(t, key, splits[folder]!);
        _moveVideo(t, into, v);
      }
    }
    movies.removeWhere((m) => m.versions.isEmpty);
    shows.removeWhere((s) => s.episodes.isEmpty);

    // Juntar (segue cadeias: A→B e B→C fica tudo em C).
    String finalKey(String k) {
      var key = k;
      for (var i = 0; i < 10 && merges.containsKey(key); i++) {
        key = merges[key]!;
      }
      return key;
    }

    for (final from in merges.keys) {
      final a = byKey(from);
      final b = byKey(finalKey(from));
      if (a == null || b == null || identical(a, b)) continue;
      for (final v in [...a.videos]) {
        _moveVideo(a, b, v);
      }
      b.collections.addAll(a.collections);
      b.genres.addAll(a.genres);
      b.merged.add(a.key);
    }
    movies.removeWhere((m) => m.versions.isEmpty);
    shows.removeWhere((s) => s.episodes.isEmpty);
  }

  LocalTitle _newLike(LocalTitle t, String key, String name) {
    final n = cleanName(name);
    final title = n.title.isEmpty ? name.trim() : n.title;
    final LocalTitle out = t is LocalShow
        ? (LocalShow(
            key: key,
            title: title,
            year: n.year,
            category: t.category,
            sourceId: t.sourceId,
            adult: t.adult,
          )..seasonNames.addAll(t.seasonNames))
        : LocalMovie(
            key: key,
            title: title,
            year: n.year,
            category: t.category,
            sourceId: t.sourceId,
            adult: t.adult,
          );
    out.collections.addAll(t.collections);
    out.reviewed = true;
    if (out is LocalShow) {
      shows.add(out);
    } else {
      movies.add(out as LocalMovie);
    }
    return out;
  }

  /// Passa um vídeo de [from] para [to]. Episódio para filme vira versão;
  /// filme para série vira episódio especial.
  static void _moveVideo(LocalTitle from, LocalTitle to, LocalVideo v) {
    LocalEpisode? episode;
    if (from is LocalShow) {
      final i = from.episodes.indexWhere((e) => identical(e.video, v));
      if (i >= 0) episode = from.episodes.removeAt(i);
    } else if (from is LocalMovie) {
      from.versions.remove(v);
    }
    if (to is LocalShow) {
      to.episodes.add(
        episode ??
            LocalEpisode(
              season: 0,
              episode: to.episodes.where((e) => e.season == 0).length + 1,
              title: from.title,
              video: v,
            ),
      );
    } else if (to is LocalMovie) {
      to.versions.add(
        v.label != null || episode == null
            ? v
            : LocalVideo(v.file, label: episode.code),
      );
    }
  }

  /// Aplica as correções feitas à mão: primeiro as das pastas (da mais
  /// alta para a mais funda), depois as de cada título.
  void applyOverrides(
    Map<String, TitleOverride> overrides, {
    Map<String, TitleOverride> folders = const {},
  }) {
    final rules = folders.keys.toList()..sort((a, b) => a.length - b.length);
    for (final t in titles) {
      final path = t.videos.isEmpty ? null : t.videos.first.path;
      if (path != null) {
        final ctx = contextFor(path);
        for (final folder in rules) {
          if (!ctx.isWithin(folder, path)) continue;
          _apply(t, folders[folder]!, byFolder: true);
        }
      }
      final o = overrides[t.key];
      if (o != null) _apply(t, o);
    }
  }

  static void _apply(LocalTitle t, TitleOverride o, {bool byFolder = false}) {
    final c = o.category;
    if (c != null) {
      // Numa pasta, "Filmes" e "Séries" querem dizer "normal": cada título
      // fica filme ou série conforme o que é.
      t.category =
          byFolder && (c == LocalCategory.film || c == LocalCategory.series)
          ? (t.isShow ? LocalCategory.series : LocalCategory.film)
          : c;
      if (c == LocalCategory.documentary) t.documentaryByFolder = true;
    }
    if (o.adult != null) t.adult = o.adult!;
    if (!byFolder && !o.isEmpty) t.reviewed = true;
    if (byFolder) t.reviewed = true;
  }
}

String _key(String title, int? year) =>
    '${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9à-ÿ]+'), ' ').trim()}'
    '|${year ?? ''}';

/// Coleções: pastas entre a fonte e o título, sem as genéricas.
Iterable<String> _collections(List<String> folders) sync* {
  for (final f in folders) {
    final name = f.trim();
    if (name.isEmpty || _genericFolder.hasMatch(name)) continue;
    if (seasonOfFolder(name) != null) continue;
    if (_courseContainerRe.hasMatch(name)) continue;
    yield _tidyCase(name);
  }
}

String _lessonTitle(String base) {
  final t = base
      .replaceAll('_', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(_siteTail, '')
      .trim();
  return _tidyCase(t);
}

/// Organiza os ficheiros de uma fonte em filmes, séries, cursos e livros.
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
  final rootName = ctx.basename(root);
  // Quantos vídeos há em cada pasta e quantos têm "EP N".
  final perFolder = <String, int>{};
  final epWords = <String, int>{};
  for (final f in files) {
    final dir = ctx.dirname(f.path);
    perFolder[dir] = (perFolder[dir] ?? 0) + 1;
    if (_epWord.hasMatch(ctx.basenameWithoutExtension(f.path))) {
      epWords[dir] = (epWords[dir] ?? 0) + 1;
    }
  }

  LocalShow showFor(
    CleanName name,
    LocalCategory category, {
    required bool adult,
    String? keyPrefix,
  }) {
    final key = '${keyPrefix ?? ''}${_key(name.title, name.year)}';
    final show = showByKey[key] ??= LocalShow(
      key: key,
      title: name.title,
      year: name.year,
      ids: name.ids,
      category: category,
      sourceId: sourceId,
      adult: adult,
    );
    if (!catalog.shows.contains(show)) catalog.shows.add(show);
    if (adult) show.adult = true;
    return show;
  }

  for (final f in files) {
    final rel = ctx.isWithin(root, f.path)
        ? ctx.relative(f.path, from: root)
        : ctx.basename(f.path);
    final parts = ctx.split(rel);
    final folders = parts.sublist(0, parts.length - 1);
    final base = ctx.basenameWithoutExtension(f.path);
    final dir = ctx.dirname(f.path);
    final everything = [rootName, ...folders];
    final adult =
        kind == LocalKind.adult ||
        everything.any(looksAdultName) ||
        looksAdultName(base);

    // --- Áudio: audiolivros e música ---
    if (f.isAudio) {
      final music =
          kind == LocalKind.music ||
          (kind != LocalKind.audiobooks && everything.any(_musicRe.hasMatch));
      final category = music ? LocalCategory.music : LocalCategory.audiobook;
      // Livro = pasta do ficheiro; "CD1"/"Disco 2"/"Parte 3" = grupo.
      var bookFolders = folders;
      String? group;
      if (bookFolders.isNotEmpty &&
          partOf(bookFolders.last) != null &&
          RegExp(
            r'^\s*(cd|disc|disco|parte|part)(?![a-z])',
            caseSensitive: false,
          ).hasMatch(bookFolders.last)) {
        group = bookFolders.last;
        bookFolders = bookFolders.sublist(0, bookFolders.length - 1);
      }
      final bookName = bookFolders.isEmpty
          ? (perFolder[dir] ?? 0) > 1
                ? cleanName(rootName)
                : cleanName(base)
          : cleanName(bookFolders.last);
      final show = showFor(
        bookName,
        category,
        adult: adult,
        keyPrefix: '${category.name}|',
      );
      show.collections.addAll(
        _collections(
          bookFolders.isEmpty
              ? const []
              : bookFolders.sublist(0, bookFolders.length - 1),
        ).where((c) => !_audiobookRe.hasMatch(c) && !_musicRe.hasMatch(c)),
      );
      show.episodes.add(
        LocalEpisode(
          season: 1,
          episode: 0,
          title: _lessonTitle(base),
          video: LocalVideo(f),
          group: group,
        ),
      );
      continue;
    }

    // --- Cursos e vídeo-aulas ---
    int? courseIndex;
    if (kind == LocalKind.courses) {
      courseIndex = folders.isEmpty ? -1 : 0;
    } else if (kind == LocalKind.auto || kind == LocalKind.adult) {
      for (var i = 0; i < folders.length; i++) {
        if (_courseContainerRe.hasMatch(folders[i].trim())) {
          courseIndex = i + 1 < folders.length ? i + 1 : i;
          break;
        }
        if (_courseRe.hasMatch(folders[i])) {
          courseIndex = i;
          break;
        }
      }
      if (courseIndex == null && _courseContainerRe.hasMatch(rootName)) {
        courseIndex = folders.isEmpty ? -1 : 0;
      }
      if (courseIndex == null && _courseRe.hasMatch(rootName)) {
        courseIndex = -1;
      }
      if (courseIndex == null &&
          (_lessonRe.hasMatch(base) ||
              (folders.isNotEmpty && _moduleRe.hasMatch(folders.last)))) {
        // Aulas soltas: o curso é a pasta acima dos módulos.
        var i = folders.length - 1;
        while (i >= 0 && _moduleRe.hasMatch(folders[i])) {
          i--;
        }
        courseIndex = i;
      }
    }
    if (courseIndex != null) {
      final courseName = courseIndex < 0
          ? cleanName(rootName)
          : cleanName(folders[courseIndex]);
      final module = courseIndex + 1 < folders.length
          ? folders.sublist(courseIndex + 1).map(_lessonTitle).join(' / ')
          : null;
      final show = showFor(
        courseName,
        LocalCategory.course,
        adult: adult,
        keyPrefix: 'course|',
      );
      if (courseIndex > 0) {
        show.collections.addAll(_collections(folders.sublist(0, courseIndex)));
      }
      show.episodes.add(
        LocalEpisode(
          season: 1,
          episode: 0,
          title: _lessonTitle(base),
          video: LocalVideo(f),
          group: module,
        ),
      );
      continue;
    }

    final docFolder =
        kind == LocalKind.documentaries ||
        everything.any(_documentaryRe.hasMatch);
    final documentary =
        kind == LocalKind.documentaries ||
        (kind != LocalKind.movies &&
            kind != LocalKind.series &&
            looksDocumentary(everything, base));

    // --- Séries ---
    // Temporada pela pasta mais próxima com esse nome, ou dentro do nome
    // ("Série (2025) S01 (1080p)").
    int? folderSeason;
    var seasonIndex = -1;
    String? showFromFolder;
    for (var i = folders.length - 1; i >= 0; i--) {
      final s = seasonOfFolder(folders[i]);
      if (s != null) {
        folderSeason = s;
        seasonIndex = i;
        break;
      }
      final inName = seasonInFolderName(folders[i]);
      if (inName != null) {
        folderSeason = inName.$2;
        seasonIndex = i;
        showFromFolder = inName.$1;
        break;
      }
    }
    var ep = episodeOf(
      base,
      folderSeason: folderSeason,
      looseEpisodes: (epWords[dir] ?? 0) >= 2,
    );
    final special =
        ep == null &&
        (epWords[dir] ?? 0) >= 2 &&
        _specialRe.hasMatch(cleanName(base).title);
    final asSeries =
        kind == LocalKind.series ||
        (kind != LocalKind.movies &&
            (ep != null || folderSeason != null || special));
    if (asSeries) {
      // Nome da série: o que vem antes de "S01" no nome da pasta, a pasta
      // acima da temporada, a pasta do ficheiro, o texto antes de S01E01,
      // ou o nome da própria fonte.
      String? showFolder = showFromFolder;
      var showIndex = seasonIndex;
      if (showFolder == null) {
        if (seasonIndex > 0) {
          showFolder = folders[seasonIndex - 1];
          showIndex = seasonIndex - 1;
        } else if (seasonIndex < 0 && folders.isNotEmpty) {
          showFolder = folders.last;
          showIndex = folders.length - 1;
        }
      }
      final prefix = ep?.prefix?.trim() ?? '';
      final showName = showFolder != null
          ? cleanName(showFolder)
          : prefix.length > 1
          ? cleanName(prefix.replaceAll(RegExp(r'[\s\-_.]+$'), ''))
          : cleanName(rootName);
      if (special) {
        ep = EpisodeRef(0, 0, part: partOf(base)?.$1, parts: partOf(base)?.$2);
      }
      ep ??= EpisodeRef(folderSeason ?? 1, 0);
      final show = showFor(
        showName,
        documentary ? LocalCategory.documentary : LocalCategory.series,
        adult: adult,
      );
      if (docFolder) show.documentaryByFolder = true;
      if (showIndex > 0) {
        show.collections.addAll(_collections(folders.sublist(0, showIndex)));
      }
      show.genres.addAll(folders.expand(genresIn));
      // Título do episódio: o que vem depois do código, se houver.
      var epTitle = '';
      final code =
          _sxe.firstMatch(base) ??
          _nxn.firstMatch(base) ??
          _epWord.firstMatch(base);
      if (code != null) {
        epTitle = base
            .substring(code.end)
            .replaceAll(RegExp(r'[._]'), ' ')
            .replaceFirst(RegExp(r'^[\s\-–]+'), '')
            .trim();
        epTitle = epTitle.isEmpty || epTitle.startsWith('[')
            ? ''
            : cleanName(epTitle).title;
      } else if (special) {
        epTitle = 'Especial';
      } else {
        epTitle = cleanName(base).title;
      }
      show.episodes.add(
        LocalEpisode(
          season: ep.season,
          episode: ep.episode,
          lastEpisode: ep.lastEpisode,
          part: ep.part,
          parts: ep.parts,
          title: epTitle,
          video: LocalVideo(f),
        ),
      );
      continue;
    }

    // --- Filmes ---
    // A pasta dá o nome quando tem ano ou é a pasta do filme.
    final parent = folders.isEmpty ? null : folders.last;
    final parentName = parent == null ? null : cleanName(parent);
    final fileName = cleanName(base);
    final useFolder =
        parentName != null &&
        (parentName.year != null || parentName.ids.isNotEmpty) &&
        (perFolder[dir] ?? 0) <= 4;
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
      category: documentary ? LocalCategory.documentary : LocalCategory.film,
      sourceId: sourceId,
      adult: adult,
    );
    if (!catalog.movies.contains(movie)) catalog.movies.add(movie);
    if (adult) movie.adult = true;
    if (docFolder) movie.documentaryByFolder = true;
    final collectionFolders = useFolder
        ? folders.sublist(0, folders.length - 1)
        : folders;
    movie.collections.addAll(_collections(collectionFolders));
    movie.genres
      ..addAll(collectionFolders.expand(genresIn))
      ..addAll(fileName.tags.expand(genresIn))
      ..addAll(name.tags.expand(genresIn));
    movie.versions.add(
      LocalVideo(
        f,
        label: versionLabelOf(base, movieBase: useFolder ? parent : null),
      ),
    );
  }
}

/// Ordena títulos, versões, aulas e capítulos; numera módulos e discos.
void sortCatalog(LocalCatalog catalog) {
  catalog.movies.sort((a, b) => naturalCompare(a.title, b.title));
  catalog.shows.sort((a, b) => naturalCompare(a.title, b.title));
  for (final m in catalog.movies) {
    m.versions.sort((a, b) {
      final q = (b.file.quality.resolution?.index ?? -1).compareTo(
        a.file.quality.resolution?.index ?? -1,
      );
      return q != 0 ? q : b.file.size.compareTo(a.file.size);
    });
  }
  for (final s in catalog.shows) {
    if (s.category != LocalCategory.course && !s.category.isAudio) continue;
    // Módulos por ordem natural → "temporadas"; aulas numeradas por ordem.
    final groups = {for (final e in s.episodes) e.group ?? ''}.toList()
      ..sort(naturalCompare);
    s.seasonNames.clear();
    final named = groups.length > 1 || groups.first.isNotEmpty;
    for (final (i, g) in groups.indexed) {
      final n = i + 1;
      if (named) s.seasonNames[n] = g.isEmpty ? s.title : g;
      final items = s.episodes.where((e) => (e.group ?? '') == g).toList()
        ..sort((a, b) => naturalCompare(a.video.path, b.video.path));
      for (final (j, e) in items.indexed) {
        e
          ..season = n
          ..episode = j + 1;
      }
    }
  }
}

// --- Arrumar nomes ---

/// Um passo do assistente "Arrumar nomes".
class RenameStep {
  const RenameStep(this.from, this.to, {this.isFolder = false});
  final String from, to;
  final bool isFolder;
}

/// Proposta para um filme: renomear a pasta e os ficheiros.
class RenamePlan {
  const RenamePlan(this.title, this.steps);
  final LocalTitle title;
  final List<RenameStep> steps;
}

/// Tira o que o Windows/Android não aceitam num nome.
String safeFileName(String name) => name
    .replaceAll(':', ' -')
    .replaceAll(RegExp(r'[<>"/\\|?*\x00-\x1f]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'[. ]+$'), '')
    .trim();

/// Propostas "Título (Ano)/Título (Ano).ext" para filmes e documentários
/// com ano. [siblings] = ficheiros de cada pasta (para levar legendas e
/// capas com o mesmo nome). Pastas com outros vídeos só mudam o ficheiro.
List<RenamePlan> planRenames(
  LocalCatalog catalog, {
  required Map<String, List<String>> siblings,
  required Map<String, int> videosPerFolder,
  Set<String> roots = const {},
}) {
  final plans = <RenamePlan>[];
  for (final m in catalog.movies) {
    if (m.adult || m.year == null || m.versions.isEmpty) continue;
    final name = safeFileName('${m.title} (${m.year})');
    if (name.isEmpty) continue;
    final steps = <RenameStep>[];
    final dirs = {
      for (final v in m.versions) contextFor(v.path).dirname(v.path),
    };
    for (final v in m.versions) {
      final ctx = contextFor(v.path);
      final dir = ctx.dirname(v.path);
      final base = ctx.basenameWithoutExtension(v.path);
      final ext = ctx.extension(v.path);
      final label = m.versions.length > 1
          ? safeFileName(
              v.file.quality.label.isNotEmpty
                  ? v.file.quality.label
                  : (v.label ?? ''),
            )
          : '';
      var target = label.isEmpty ? name : '$name - $label';
      if (m.versions.length > 1 &&
          m.versions.where((x) => x != v).any((x) {
            final l = x.file.quality.label.isNotEmpty
                ? x.file.quality.label
                : (x.label ?? '');
            return safeFileName(l) == label;
          })) {
        target = '$name - ${safeFileName(base)}';
      }
      if (base != target) {
        steps.add(RenameStep(v.path, ctx.join(dir, '$target$ext')));
        // Legendas e capa com o mesmo nome vão atrás.
        for (final other in siblings[dir] ?? const <String>[]) {
          final ob = ctx.basename(other);
          if (other == v.path ||
              !ob.toLowerCase().startsWith('${base.toLowerCase()}.')) {
            continue;
          }
          if (!isSubtitleFile(other) && !isImageFile(other)) continue;
          steps.add(
            RenameStep(
              other,
              ctx.join(dir, '$target${ob.substring(base.length)}'),
            ),
          );
        }
      }
    }
    // Pasta só deste filme: passa a "Título (Ano)".
    if (dirs.length == 1) {
      final dir = dirs.first;
      final ctx = contextFor(dir);
      final only = (videosPerFolder[dir] ?? 0) == m.versions.length;
      if (only &&
          !roots.contains(dir) &&
          ctx.basename(dir) != name &&
          ctx.dirname(dir) != dir) {
        steps.add(
          RenameStep(dir, ctx.join(ctx.dirname(dir), name), isFolder: true),
        );
      }
    }
    if (steps.isNotEmpty) plans.add(RenamePlan(m, steps));
  }
  return plans;
}

// --- Duplicados ---

/// Versões a mais de um filme (fica a melhor) e episódios repetidos.
class DuplicateGroup {
  const DuplicateGroup(this.title, this.keep, this.extra);
  final LocalTitle title;
  final LocalVideo keep;
  final List<LocalVideo> extra;
  int get extraBytes => extra.fold(0, (n, v) => n + v.file.size);
}

int _rankVideo(LocalVideo v) {
  final q = v.file.quality;
  return (q.resolution?.index ?? -1) * 10 +
      (q.hdr || q.dolbyVision ? 2 : 0) +
      (q.codec == 'HEVC' || q.codec == 'AV1' ? 1 : 0);
}

List<DuplicateGroup> findDuplicates(LocalCatalog catalog) {
  final out = <DuplicateGroup>[];
  for (final m in catalog.movies) {
    if (m.versions.length < 2) continue;
    final sorted = [...m.versions]
      ..sort((a, b) {
        final r = _rankVideo(b).compareTo(_rankVideo(a));
        return r != 0 ? r : b.file.size.compareTo(a.file.size);
      });
    out.add(DuplicateGroup(m, sorted.first, sorted.skip(1).toList()));
  }
  for (final s in catalog.shows) {
    if (s.category == LocalCategory.course || s.category.isAudio) continue;
    final byCode = <String, List<LocalEpisode>>{};
    for (final e in s.episodes) {
      if (e.episode == 0) continue;
      (byCode['${e.season}x${e.episode}x${e.part ?? 0}'] ??= []).add(e);
    }
    for (final list in byCode.values.where((l) => l.length > 1)) {
      final sorted = [for (final e in list) e.video]
        ..sort((a, b) {
          final r = _rankVideo(b).compareTo(_rankVideo(a));
          return r != 0 ? r : b.file.size.compareTo(a.file.size);
        });
      out.add(DuplicateGroup(s, sorted.first, sorted.skip(1).toList()));
    }
  }
  out.sort((a, b) => b.extraBytes.compareTo(a.extraBytes));
  return out;
}
