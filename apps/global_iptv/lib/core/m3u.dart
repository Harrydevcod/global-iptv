/// Uma entrada de lista, sem abrir ou validar o destino de rede.
class PlaylistEntry {
  const PlaylistEntry({required this.title, required this.url, this.epgId});
  final String title;
  final Uri url;

  /// Identificador do canal no guia (no Xtream, o `stream_id`).
  final String? epgId;
}

/// Lê entradas EXTINF com URLs HTTP(S). Ignora entradas incompletas.
List<PlaylistEntry> parseM3u(String source) {
  final entries = <PlaylistEntry>[];
  String? title;
  for (final raw in source.replaceFirst('\uFEFF', '').split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTINF:')) {
      var quoted = false;
      var comma = -1;
      for (var i = 8; i < line.length; i++) {
        if (line[i] == '"') quoted = !quoted;
        if (line[i] == ',' && !quoted) {
          comma = i;
          break;
        }
      }
      title = comma < 0 ? '' : line.substring(comma + 1).trim();
    } else if (!line.startsWith('#')) {
      final uri = Uri.tryParse(line);
      if (title != null &&
          title.isNotEmpty &&
          uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty) {
        entries.add(PlaylistEntry(title: title, url: uri));
      }
      title = null;
    }
  }
  return List.unmodifiable(entries);
}
