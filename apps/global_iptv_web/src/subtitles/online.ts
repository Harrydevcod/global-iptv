// Legendas online (lib/subtitles/subtitle_providers.dart): OpenSubtitles e SubDL,
// cada um com a chave grátis do próprio cliente (Definições > Legendas online).
import { unzipSync } from 'fflate';
import { cleanSubLangs, DEFAULT_SUB_LANGS } from './prefs';
import { tr } from '../i18n';
import { decodeSubtitle, parseSubtitles, type Cue } from './parse';
import { activeAi, loadVault } from '../core/apiKeys';

export type Fetcher = (url: string, init?: { method?: string; headers?: Record<string, string>; body?: string }) => Promise<{ status: number; bytes(): Promise<Uint8Array> }>;

export const defaultFetcher: Fetcher = async (url, init) => {
  const r = await fetch(url, { method: init?.method ?? 'GET', headers: init?.headers, body: init?.body });
  return { status: r.status, bytes: async () => new Uint8Array(await r.arrayBuffer()) };
};

export class SubtitleError extends Error {}

/** Mensagem para o ecrã: só as nossas (outras podem trazer o endereço com a chave). */
export function describeError(e: unknown): string {
  return e instanceof SubtitleError ? e.message : tr('Sem ligação ao serviço de legendas. Tente de novo dentro de alguns minutos.');
}

export interface SubtitleQuery {
  title: string;
  year?: number;
  season?: number;
  episode?: number;
  /** pt-pt, pt-br, en… */
  languages: string[];
}

/** "Casa de Papel S02E05 (2017) [PT] 1080p" → título, ano, temporada, episódio. */
// Siglas de língua/país que os fornecedores põem no título ("EN - Matrix",
// "PT| Os Maias", "Matrix EN", "4K-FR Amélie"): estragam a procura de legendas.
// Só em maiúsculas, para não cortar palavras como "It" ou "Es".
const LANG_TAGS = new Set(
  'EN ENG PT POR BR PTBR PT-BR PT-PT ES SPA ESP LAT LATAM FR FRA VF VO VOST VOSTFR DE GER DEU IT ITA NL AR ARA TR RU PL CV AO MZ ST GW US UK GB CA IN HI JP KR CN MULTI DUB LEG SUB SUBS 4K UHD FHD HD SD'.split(' '),
);
const TAG = String.raw`[A-Z0-9]{2,6}(?:-[A-Z]{2})?`;
const LEAD = new RegExp(String.raw`^[\s\-|:•·]*(?:[|\[(]\s*)?(${TAG})(?:\s*[|\])])?(?:\s*[-|:•·]\s*|\s+)`);
const TRAIL = new RegExp(String.raw`(?:\s*[-|:•·]\s*|\s+)(?:[|\[(]\s*)?(${TAG})(?:\s*[|\])])?\s*$`);

// Siglas que também são palavras: seguidas de ":" no início fazem parte do
// título ("IT: Capítulo Dois", "Up: Altamente"), como na app PC/Android 0.38.7.
const WORD_TAGS = new Set(['IT', 'UP', 'US', 'NO', 'IN', 'TOP', 'TV']);
const wordWithColon = (t: string): boolean => {
  const m = /^\s*([A-Z]{2,3})\s*:/.exec(t);
  return !!m && WORD_TAGS.has(m[1]);
};

/** Tira siglas de língua/país do início e do fim do título (várias seguidas também). */
export function stripLangTags(title: string): string {
  let t = title;
  for (let i = 0; i < 4; i++) {
    if (wordWithColon(t)) break;
    const m = LEAD.exec(t);
    if (!m || !LANG_TAGS.has(m[1]) || !t.slice(m[0].length).trim()) break;
    t = t.slice(m[0].length);
  }
  for (let i = 0; i < 4; i++) {
    const m = TRAIL.exec(t);
    if (!m || !LANG_TAGS.has(m[1]) || !t.slice(0, m.index).trim()) break;
    t = t.slice(0, m.index);
  }
  return t.trim();
}

/** keepTags: não tira siglas de língua/país (2.ª tentativa quando a 1.ª não dá nada). */
export function queryFromTitle(raw: string, languages = ['pt-pt', 'pt-br', 'en'], keepTags = false): SubtitleQuery {
  let text = raw;
  let season: number | undefined;
  let episode: number | undefined;
  let year: number | undefined;
  const se = /\bS(\d{1,2})\s*E(\d{1,3})\b/i.exec(text);
  if (se) {
    season = Number(se[1]);
    episode = Number(se[2]);
    text = text.slice(0, se.index);
  }
  const y = /[([]?\b(19\d\d|20\d\d)\b[)\]]?/.exec(text);
  if (y) {
    year = Number(y[1]);
    text = text.slice(0, y.index) + ' ' + text.slice(y.index + y[0].length);
  }
  text = text
    .replace(/\|[^|]*\|/g, ' ')
    .replace(/\[[^\]]*\]|\([^)]*\)/g, ' ')
    .replace(/\b(4k|2160p|1080p|720p|480p|hd|fhd|uhd|hdr|x264|x265|hevc|web-?dl|bluray|dublado|legendado|multi)\b/gi, ' ');
  if (!keepTags && !wordWithColon(text)) text = text.replace(/^[A-Z]{2,3}\s*[-|:]\s+/, ' ');
  text = (keepTags ? text : stripLangTags(text))
    .replace(/[._\-:]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  return { title: text || raw.trim(), year, season, episode, languages };
}

export interface SubtitleResult {
  provider: Provider;
  name: string;
  language: string;
  /** file_id (OpenSubtitles) ou caminho do zip (SubDL). */
  handle: string;
  downloads: number;
}

export interface SubtitleDoc {
  cues: Cue[];
  label: string;
}

export interface Provider {
  id: 'opensubtitles' | 'subdl';
  name: string;
  search(q: SubtitleQuery): Promise<SubtitleResult[]>;
  download(r: SubtitleResult): Promise<SubtitleDoc>;
}

/** Legenda solta ou dentro de um .zip (escolhe o maior .srt/.vtt). */
export function subtitleFromArchive(bytes: Uint8Array, label: string): SubtitleDoc {
  const isZip = bytes.length > 4 && bytes[0] === 0x50 && bytes[1] === 0x4b;
  if (!isZip) return { cues: parseSubtitles(decodeSubtitle(bytes)), label };
  let files: Record<string, Uint8Array>;
  try {
    files = unzipSync(bytes, { filter: (f) => /\.(srt|vtt)$/i.test(f.name) && f.originalSize < 5_000_000 });
  } catch {
    throw new SubtitleError(tr('O pacote de legendas está estragado.'));
  }
  const best = Object.keys(files).sort((a, b) => files[b].length - files[a].length)[0];
  if (!best) throw new SubtitleError(tr('O pacote não traz legendas .srt.'));
  return { cues: parseSubtitles(decodeSubtitle(files[best])), label: best.split('/').pop() ?? best };
}

async function json(r: { bytes(): Promise<Uint8Array> }): Promise<unknown> {
  try {
    return JSON.parse(new TextDecoder().decode(await r.bytes()));
  } catch {
    return null;
  }
}

const enc = encodeURIComponent;

export class OpenSubtitles implements Provider {
  readonly id = 'opensubtitles' as const;
  readonly name = 'OpenSubtitles';
  constructor(private readonly key: string, private readonly http: Fetcher = defaultFetcher) {}

  private get headers(): Record<string, string> {
    // O navegador não deixa mudar o User-Agent; a API aceita X-User-Agent.
    return { 'Api-Key': this.key.trim(), Accept: 'application/json', 'X-User-Agent': 'GlobalIPTV v0.1' };
  }

  private check(status: number): void {
    if (status === 401 || status === 403) throw new SubtitleError(tr('OpenSubtitles recusou a chave. Confirme-a em Definições.'));
    if (status === 406 || status === 429) throw new SubtitleError(tr('Limite diário do OpenSubtitles atingido. Tente amanhã.'));
    if (status !== 200) throw new SubtitleError(tr('OpenSubtitles respondeu {0}.', status));
  }

  async search(q: SubtitleQuery): Promise<SubtitleResult[]> {
    const p: Record<string, string> = { query: q.title.toLowerCase(), languages: [...q.languages].sort().join(',') };
    if (q.year && q.season === undefined) p.year = String(q.year);
    if (q.season !== undefined) p.season_number = String(q.season);
    if (q.episode !== undefined) p.episode_number = String(q.episode);
    const qs = Object.keys(p).sort().map((k) => `${k}=${enc(p[k])}`).join('&');
    const r = await this.http(`https://api.opensubtitles.com/api/v1/subtitles?${qs}`, { headers: this.headers });
    this.check(r.status);
    const data = (await json(r)) as { data?: { attributes?: { release?: string; language?: string; download_count?: number; files?: { file_id: number; file_name?: string }[] } }[] } | null;
    const out: SubtitleResult[] = [];
    for (const row of data?.data ?? []) {
      const a = row.attributes;
      const file = a?.files?.[0];
      if (!a || !file) continue;
      out.push({ provider: this, name: (a.release ?? '').trim() || file.file_name || '?', language: a.language ?? '', handle: String(file.file_id), downloads: a.download_count ?? 0 });
    }
    return out;
  }

  async download(res: SubtitleResult): Promise<SubtitleDoc> {
    const id = Number(res.handle);
    if (!id) throw new SubtitleError(tr('Legenda inválida.'));
    const r = await this.http('https://api.opensubtitles.com/api/v1/download', {
      method: 'POST',
      headers: { ...this.headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ file_id: id }),
    });
    this.check(r.status);
    const link = String(((await json(r)) as { link?: string } | null)?.link ?? '');
    if (!link.startsWith('https://')) throw new SubtitleError(tr('OpenSubtitles não deu o ficheiro.'));
    const f = await this.http(link);
    if (f.status !== 200) throw new SubtitleError(tr('A descarga falhou ({0}).', f.status));
    const doc = subtitleFromArchive(await f.bytes(), res.name);
    return { cues: doc.cues, label: `${res.name} (${res.language})` };
  }
}

export class SubDl implements Provider {
  readonly id = 'subdl' as const;
  readonly name = 'SubDL';
  constructor(private readonly key: string, private readonly http: Fetcher = defaultFetcher) {}

  static code(iso: string): string {
    const l = iso.toLowerCase();
    if (l === 'pt-br') return 'BR_PT';
    if (l === 'pt-pt' || l === 'pt') return 'PT';
    return l.split('-')[0].toUpperCase();
  }

  async search(q: SubtitleQuery): Promise<SubtitleResult[]> {
    const p: Record<string, string> = {
      api_key: this.key.trim(),
      film_name: q.title,
      type: q.season !== undefined ? 'tv' : 'movie',
      languages: Array.from(new Set(q.languages.map(SubDl.code))).join(','),
      subs_per_page: '30',
    };
    if (q.year && q.season === undefined) p.year = String(q.year);
    if (q.season !== undefined) p.season_number = String(q.season);
    if (q.episode !== undefined) p.episode_number = String(q.episode);
    const qs = Object.keys(p).map((k) => `${k}=${enc(p[k])}`).join('&');
    const r = await this.http(`https://api.subdl.com/api/v1/subtitles?${qs}`);
    if (r.status !== 200) throw new SubtitleError(tr('SubDL respondeu {0}.', r.status));
    const data = (await json(r)) as { status?: boolean; error?: string; subtitles?: { url?: string; release_name?: string; name?: string; lang?: string; language?: string }[] } | null;
    if (!data || data.status !== true) {
      if (/api/i.test(data?.error ?? '')) throw new SubtitleError(tr('SubDL recusou a chave. Confirme-a em Definições.'));
      return [];
    }
    return (data.subtitles ?? [])
      .filter((s) => !!SubDl.downloadUrl(s.url ?? ''))
      .map((s) => ({ provider: this, name: s.release_name || s.name || '?', language: s.lang || s.language || '', handle: s.url!, downloads: 0 }));
  }

  /** Endereço de descarga: caminho relativo ("/subtitle/1-2.zip") ou endereço completo do SubDL. null se não servir. */
  static downloadUrl(handle: string): string | null {
    const h = handle.trim();
    if (!h) return null;
    if (/^https?:\/\//i.test(h)) {
      try {
        return /(^|\.)subdl\.com$/i.test(new URL(h).hostname) ? h : null;
      } catch {
        return null;
      }
    }
    return `https://dl.subdl.com${h.startsWith('/') ? '' : '/'}${h}`;
  }

  async download(res: SubtitleResult): Promise<SubtitleDoc> {
    const url = SubDl.downloadUrl(res.handle);
    if (!url) throw new SubtitleError(tr('O SubDL não tem este ficheiro ({0}, {1}).', 404, res.language));
    // Sem chave primeiro (descarga anónima); se recusar, de novo com a chave.
    // A chave vai no endereço: um cabeçalho próprio obrigaria a TV a um pedido CORS extra.
    let f = await this.http(url);
    if (f.status !== 200 && this.key.trim()) f = await this.http(`${url}${url.includes('?') ? '&' : '?'}api_key=${enc(this.key.trim())}`);
    if (f.status !== 200) {
      const head = new TextDecoder().decode((await f.bytes().catch(() => new Uint8Array(0))).slice(0, 300)).toLowerCase();
      if (f.status === 403 || head.includes('cf-') || head.includes('cloudflare')) throw new SubtitleError(tr('O SubDL bloqueou a descarga (proteção do site). Tente o OpenSubtitles ou de novo mais tarde.'));
      throw new SubtitleError(tr('O SubDL não tem este ficheiro ({0}, {1}).', f.status, res.language));
    }
    const doc = subtitleFromArchive(await f.bytes(), res.name);
    return { cues: doc.cues, label: `${res.name} (${res.language})` };
  }
}

// Chaves e línguas guardadas na TV.
const KEY = 'giptv.subtitles';
export interface SubtitleSettings {
  opensubtitles: string;
  subdl: string;
  /** Tradução por IA. */
  aiEngine: 'gemini' | 'groq';
  aiKey: string;
  /** Línguas preferidas (até 3, por ordem). */
  langs: string[];
  /** Ligar sozinha a legenda do vídeo numa das línguas preferidas. */
  auto: boolean;
}

export function loadSubtitleSettings(): SubtitleSettings {
  // As chaves vêm do cofre cifrado (core/apiKeys.ts); aqui só línguas e "auto".
  const vault = loadVault();
  const ai = activeAi(vault);
  const keys = { opensubtitles: vault.keys.opensubtitles ?? '', subdl: vault.keys.subdl ?? '', aiEngine: ai?.kind ?? vault.ai, aiKey: ai?.key ?? '' };
  try {
    const v = JSON.parse(localStorage.getItem(KEY) ?? '{}') as Partial<SubtitleSettings>;
    return { ...keys, langs: cleanSubLangs(v.langs), auto: v.auto !== false };
  } catch {
    return { ...keys, langs: [...DEFAULT_SUB_LANGS], auto: true };
  }
}

/** Grava línguas e "auto". As chaves só mudam pelo cofre (core/apiKeys.ts). */
export function saveSubtitleSettings(s: SubtitleSettings): void {
  localStorage.setItem(KEY, JSON.stringify({ langs: s.langs, auto: s.auto }));
}

export function configuredProviders(s = loadSubtitleSettings(), http?: Fetcher): Provider[] {
  const out: Provider[] = [];
  if (s.opensubtitles.trim()) out.push(new OpenSubtitles(s.opensubtitles, http));
  if (s.subdl.trim()) out.push(new SubDl(s.subdl, http));
  return out;
}

const langRank = (l: string, langs: string[]): number => {
  const x = l.toLowerCase().replace('_', '-');
  const i = langs.findIndex((w) => x === w || (w === 'pt-br' && /^(br|pt-br|br-pt)$/.test(x)) || (w === 'pt-pt' && /^(pt|pt-pt)$/.test(x)));
  return i < 0 ? 99 : i;
};

/** Procura em todos os fornecedores com chave; erros de um não apagam os resultados do outro. */
export async function searchAll(q: SubtitleQuery, providers: Provider[]): Promise<{ results: SubtitleResult[]; errors: string[] }> {
  const settled = await Promise.all(
    providers.map((p) =>
      p.search(q).then(
        (r) => ({ r, e: '' }),
        (e) => ({ r: [] as SubtitleResult[], e: `${p.name}: ${describeError(e)}` }),
      ),
    ),
  );
  const results = settled
    .flatMap((x) => x.r)
    .sort((a, b) => langRank(a.language, q.languages) - langRank(b.language, q.languages) || b.downloads - a.downloads);
  return { results, errors: settled.map((x) => x.e).filter(Boolean) };
}
