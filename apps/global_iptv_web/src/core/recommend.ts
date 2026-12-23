// Recomendações sem servidor, como as filas das plataformas de streaming:
// "Porque viu X" (mesma categoria, mais bem avaliados, ainda por ver),
// "Escolhidos para si" (categorias que mais vê) e categorias ordenadas pelo gosto.
import { ratingOf, type VodItem } from './xtream';

export interface Watched {
  id: string;
  categoryId: string;
  /** Mais recente primeiro. */
  at: number;
}

/** Peso de cada categoria: vistos recentes contam mais. */
export function categoryAffinity(history: readonly Watched[]): Map<string, number> {
  const out = new Map<string, number>();
  history.forEach((h, i) => {
    out.set(h.categoryId, (out.get(h.categoryId) ?? 0) + 1 / (1 + i * 0.25));
  });
  return out;
}

const score = (i: VodItem) => ratingOf(i) * 10 + Math.min(10, (i.added || 0) / 1e9);

/** "Porque viu {seed}": da mesma categoria, ainda por ver, melhor avaliados e mais novos primeiro. */
export function becauseYouWatched(seed: VodItem, all: readonly VodItem[], seen: ReadonlySet<string>, limit = 20): VodItem[] {
  return all
    .filter((i) => i.categoryId === seed.categoryId && i.id !== seed.id && !seen.has(i.id))
    .sort((a, b) => score(b) - score(a))
    .slice(0, limit);
}

/** "Escolhidos para si": mistura as 3 categorias preferidas, sem repetir o que já viu. */
export function pickedForYou(all: readonly VodItem[], affinity: Map<string, number>, seen: ReadonlySet<string>, limit = 20): VodItem[] {
  const top = Array.from(affinity.entries())
    .sort((a, b) => b[1] - a[1])
    .slice(0, 3)
    .map(([c]) => c);
  if (!top.length) return [];
  const lists = top.map((c) =>
    all
      .filter((i) => i.categoryId === c && !seen.has(i.id))
      .sort((a, b) => score(b) - score(a)),
  );
  const out: VodItem[] = [];
  for (let k = 0; out.length < limit && lists.some((l) => k < l.length); k++) {
    for (const l of lists) if (l[k] && out.length < limit) out.push(l[k]);
  }
  return out;
}

/** Ordena categorias pelo gosto (estáveis entre si quando empatam). */
export function sortByAffinity<T extends { id: string }>(cats: readonly T[], affinity: Map<string, number>): T[] {
  return cats
    .map((c, i) => ({ c, i, w: affinity.get(c.id) ?? 0 }))
    .sort((a, b) => b.w - a.w || a.i - b.i)
    .map((x) => x.c);
}
