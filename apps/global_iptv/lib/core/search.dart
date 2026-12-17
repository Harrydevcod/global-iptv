import 'xtream.dart';

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', //
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', //
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', //
  'ç': 'c', 'ñ': 'n',
};

/// Minúsculas, sem acentos e só letras/números separados por um espaço:
/// "Notícias  CV|HD" → "noticias cv hd".
String normalizeForSearch(String text) {
  final lower = text.toLowerCase();
  final buffer = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    buffer.write(_accents[ch] ?? ch);
  }
  return buffer.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

/// Procura [query] nos nomes: todas as palavras têm de aparecer. Primeiro
/// os que começam pela pesquisa, depois os que têm uma palavra a começar
/// por ela, depois o resto; empate pela ordem do fornecedor.
List<XtreamItem> searchItems(
  List<XtreamItem> items,
  String query, {
  int limit = 30,
}) {
  final q = normalizeForSearch(query);
  if (q.isEmpty) return const [];
  final words = q.split(' ');
  final scored = <(int, int, XtreamItem)>[];
  for (var i = 0; i < items.length; i++) {
    final name = normalizeForSearch(items[i].name);
    if (!words.every(name.contains)) continue;
    final score = name.startsWith(q)
        ? 0
        : (' $name').contains(' $q')
        ? 1
        : 2;
    scored.add((score, i, items[i]));
  }
  scored.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final s in scored.take(limit)) s.$3];
}
