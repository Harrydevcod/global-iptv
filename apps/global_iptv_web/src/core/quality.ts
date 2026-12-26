// Porte de lib/core/stream_quality.dart (só o selo pelo nome).
import { normalizeForSearch } from './search';

export type Tier = 'SD' | 'HD' | 'FHD' | '4K';

const tokens: [RegExp, Tier][] = [
  [/\b(4k|uhd|2160p?|ultra ?hd)\b/, '4K'],
  [/\b(fhd|1080[pi]?|full ?hd)\b/, 'FHD'],
  [/\b(hd|720p?)\b/, 'HD'],
  [/\b(sd|576[pi]?|480p?)\b/, 'SD'],
];

export function tierOf(title: string): Tier | null {
  const text = normalizeForSearch(title);
  for (const [re, tier] of tokens) if (re.test(text)) return tier;
  return null;
}

export const tierColor: Record<Tier, string> = { '4K': '#FF8A00', FHD: '#2F80ED', HD: '#27AE60', SD: '#828282' };

// ---- Versões do mesmo canal (SD/HD/FHD/4K), como lib/core/stream_quality.dart ----

const rank: Record<Tier, number> = { SD: 1, HD: 2, FHD: 3, '4K': 4 };
const UNKNOWN_RANK = 2;
const noise = /\b(hevc|h ?26[45]|x26[45]|avc|50 ?fps|60 ?fps|25 ?fps|hdr|raw|backup|multi ?audio)\b/g;
const baseCache = new Map<string, string>();

const rankOf = (name: string): number => {
  const t = tierOf(name);
  return t ? rank[t] : UNKNOWN_RANK;
};

/** Nome do canal sem marcas de qualidade: "PT| SPORT TV 1 FHD" = "PT| Sport TV 1 HD". */
export function channelBaseName(title: string): string {
  let v = baseCache.get(title);
  if (v !== undefined) return v;
  let text = normalizeForSearch(title);
  for (const [re] of tokens) text = text.replace(new RegExp(re.source, 'g'), ' ');
  v = text.replace(noise, ' ').replace(/[^a-z0-9|+]+/g, ' ').replace(/\s+/g, ' ').trim();
  if (baseCache.size > 50000) baseCache.clear();
  baseCache.set(title, v);
  return v;
}

/** Como escolher a versão de um canal (Definições > Qualidade de vídeo). */
export type QualityMode = 'auto' | 'chosen' | 'saver';

/** Versões do mesmo canal em [all] (o próprio incluído), da melhor para a pior. */
export function versionsOf<T extends { id: string; name: string }>(ch: T, all: readonly T[]): T[] {
  const base = channelBaseName(ch.name);
  if (!base) return [ch];
  const list = [ch];
  for (const o of all) if (o.id !== ch.id && channelBaseName(o.name) === base && !list.some((x) => x.id === o.id)) list.push(o);
  return list
    .map((c, i) => ({ c, i }))
    .sort((a, b) => rankOf(b.c.name) - rankOf(a.c.name) || a.i - b.i)
    .map((x) => x.c);
}

/** Versão a tocar quando se escolhe [ch] na lista [all]. */
export function pickVersion<T extends { id: string; name: string }>(ch: T, all: readonly T[], mode: QualityMode): T {
  if (mode === 'chosen') return ch;
  const v = versionsOf(ch, all);
  if (v.length < 2) return ch;
  // Automático: a melhor até FHD. As versões 4K são muitas vezes emissões de
  // eventos (paradas fora de horas) e pesadas para a rede; só se escolhidas à mão.
  if (mode === 'auto') return rankOf(ch.name) >= rank['4K'] ? ch : v.find((x) => rankOf(x.name) <= rank.FHD) ?? ch;
  return v.find((x) => rankOf(x.name) <= rank.HD) ?? v[v.length - 1];
}

/** Versão logo abaixo de [playing] (para quando a rede não aguenta), ou null. */
export function lowerVersion<T extends { id: string; name: string }>(playing: T, chosen: T, all: readonly T[]): T | null {
  const v = versionsOf(chosen, all);
  const at = v.findIndex((x) => x.id === playing.id);
  return at >= 0 && at + 1 < v.length ? v[at + 1] : null;
}
