// Pesquisa inteligente: a IA (chave Gemini/Groq da app) transforma uma frase
// dita ao microfone do comando ou escrita ("comédias portuguesas recentes",
// "o jogo do Benfica hoje") em filtros; a procura faz-se aqui, no catálogo
// que já está na TV. A IA nunca vê o catálogo nem a conta, só a frase.
import { defaultFetcher, loadSubtitleSettings, type Fetcher } from '../subtitles/online';
import { engines } from '../subtitles/translate';
import { categoryCountry, categoryGenre, type CategoryGenre } from './categories';
import { normalizeForSearch, searchByName } from './search';
import { ratingOf, type Category, type Channel, type VodItem } from './xtream';

export type SmartKind = 'live' | 'movie' | 'series';

export interface SmartQuery {
  kinds: SmartKind[];
  /** Tipo de canal (só para canais em direto). */
  channelGenres: CategoryGenre[];
  /** Códigos ISO de 2 letras. */
  countries: string[];
  yearFrom?: number;
  yearTo?: number;
  minRating?: number;
  /** Palavras de género/tema em várias línguas (procuram-se no nome e na categoria). */
  keywords: string[];
  /** Títulos concretos que a IA conhece e que encaixam no pedido. */
  titles: string[];
  /** Nomes a procurar no guia de programas (equipas, programas, pessoas). */
  programs: string[];
  sort: 'relevance' | 'recent' | 'rating';
}

const GENRES: CategoryGenre[] = ['sports', 'news', 'kids', 'movies', 'series', 'documentary', 'music', 'religion', 'uhd', 'events', 'general'];

/** Frase com cara de pedido (e não só um nome): 3 palavras ou mais. */
export function looksLikeSentence(text: string): boolean {
  return normalizeForSearch(text).split(' ').filter((w) => w.length > 1).length >= 3;
}

export function smartMessages(text: string, today: Date): { role: 'system' | 'user'; content: string }[] {
  return [
    {
      role: 'system',
      content:
        'És o motor de pesquisa de uma app de IPTV numa TV. Recebes o pedido de uma pessoa (muitas vezes ditado ao microfone, com erros) ' +
        'e respondes SÓ com um objeto JSON, sem texto à volta, com estas chaves:\n' +
        '"kinds": lista com "live" (canais em direto), "movie" (filmes) e/ou "series" (séries); vazia se não for claro.\n' +
        `"channelGenres": tipos de canal, só destes: ${GENRES.join(', ')}.\n` +
        '"countries": códigos ISO de 2 letras dos países pedidos (ex.: "PT", "BR", "CV", "US"); "português" sem mais = ["PT","BR","CV"].\n' +
        '"yearFrom", "yearTo": anos (número) se o pedido falar de época ("recentes" = últimos 3 anos, "anos 90" = 1990-1999).\n' +
        '"minRating": nota mínima de 0 a 10 se pedir "bons" (7) ou "muito bons" (8).\n' +
        '"keywords": géneros ou temas, cada um em português, inglês, espanhol e francês, curtos e sem acentos ' +
        '(ex.: comedia, comedy, comedie; acao, action, accion).\n' +
        '"titles": até 15 títulos concretos que conheces e que encaixam bem no pedido, no título original.\n' +
        '"programs": nomes para procurar no guia de TV (equipas, programas, pessoas), se o pedido for sobre o que está a dar.\n' +
        '"sort": "recent", "rating" ou "relevance".\n' +
        `Hoje é ${today.toISOString().slice(0, 10)}. Não inventes: se não souberes, deixa a lista vazia.`,
    },
    { role: 'user', content: text.trim().slice(0, 300) },
  ];
}

const strList = (v: unknown, max = 20): string[] =>
  Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string' && !!x.trim()).map((x) => x.trim()).slice(0, max) : [];
const year = (v: unknown): number | undefined => {
  const n = typeof v === 'number' ? v : typeof v === 'string' ? Number(v) : NaN;
  return Number.isFinite(n) && n >= 1900 && n <= 2100 ? Math.round(n) : undefined;
};

/** Lê a resposta da IA (aceita ```json … ``` e texto à volta). */
export function parseSmart(raw: string): SmartQuery | null {
  const text = raw.replace(/<think>[\s\S]*?<\/think>/g, '');
  const a = text.indexOf('{');
  const b = text.lastIndexOf('}');
  if (a < 0 || b <= a) return null;
  let o: Record<string, unknown>;
  try {
    o = JSON.parse(text.slice(a, b + 1)) as Record<string, unknown>;
  } catch {
    return null;
  }
  const kinds = strList(o.kinds).filter((k): k is SmartKind => k === 'live' || k === 'movie' || k === 'series');
  const rating = typeof o.minRating === 'number' && o.minRating > 0 && o.minRating <= 10 ? o.minRating : undefined;
  const sort = o.sort === 'recent' || o.sort === 'rating' ? o.sort : 'relevance';
  let yearFrom = year(o.yearFrom);
  let yearTo = year(o.yearTo);
  if (yearFrom && yearTo && yearFrom > yearTo) [yearFrom, yearTo] = [yearTo, yearFrom];
  return {
    kinds,
    channelGenres: strList(o.channelGenres).filter((g): g is CategoryGenre => (GENRES as string[]).includes(g)),
    countries: strList(o.countries).map((c) => c.toUpperCase()).filter((c) => /^[A-Z]{2}$/.test(c)),
    yearFrom,
    yearTo,
    minRating: rating,
    keywords: strList(o.keywords, 40).map(normalizeForSearch).filter((k) => k.length >= 3),
    titles: strList(o.titles, 15),
    programs: strList(o.programs, 6),
    sort,
  };
}

export interface SmartCatalog {
  channels?: { items: Channel[]; categories: Category[] };
  movies?: { items: VodItem[]; categories: Category[] };
  series?: { items: VodItem[]; categories: Category[] };
}

export interface SmartResults {
  live: Channel[];
  movie: VodItem[];
  series: VodItem[];
}

const LIMIT = 60;

function countryOk(q: SmartQuery, cat: Category | undefined): boolean {
  if (!q.countries.length) return true;
  return !!cat && q.countries.includes(categoryCountry(cat.name).code);
}

function pickVod(q: SmartQuery, data: { items: VodItem[]; categories: Category[] } | undefined): VodItem[] {
  if (!data) return [];
  const cats = new Map(data.categories.map((c) => [c.id, c]));
  const catText = new Map(data.categories.map((c) => [c.id, normalizeForSearch(c.name)]));
  const titled = new Map<VodItem, number>();
  q.titles.forEach((t, rank) => {
    for (const it of searchByName(data.items, t, 3)) if (!titled.has(it)) titled.set(it, rank);
  });
  const hasWords = q.keywords.length > 0;
  const scored: { it: VodItem; score: number }[] = [];
  for (const it of data.items) {
    if (!countryOk(q, cats.get(it.categoryId))) continue;
    if (q.yearFrom && !(it.year && it.year >= q.yearFrom)) continue;
    if (q.yearTo && !(it.year && it.year <= q.yearTo)) continue;
    if (q.minRating && ratingOf(it) < q.minRating) continue;
    let score = 0;
    const t = titled.get(it);
    if (t !== undefined) score += 10 - Math.min(9, t * 0.5);
    if (hasWords) {
      const name = normalizeForSearch(it.name);
      const cat = catText.get(it.categoryId) ?? '';
      for (const k of q.keywords) {
        if (cat.includes(k)) score += 3;
        else if (name.includes(k)) score += 2;
      }
    }
    // Com géneros/temas pedidos, só fica o que acerta em algum (os títulos
    // sugeridos só sobem na lista: a IA não conhece o catálogo desta conta).
    if (hasWords && score === 0) continue;
    scored.push({ it, score });
  }
  const by =
    q.sort === 'recent'
      ? (a: { it: VodItem; score: number }, b: { it: VodItem; score: number }) => (b.it.added || 0) - (a.it.added || 0) || b.score - a.score
      : q.sort === 'rating'
        ? (a: { it: VodItem; score: number }, b: { it: VodItem; score: number }) => ratingOf(b.it) - ratingOf(a.it) || b.score - a.score
        : (a: { it: VodItem; score: number }, b: { it: VodItem; score: number }) => b.score - a.score || (b.it.added || 0) - (a.it.added || 0);
  return scored.sort(by).slice(0, LIMIT).map((s) => s.it);
}

function pickLive(q: SmartQuery, data: { items: Channel[]; categories: Category[] } | undefined): Channel[] {
  if (!data) return [];
  const cats = new Map(data.categories.map((c) => [c.id, c]));
  const words = [...q.keywords, ...q.titles.map(normalizeForSearch)];
  const out: { c: Channel; score: number }[] = [];
  for (const c of data.items) {
    const cat = cats.get(c.categoryId);
    if (!countryOk(q, cat)) continue;
    let score = 0;
    if (q.channelGenres.length && cat && q.channelGenres.includes(categoryGenre(cat.name))) score += 3;
    const name = normalizeForSearch(c.name);
    for (const w of words) if (w && name.includes(w)) score += 2;
    if ((q.channelGenres.length || words.length) && score === 0) continue;
    out.push({ c, score });
  }
  return out
    .sort((a, b) => b.score - a.score)
    .slice(0, LIMIT)
    .map((x) => x.c);
}

/** Aplica os filtros ao catálogo da TV. Sem tipos pedidos, procura em todos. */
export function applySmart(q: SmartQuery, data: SmartCatalog): SmartResults {
  const want = (k: SmartKind) => !q.kinds.length || q.kinds.includes(k);
  return {
    live: want('live') ? pickLive(q, data.channels) : [],
    movie: want('movie') ? pickVod(q, data.movies) : [],
    series: want('series') ? pickVod(q, data.series) : [],
  };
}

const cache = new Map<string, SmartQuery>();

/** Pergunta à IA. Lança Error('sem-chave') ou Error com texto para mostrar. */
export type SmartFailure = 'sem-chave' | 'chave' | 'limite' | 'tempo' | 'rede' | 'servico' | 'percebeu';
export class SmartError extends Error {
  constructor(readonly reason: SmartFailure, readonly status?: number) {
    super(reason);
  }
}

export async function askSmart(text: string, http: Fetcher = defaultFetcher, today = new Date(), timeoutMs = 20000): Promise<SmartQuery> {
  const key = normalizeForSearch(text);
  const hit = cache.get(key);
  if (hit) return hit;
  const s = loadSubtitleSettings();
  if (!s.aiKey.trim()) throw new SmartError('sem-chave');
  const engine = engines[s.aiEngine];
  // Sem resposta em 20 s desiste: o ecrã não pode ficar preso em "A perguntar à IA…".
  const res = await Promise.race([
    http(engine.endpoint, {
      method: 'POST',
      headers: { Authorization: `Bearer ${s.aiKey.trim()}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ model: engine.model, temperature: 0.1, messages: smartMessages(text, today) }),
    }),
    new Promise<never>((_, reject) => setTimeout(() => reject(new SmartError('tempo')), timeoutMs)),
  ]).catch((e) => {
    throw e instanceof SmartError ? e : new SmartError('rede');
  });
  if (res.status === 401 || res.status === 403) throw new SmartError('chave');
  if (res.status === 429) throw new SmartError('limite');
  if (res.status !== 200) throw new SmartError('servico', res.status);
  let content = '';
  try {
    const data = JSON.parse(new TextDecoder().decode(await res.bytes())) as { choices?: { message?: { content?: string } }[] };
    content = data.choices?.[0]?.message?.content ?? '';
  } catch {
    throw new SmartError('percebeu');
  }
  const q = parseSmart(content);
  if (!q) throw new SmartError('percebeu');
  cache.set(key, q);
  return q;
}
