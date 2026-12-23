// Podcasts (como lib/core/podcasts.dart): pesquisa no catálogo público da
// Apple (iTunes Search), episódios lidos do RSS e retoma por episódio.

export interface PodcastResult {
  title: string;
  author: string;
  feedUrl: string;
  image: string;
}

export interface PodcastEpisode {
  title: string;
  url: string;
  date: string;
  duration: string;
}

export interface PodcastFeed {
  title: string;
  url: string;
  image: string;
  episodes: PodcastEpisode[];
}

export function httpUrl(value: unknown, base?: string): string {
  const s = String(value ?? '').trim();
  if (!s) return '';
  try {
    const u = base ? new URL(s, base) : new URL(s);
    if ((u.protocol !== 'http:' && u.protocol !== 'https:') || u.username || u.password) return '';
    return u.toString();
  } catch {
    return '';
  }
}

export function parseResult(v: unknown): PodcastResult | null {
  if (!v || typeof v !== 'object') return null;
  const o = v as Record<string, unknown>;
  if (o.kind !== 'podcast') return null;
  const title = String(o.collectionName ?? o.trackName ?? '').trim();
  const feedUrl = httpUrl(o.feedUrl);
  if (!title || !feedUrl) return null;
  return { title, author: String(o.artistName ?? '').trim(), feedUrl, image: httpUrl(o.artworkUrl600 ?? o.artworkUrl100) };
}

async function itunes(term: string, country: string, fetcher: typeof fetch): Promise<PodcastResult[]> {
  const q = new URLSearchParams({ term, media: 'podcast', entity: 'podcast', country, limit: '50' });
  const res = await fetcher(`https://itunes.apple.com/search?${q}`, { cache: 'no-store' });
  if (!res.ok) throw new Error(String(res.status));
  const d = (await res.json()) as { results?: unknown[] };
  if (!Array.isArray(d.results)) throw new Error('podcasts');
  return d.results.map(parseResult).filter((r): r is PodcastResult => !!r);
}

/** Procura no catálogo do país; se não houver catálogo ou resultados, no de Portugal. */
export async function searchPodcasts(term: string, country: string, fetcher: typeof fetch = fetch): Promise<PodcastResult[]> {
  const t = term.trim();
  if (!t) return [];
  if (country === 'PT') return itunes(t, 'PT', fetcher);
  try {
    const found = await itunes(t, country, fetcher);
    if (found.length) return found;
  } catch {
    // tenta Portugal
  }
  return itunes(t, 'PT', fetcher);
}

const text = (el: Element | null | undefined): string => (el?.textContent ?? '').trim();

function child(parent: Element, name: string): Element | null {
  for (let i = 0; i < parent.children.length; i++) {
    const c = parent.children[i];
    if (c.tagName === name || c.localName === name) return c;
  }
  return null;
}

export function parseFeed(xml: string, source: string): PodcastFeed {
  if (/<!DOCTYPE|<!ENTITY/i.test(xml)) throw new Error('xml');
  const doc = new DOMParser().parseFromString(xml, 'text/xml');
  const channel = doc.getElementsByTagName('channel')[0];
  if (!channel) throw new Error('rss');
  const title = text(child(channel, 'title'));
  if (!title) throw new Error('rss');
  const img = child(channel, 'itunes:image')?.getAttribute('href') ?? text(child(child(channel, 'image') ?? channel, 'url'));
  const episodes: PodcastEpisode[] = [];
  const items = channel.getElementsByTagName('item');
  for (let i = 0; i < items.length && episodes.length < 500; i++) {
    const it = items[i];
    const name = text(child(it, 'title'));
    const enc = child(it, 'enclosure');
    const url = httpUrl(enc?.getAttribute('url'), source);
    if (!name || !url) continue;
    episodes.push({ title: name, url, date: shortDate(text(child(it, 'pubDate'))), duration: text(child(it, 'itunes:duration')) });
  }
  return { title, url: source, image: httpUrl(img), episodes };
}

function shortDate(raw: string): string {
  const t = Date.parse(raw);
  if (!raw || isNaN(t)) return '';
  const d = new Date(t);
  const p = (n: number) => String(n).padStart(2, '0');
  return `${p(d.getDate())}/${p(d.getMonth() + 1)}/${d.getFullYear()}`;
}

export async function fetchFeed(url: string, fetcher: typeof fetch = fetch): Promise<PodcastFeed> {
  const safe = httpUrl(url);
  if (!safe) throw new Error('url');
  const res = await fetcher(safe, { cache: 'no-store' });
  if (!res.ok) throw new Error(String(res.status));
  const body = await res.text();
  if (body.length > 6 * 1024 * 1024) throw new Error('size');
  return parseFeed(body, safe);
}

/** Subscrições (endereço → título e capa) e posição de cada episódio, por perfil. */
export interface PodcastPrefs {
  subs: { url: string; title: string; image: string }[];
  progress: Record<string, number>;
}

export const podcastKey = (profileId: string) => `giptv.podcasts.${profileId}`;

export function loadPodcasts(profileId: string): PodcastPrefs {
  try {
    const d = JSON.parse(localStorage.getItem(podcastKey(profileId)) ?? 'null') as Partial<PodcastPrefs> | null;
    const subs = Array.isArray(d?.subs) ? d!.subs.filter((s) => s && httpUrl(s.url) && typeof s.title === 'string') : [];
    const progress: Record<string, number> = {};
    if (d?.progress && typeof d.progress === 'object') for (const [k, v] of Object.entries(d.progress)) if (typeof v === 'number' && v > 0) progress[k] = v;
    return { subs, progress };
  } catch {
    return { subs: [], progress: {} };
  }
}

export function savePodcasts(profileId: string, prefs: PodcastPrefs): void {
  // Só as 300 posições mais recentes (a ordem de inserção conta).
  const keys = Object.keys(prefs.progress);
  const progress: Record<string, number> = {};
  for (const k of keys.slice(-300)) progress[k] = prefs.progress[k];
  try {
    localStorage.setItem(podcastKey(profileId), JSON.stringify({ subs: prefs.subs, progress }));
  } catch {
    // sem espaço
  }
}

export function recordProgress(prefs: PodcastPrefs, url: string, position: number, duration: number, done: boolean): void {
  delete prefs.progress[url];
  if (done || position < 10 || (duration > 0 && duration - position < 30)) return;
  prefs.progress[url] = Math.floor(position);
}
