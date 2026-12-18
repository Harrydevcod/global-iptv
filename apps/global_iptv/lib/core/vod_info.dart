/// Detalhes de um filme (get_vod_info) ou série (get_series_info).
class VodInfo {
  const VodInfo({
    this.plot = '',
    this.cast = '',
    this.director = '',
    this.genre = '',
    this.year = '',
    this.duration = '',
    this.rating = '',
    this.backdrop = '',
    this.poster = '',
    this.trailer = '',
    this.title = '',
    this.tmdbId = '',
  });
  final String plot, cast, director, genre, year, duration, rating;

  /// Título na língua escolhida (vazio = usar o nome do catálogo).
  final String title;

  /// ID do filme/série no TMDB, quando o painel o envia.
  final String tmdbId;

  /// Imagem larga (fundo do destaque) e cartaz.
  final String backdrop, poster;

  /// ID do YouTube ou URL completo do trailer.
  final String trailer;

  static String _text(Map info, List<String> keys) {
    for (final k in keys) {
      final v = info[k];
      if (v == null) continue;
      final s = (v is List ? v.join(', ') : '$v').trim();
      if (s.isNotEmpty && s != 'null' && s != '0') return s;
    }
    return '';
  }

  static String _firstUrl(Object? v) {
    final list = v is List ? v : [v];
    for (final item in list) {
      final s = '${item ?? ''}'.trim();
      if (s.startsWith('http://') || s.startsWith('https://')) return s;
    }
    return '';
  }

  /// Lê o objeto `info` da resposta (os painéis variam nos nomes).
  factory VodInfo.fromJson(Object? data) {
    final info = data is Map && data['info'] is Map ? data['info'] as Map : {};
    if (info.isEmpty) return const VodInfo();
    final date = _text(info, ['releasedate', 'release_date', 'releaseDate']);
    final year =
        RegExp(r'(19|20)\d\d').firstMatch(date)?.group(0) ??
        _text(info, ['year']);
    var duration = _text(info, ['duration']);
    final secs = int.tryParse('${info['duration_secs'] ?? ''}');
    if (secs != null && secs > 0) {
      final h = secs ~/ 3600, m = (secs % 3600) ~/ 60;
      duration = h > 0 ? '$h h ${m.toString().padLeft(2, '0')} min' : '$m min';
    }
    return VodInfo(
      plot: _text(info, ['plot', 'description', 'overview']),
      cast: _text(info, ['cast', 'actors']),
      director: _text(info, ['director']),
      genre: _text(info, ['genre']),
      year: year,
      duration: duration,
      rating: _text(info, ['rating', 'rating_5based']),
      backdrop: _firstUrl(info['backdrop_path']),
      poster: _firstUrl(
        info['movie_image'] ?? info['cover_big'] ?? info['cover'],
      ),
      trailer: _text(info, ['youtube_trailer', 'trailer']),
      tmdbId: _text(info, ['tmdb_id', 'tmdb']),
    );
  }

  /// Cópia com título, descrição e género noutra língua.
  VodInfo localized({String? title, String? plot, String? genre}) => VodInfo(
    plot: plot ?? this.plot,
    cast: cast,
    director: director,
    genre: genre ?? this.genre,
    year: year,
    duration: duration,
    rating: rating,
    backdrop: backdrop,
    poster: poster,
    trailer: trailer,
    title: title ?? this.title,
    tmdbId: tmdbId,
  );

  /// Link do trailer no YouTube, ou null.
  Uri? get trailerUrl {
    final t = trailer.trim();
    if (t.isEmpty) return null;
    if (t.startsWith('http')) {
      final uri = Uri.tryParse(t);
      return uri != null && uri.scheme == 'https' ? uri : null;
    }
    if (!RegExp(r'^[A-Za-z0-9_-]{6,20}$').hasMatch(t)) return null;
    return Uri.https('www.youtube.com', '/watch', {'v': t});
  }
}
