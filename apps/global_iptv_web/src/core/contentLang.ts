// Títulos, descrições e géneros na língua escolhida (lib/core/content_language.dart):
// 1.º TMDB (chave grátis do cliente); 2.º sem TMDB, traduz a descrição com a
// IA das legendas (Gemini/Groq). Sem chaves fica como vem do fornecedor.
import { defaultFetcher, loadSubtitleSettings, queryFromTitle, type Fetcher } from '../subtitles/online';
import { getKey } from './apiKeys';
import { engines, parseTranslatedBatch } from '../subtitles/translate';
import type { VodInfo, VodItem } from './xtream';

const KEY = 'giptv.content';

export const contentLanguages: { code: string; pt: string; en: string; ai: string }[] = [
  { code: 'pt-PT', pt: 'Português', en: 'Portuguese', ai: 'português de Portugal' },
  { code: 'pt-BR', pt: 'Português (Brasil)', en: 'Portuguese (Brazil)', ai: 'português do Brasil' },
  { code: 'en-US', pt: 'Inglês', en: 'English', ai: 'English' },
  { code: 'fr-FR', pt: 'Francês', en: 'French', ai: 'français' },
  { code: 'es-ES', pt: 'Espanhol', en: 'Spanish', ai: 'español' },
  { code: '', pt: 'Original', en: 'Original', ai: '' },
];

export interface ContentSettings {
  /** Código TMDB (pt-PT…); vazio = como vem do fornecedor. */
  lang: string;
  tmdbKey: string;
}

export function loadContentSettings(): ContentSettings {
  const tmdbKey = getKey('tmdb'); // cofre cifrado (core/apiKeys.ts)
  try {
    const v = JSON.parse(localStorage.getItem(KEY) ?? '{}') as Partial<ContentSettings>;
    return { lang: contentLanguages.some((l) => l.code === v.lang) ? v.lang! : 'pt-PT', tmdbKey };
  } catch {
    return { lang: 'pt-PT', tmdbKey };
  }
}

/** Grava a língua. A chave TMDB só muda pelo cofre (core/apiKeys.ts). */
export function saveContentSettings(s: ContentSettings): void {
  localStorage.setItem(KEY, JSON.stringify({ lang: s.lang }));
  cache.clear();
}

const cache = new Map<string, Promise<VodInfo>>();

async function getJson(http: Fetcher, url: string, headers?: Record<string, string>): Promise<unknown> {
  const r = await http(url, headers ? { headers } : undefined);
  if (r.status !== 200) return null;
  try {
    return JSON.parse(new TextDecoder().decode(await r.bytes()));
  } catch {
    return null;
  }
}

/** Título, descrição e géneros oficiais no TMDB, ou null. */
export async function fromTmdb(item: Pick<VodItem, 'kind' | 'name' | 'year'>, info: VodInfo, key: string, lang: string, http: Fetcher = defaultFetcher) {
  const tv = item.kind === 'series';
  const kind = tv ? 'tv' : 'movie';
  const q = queryFromTitle(item.name);
  const year = item.year || q.year || Number(info.year) || 0;
  // Chave v3 (32 hex) vai no endereço; o token v4 (eyJ…) vai no cabeçalho.
  const v4 = key.trim().startsWith('eyJ');
  const auth = v4 ? { Authorization: `Bearer ${key.trim()}` } : undefined;
  const base: Record<string, string> = v4 ? { language: lang } : { api_key: key.trim(), language: lang };
  const p = new URLSearchParams({ ...base, query: q.title });
  if (year) p.set(tv ? 'first_air_date_year' : 'year', String(year));
  const search = (await getJson(http, `https://api.themoviedb.org/3/search/${kind}?${p}`, auth)) as { results?: { id?: number }[] } | null;
  const id = search?.results?.[0]?.id;
  if (!id) return null;
  const d = (await getJson(http, `https://api.themoviedb.org/3/${kind}/${id}?${new URLSearchParams(base)}`, auth)) as
    | { title?: string; name?: string; overview?: string; genres?: { name?: string }[] }
    | null;
  if (!d) return null;
  return {
    title: String((tv ? d.name : d.title) ?? '').trim(),
    plot: String(d.overview ?? '').trim(),
    genre: (d.genres ?? []).map((g) => g.name ?? '').filter(Boolean).join(', '),
  };
}

/** Traduz a descrição com a IA das legendas (null sem chave ou se falhar). */
export async function translateText(text: string, target: string, http: Fetcher = defaultFetcher): Promise<string | null> {
  const s = loadSubtitleSettings();
  if (!s.aiKey.trim() || !text.trim()) return null;
  const engine = engines[s.aiEngine];
  try {
    const r = await http(engine.endpoint, {
      method: 'POST',
      headers: { Authorization: `Bearer ${s.aiKey.trim()}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        model: engine.model,
        temperature: 0.2,
        messages: [
          { role: 'system', content: `Traduz cada elemento do array JSON para ${target}. Se já estiver nessa língua, devolve-o igual. Responde só com um array JSON com 1 texto.` },
          { role: 'user', content: JSON.stringify([text]) },
        ],
      }),
    });
    if (r.status !== 200) return null;
    const data = JSON.parse(new TextDecoder().decode(await r.bytes())) as { choices?: { message?: { content?: string } }[] };
    return parseTranslatedBatch(data.choices?.[0]?.message?.content ?? '', 1)?.[0] ?? null;
  } catch {
    return null;
  }
}

/** [info] com título/descrição/géneros na língua escolhida (ou igual, se não der). */
export function localizeInfo(item: Pick<VodItem, 'kind' | 'id' | 'name' | 'year'>, info: VodInfo, http: Fetcher = defaultFetcher): Promise<VodInfo> {
  const s = loadContentSettings();
  if (!s.lang) return Promise.resolve(info);
  const key = `${s.lang}|${item.kind}|${item.id}`;
  let p = cache.get(key);
  if (!p) {
    p = (async () => {
      let title = '';
      let plot = '';
      let genre = '';
      if (s.tmdbKey.trim()) {
        const t = await fromTmdb(item, info, s.tmdbKey, s.lang, http).catch(() => null);
        if (t) ({ title, plot, genre } = t);
      }
      if (!plot && info.plot) plot = (await translateText(info.plot, contentLanguages.find((l) => l.code === s.lang)!.ai, http)) ?? '';
      return { ...info, title: title || info.title, plot: plot || info.plot, genre: genre || info.genre };
    })().catch(() => info);
    cache.set(key, p);
  }
  return p;
}
