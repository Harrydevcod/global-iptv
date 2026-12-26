// Destaques de filmes/séries (pickFeaturedList em lib/tv/movie_browse.dart).
import { ratingOf, type VodItem } from './xtream';

export function pickFeatured(
  items: VodItem[],
  { now = new Date(), count = 5, liked = new Set<string>(), fraction }: { now?: Date; count?: number; liked?: Set<string>; fraction?: (i: VodItem) => number } = {},
): VodItem[] {
  if (!items.length || count <= 0) return [];
  const recent = items.slice().sort((a, b) => b.added - a.added);
  const rank = new Map<VodItem, number>();
  recent.slice(0, 300).forEach((it, i) => rank.set(it, i));
  const hasDates = items.some((i) => i.added > 0);
  const score = (it: VodItem) => {
    const r = rank.get(it);
    const fresh = !hasDates || r === undefined ? 0 : 1 - r / 300;
    const rating = Math.min(1, Math.max(0, ratingOf(it) / 10));
    return fresh * 0.5 + rating * 0.5 + (liked.has(it.categoryId) ? 0.35 : 0);
  };
  let pool = items.filter((i) => i.cover.trim() && (fraction?.(i) ?? 0) < 0.9);
  if (!pool.length) pool = items.slice();
  const filtered = pool.filter((i) => !(ratingOf(i) > 0 && ratingOf(i) < 5));
  if (filtered.length) pool = filtered;
  pool.sort((a, b) => score(b) - score(a));
  const top = pool.slice(0, 40);
  const day = Math.abs(Math.floor((now.getTime() - new Date(2026, 0, 1).getTime()) / 86400000));
  const start = top.length ? (day * 7) % top.length : 0;
  const rotated = [...top.slice(start), ...top.slice(0, start)];
  const out: VodItem[] = [];
  const seen = new Set<string>();
  for (const it of rotated) {
    if (out.length >= count) break;
    if (!seen.has(it.categoryId)) {
      seen.add(it.categoryId);
      out.push(it);
    }
  }
  for (const it of rotated) {
    if (out.length >= count) break;
    if (!out.includes(it)) out.push(it);
  }
  return out;
}
