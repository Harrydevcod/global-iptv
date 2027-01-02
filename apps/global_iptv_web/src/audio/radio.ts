// Rádio pela internet (Radio Browser, diretório público e gratuito), como
// lib/core/radio.dart. Não envia nada das contas IPTV.

export interface RadioStation {
  id: string;
  name: string;
  url: string;
  country: string;
  tags: string;
  image: string;
}

function httpUrl(value: unknown): string {
  const s = String(value ?? '').trim();
  if (!/^https?:\/\//i.test(s)) return '';
  try {
    const u = new URL(s);
    return u.username || u.password ? '' : s;
  } catch {
    return '';
  }
}

export function parseStation(v: unknown): RadioStation | null {
  if (!v || typeof v !== 'object') return null;
  const o = v as Record<string, unknown>;
  const id = String(o.stationuuid ?? '').trim();
  const name = String(o.name ?? '').trim();
  const url = httpUrl(o.url_resolved) || httpUrl(o.url);
  if (!id || !name || !url) return null;
  return { id, name, url, country: String(o.countrycode ?? ''), tags: String(o.tags ?? ''), image: httpUrl(o.favicon) };
}

const API = 'https://de1.api.radio-browser.info/json/stations/search';

export async function searchStations(opts: { country?: string; name?: string }, fetcher: typeof fetch = fetch): Promise<RadioStation[]> {
  const q = new URLSearchParams({ limit: '200', hidebroken: 'true', order: 'clickcount', reverse: 'true' });
  if (opts.country) q.set('countrycode', opts.country);
  if (opts.name?.trim()) q.set('name', opts.name.trim());
  const res = await fetcher(`${API}?${q}`, { cache: 'no-store' });
  if (!res.ok) throw new Error(String(res.status));
  const data = (await res.json()) as unknown;
  if (!Array.isArray(data)) throw new Error('radio');
  const seen = new Set<string>();
  const out: RadioStation[] = [];
  for (const item of data) {
    const s = parseStation(item);
    if (!s) continue;
    // O diretório repete a mesma rádio com endereços diferentes.
    const key = s.name.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(s);
  }
  return out;
}

/** Países lusófonos primeiro; o do aparelho vem do fuso horário. */
export const radioCountries: { code: string; name: string }[] = [
  { code: 'CV', name: 'Cabo Verde' },
  { code: 'PT', name: 'Portugal' },
  { code: 'BR', name: 'Brasil' },
  { code: 'AO', name: 'Angola' },
  { code: 'MZ', name: 'Moçambique' },
  { code: 'ST', name: 'São Tomé' },
  { code: 'GW', name: 'Guiné-Bissau' },
  { code: 'FR', name: 'França' },
  { code: 'US', name: 'EUA' },
];

const zones: Record<string, string> = {
  'Atlantic/Cape_Verde': 'CV',
  'Europe/Lisbon': 'PT',
  'Atlantic/Azores': 'PT',
  'Atlantic/Madeira': 'PT',
  'Africa/Luanda': 'AO',
  'Africa/Maputo': 'MZ',
  'Africa/Sao_Tome': 'ST',
  'Africa/Bissau': 'GW',
  'Europe/Paris': 'FR',
};

export function deviceCountry(): string {
  try {
    const tz = Intl.DateTimeFormat().resolvedOptions().timeZone ?? '';
    if (zones[tz]) return zones[tz];
    if (tz.startsWith('America/Sao_Paulo') || tz.startsWith('America/Fortaleza') || tz.startsWith('America/Bahia') || tz.startsWith('America/Manaus')) return 'BR';
  } catch {
    // segue
  }
  return 'CV';
}

export interface RadioPrefs {
  favorites: RadioStation[];
  country: string;
}

export const radioKey = (profileId: string) => `giptv.radio.${profileId}`;

export function loadRadio(profileId: string): RadioPrefs {
  try {
    const d = JSON.parse(localStorage.getItem(radioKey(profileId)) ?? 'null') as Partial<RadioPrefs> | null;
    const favorites = Array.isArray(d?.favorites) ? d!.favorites.map(parseBack).filter((s): s is RadioStation => !!s) : [];
    return { favorites, country: typeof d?.country === 'string' && d.country ? d.country : deviceCountry() };
  } catch {
    return { favorites: [], country: deviceCountry() };
  }
}

function parseBack(s: RadioStation): RadioStation | null {
  return parseStation({ stationuuid: s.id, name: s.name, url_resolved: s.url, countrycode: s.country, tags: s.tags, favicon: s.image });
}

export function saveRadio(profileId: string, prefs: RadioPrefs): void {
  try {
    localStorage.setItem(radioKey(profileId), JSON.stringify(prefs));
  } catch {
    // sem espaço: fica só nesta sessão
  }
}

export function toggleFavorite(prefs: RadioPrefs, s: RadioStation): RadioPrefs {
  const has = prefs.favorites.some((f) => f.id === s.id);
  return { ...prefs, favorites: has ? prefs.favorites.filter((f) => f.id !== s.id) : [...prefs.favorites, s] };
}
