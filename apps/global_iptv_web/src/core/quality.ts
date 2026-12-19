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
