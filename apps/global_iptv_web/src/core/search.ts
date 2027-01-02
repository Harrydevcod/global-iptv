// Porte de lib/core/search.dart e looksAdult de lib/core/parental.dart.
const accents: Record<string, string> = {
  á: 'a', à: 'a', â: 'a', ã: 'a', ä: 'a', é: 'e', è: 'e', ê: 'e', ë: 'e', í: 'i', ì: 'i', î: 'i', ï: 'i',
  ó: 'o', ò: 'o', ô: 'o', õ: 'o', ö: 'o', ú: 'u', ù: 'u', û: 'u', ü: 'u', ç: 'c', ñ: 'n',
};

/** "Notícias  CV|HD" → "noticias cv hd". */
export function normalizeForSearch(text: string): string {
  let out = '';
  for (const ch of text.toLowerCase()) out += accents[ch] ?? ch;
  return out.replace(/[^a-z0-9]+/g, ' ').trim();
}

const adultWords = ['adult', 'adulto', 'adultos', 'xxx', '18', 'porn', 'erotic'];

export function looksAdult(groupName: string): boolean {
  return normalizeForSearch(groupName).split(' ').some((w) => adultWords.includes(w));
}

/** Todas as palavras têm de aparecer; primeiro os que começam pela pesquisa. */
export function searchByName<T extends { name: string }>(items: T[], query: string, limit = 60): T[] {
  const q = normalizeForSearch(query);
  if (!q) return [];
  const words = q.split(' ');
  const scored: [number, number, T][] = [];
  items.forEach((item, i) => {
    const name = normalizeForSearch(item.name);
    if (!words.every((w) => name.includes(w))) return;
    scored.push([name.startsWith(q) ? 0 : ` ${name}`.includes(` ${q}`) ? 1 : 2, i, item]);
  });
  scored.sort((a, b) => (a[0] !== b[0] ? a[0] - b[0] : a[1] - b[1]));
  return scored.slice(0, limit).map((s) => s[2]);
}
