import { archiveDaysOf, serverOffsetFrom, timeshiftMinutes, timeshiftStart } from './catchup';
// Cliente Xtream Codes mínimo (porte de apps/global_iptv/lib/core/xtream.dart).
// Só o que o protótipo precisa: conta, categorias, canais e endereço do vídeo.

import { parseShortEpg, type EpgProgram } from './epg';
import { parseM3u, type M3uPlaylist } from './m3u';
import { accountSecrets, storeId } from './accountStore';
import type { XmltvGuide } from './xmltv';

/** O que o guia precisa de um canal (id do servidor, tvg-id e nome). */
export type EpgChannel = { id: string; epgId?: string; name: string };
import { tr } from '../i18n';

export interface XtreamAccount {
  server: string;
  username: string;
  password: string;
  /** Nome dado pelo utilizador (opcional). */
  name?: string;
  /** Lista M3U: [server] é o endereço completo da lista (sem utilizador). */
  m3u?: boolean;
}

export interface UserInfo {
  status: string;
  expiresAt: Date | null;
  maxConnections: number | null;
}

export interface Category {
  id: string;
  name: string;
}

export interface Channel {
  id: string;
  num: number;
  name: string;
  logo: string;
  categoryId: string;
  epgId: string;
  catchup: boolean;
  /** Dias de arquivo para "Ver de novo" (0 = sem arquivo). */
  archiveDays?: number;
  /** Listas M3U: endereço do vídeo já pronto. */
  url?: string;
}

export type LiveFormat = 'ts' | 'm3u8';

export type VodKind = 'movie' | 'series';

/** Filme, série ou episódio. */
export interface VodItem {
  id: string;
  name: string;
  kind: VodKind;
  /** Formato do ficheiro (mp4, mkv…). Séries: vazio (só os episódios têm). */
  ext: string;
  categoryId: string;
  cover: string;
  rating: string;
  /** Segundos Unix em que entrou no catálogo (0 = não se sabe). */
  added: number;
  year: number;
  /** Endereço pronto (listas M3U e "Ver de novo"). */
  url?: string;
  /** "Ver de novo": não conta para "Continuar a ver". */
  replay?: boolean;
  /** Episódios: sinopse e número. */
  plot?: string;
  episode?: number;
}

export interface VodInfo {
  title: string;
  plot: string;
  cast: string;
  director: string;
  genre: string;
  year: string;
  duration: string;
  rating: string;
  backdrop: string;
  poster: string;
}

const yearField = /(?:^|\D)((?:19|20)\d\d)(?!\d)/;
const yearInName = /(?:[([]\s*((?:19|20)\d\d)\s*[)\]])|(?:[-–|:]\s*((?:19|20)\d\d)\s*$)/;

/** Ano: campos year/releaseDate… ou "(2023)" no nome. 0 se não houver. */
export function releaseYearOf(row: Record<string, unknown>, name: string): number {
  const max = new Date().getFullYear() + 1;
  for (const k of ['year', 'releaseDate', 'release_date', 'releasedate']) {
    const m = yearField.exec(String(row[k] ?? ''));
    const y = m ? Number(m[1]) : 0;
    if (y >= 1900 && y <= max) return y;
  }
  const m = yearInName.exec(name);
  const y = m ? Number(m[1] ?? m[2]) : 0;
  return y >= 1900 && y <= max ? y : 0;
}

export const ratingOf = (i: Pick<VodItem, 'rating'>): number => Number(String(i.rating).replace(',', '.')) || 0;

const text = (o: Record<string, unknown>, keys: string[]): string => {
  for (const k of keys) {
    const v = o[k];
    if (v === undefined || v === null) continue;
    const t = (Array.isArray(v) ? v.join(', ') : String(v)).trim();
    if (t) return t;
  }
  return '';
};

const firstUrl = (v: unknown): string => {
  for (const x of Array.isArray(v) ? v : [v]) {
    const t = String(x ?? '').trim();
    if (/^https?:\/\//.test(t)) return t;
  }
  return '';
};

export function parseVodInfo(data: unknown): VodInfo {
  const info = (data && typeof data === 'object' ? (data as { info?: unknown }).info : null) as Record<string, unknown> | null;
  const empty: VodInfo = { title: '', plot: '', cast: '', director: '', genre: '', year: '', duration: '', rating: '', backdrop: '', poster: '' };
  if (!info || typeof info !== 'object' || Array.isArray(info)) return empty;
  const date = text(info, ['releasedate', 'release_date', 'releaseDate']);
  let duration = text(info, ['duration']);
  const secs = Number(info.duration_secs);
  if (secs > 0) {
    const h = Math.floor(secs / 3600);
    const m = Math.floor((secs % 3600) / 60);
    duration = h > 0 ? `${h} h ${String(m).padStart(2, '0')} min` : `${m} min`;
  }
  return {
    title: text(info, ['name', 'title']),
    plot: text(info, ['plot', 'description', 'overview']),
    cast: text(info, ['cast', 'actors']),
    director: text(info, ['director']),
    genre: text(info, ['genre']),
    year: /(19|20)\d\d/.exec(date)?.[0] ?? text(info, ['year']),
    duration,
    rating: text(info, ['rating', 'rating_5based']),
    backdrop: firstUrl(info.backdrop_path),
    poster: firstUrl(info.movie_image ?? info.cover_big ?? info.cover),
  };
}

/** Episódios por temporada ("1" → [...]). */
export function parseEpisodes(data: unknown): Map<string, VodItem[]> {
  const groups = data && typeof data === 'object' ? (data as { episodes?: unknown }).episodes : null;
  if (!groups || typeof groups !== 'object') throw new XtreamError(tr('O servidor enviou os episódios com erros. Tente de novo mais tarde.'));
  const out = new Map<string, VodItem[]>();
  for (const [season, rows] of Object.entries(groups as Record<string, unknown>)) {
    if (!Array.isArray(rows)) continue;
    const items = rows
      .filter((r): r is Record<string, unknown> => !!r && typeof r === 'object')
      .map((r) => {
        const info = (r.info && typeof r.info === 'object' ? r.info : {}) as Record<string, unknown>;
        const image = String(info.movie_image ?? '').trim();
        return {
          id: String(r.id ?? ''),
          name: String(r.title ?? '').trim(),
          kind: 'series' as const,
          ext: String(r.container_extension ?? ''),
          categoryId: '',
          cover: /^https?:\/\//.test(image) ? image : '',
          rating: '',
          added: 0,
          year: 0,
          plot: String(info.plot ?? '').trim(),
          episode: Number(r.episode_num) || 0,
        };
      })
      .filter((i) => /^\d+$/.test(i.id) && i.name);
    if (items.length) out.set(season, items);
  }
  return out;
}

export class XtreamError extends Error {
  constructor(message: string, readonly status?: number) {
    super(message);
    // Chromium 68 com classes transpiladas: garantir que instanceof funciona.
    Object.setPrototypeOf(this, XtreamError.prototype);
  }
}

/** Endereço de uma lista M3U: http(s), mantém o caminho e os parâmetros. */
export function parsePlaylistUrl(value: string): string {
  try {
    const u = new URL(value.trim());
    if (/^https?:$/.test(u.protocol) && u.hostname) return u.toString();
  } catch {
    // segue
  }
  throw new XtreamError(tr('Introduza o endereço da lista M3U (http:// ou https://).'));
}

/** Valida e normaliza o endereço do servidor (sem barra final). */
export function parseServer(value: string): string {
  let url: URL;
  try {
    url = new URL(value.trim());
  } catch {
    throw new XtreamError(tr('Introduza um endereço de servidor HTTP ou HTTPS válido.'));
  }
  if (!/^https?:$/.test(url.protocol) || !url.hostname || url.username || url.password || url.search || url.hash) {
    throw new XtreamError(tr('Introduza um endereço de servidor HTTP ou HTTPS válido.'));
  }
  return `${url.protocol}//${url.host}${url.pathname.replace(/\/+$/, '')}`;
}

/**
 * Arruma o que o cliente escreve ou cola no campo do servidor: acrescenta
 * http:// se faltar, tira /player_api.php, /get.php… e a barra final, e se
 * colar uma ligação M3U/Xtream completa devolve também utilizador e
 * palavra-passe. Não valida (isso é o parseServer).
 */
export function cleanServerInput(value: string): { server: string; username?: string; password?: string } {
  let v = value.trim();
  if (!v) return { server: '' };
  if (!/^[a-z][a-z0-9+.-]*:\/\//i.test(v)) v = 'http://' + v;
  try {
    const u = new URL(v);
    const path = u.pathname.replace(/\/(player_api|get|xmltv|panel_api)\.php$/i, '').replace(/\/+$/, '');
    return {
      server: `${u.protocol}//${u.host}${path}`,
      username: u.searchParams.get('username') || undefined,
      password: u.searchParams.get('password') || undefined,
    };
  } catch {
    return { server: value.trim() };
  }
}

/** Sem dados do servidor durante este tempo, desiste (catálogos grandes). */
export const IDLE_MS = 30000;

/** Lê a resposta aos bocados, avisando quantos bytes já chegaram. */
async function readText(res: Response, onBytes: (n: number) => void): Promise<string> {
  const body = res.body;
  if (!body || typeof TextDecoder === 'undefined') return res.text();
  const reader = body.getReader();
  const dec = new TextDecoder('utf-8');
  const parts: string[] = [];
  let n = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    if (value) {
      n += value.length;
      parts.push(dec.decode(value, { stream: true }));
      onBytes(n);
    }
  }
  parts.push(dec.decode());
  return parts.join('');
}

// Quantos bytes do catálogo já chegaram (para o ecrã de espera). -1 = acabou.
const receivedListeners = new Set<(n: number) => void>();
function reportReceived(n: number): void {
  receivedListeners.forEach((f) => f(n));
}
export function onReceived(f: (n: number) => void): () => void {
  receivedListeners.add(f);
  return () => receivedListeners.delete(f);
}

type Fetcher = (url: string, init?: RequestInit) => Promise<Response>;

/** Medição de um pedido, sem endereço nem credenciais. */
export interface Timing {
  action: string;
  ms: number;
  bytes: number;
}

export class XtreamClient {
  readonly base: string;
  onTiming?: (t: Timing) => void;

  constructor(
    readonly account: XtreamAccount,
    private readonly fetcher: Fetcher = (u, i) => fetch(u, i),
    private readonly wrap: (url: string) => string = (u) => u,
  ) {
    this.base = account.m3u ? parsePlaylistUrl(account.server) : parseServer(account.server);
  }

  private apiUrl(action?: string, extra: Record<string, string> = {}): string {
    const q = new URLSearchParams({ username: this.account.username, password: this.account.password });
    if (action) q.set('action', action);
    for (const [k, v] of Object.entries(extra)) q.set(k, v);
    return `${this.base}/player_api.php?${q.toString()}`;
  }

  private async api(action?: string, extra?: Record<string, string>): Promise<unknown> {
    // Catálogos completos (filmes/séries/canais) podem ter dezenas de MB: numa
    // TV por Wi-Fi demoram bem mais de 20 s. Por isso só se desiste quando o
    // servidor fica PARADO (sem mandar dados) durante IDLE_MS, e tenta-se 2.ª vez.
    const big = action === 'get_vod_streams' || action === 'get_series' || action === 'get_live_streams';
    try {
      return await this.request(action, extra, big);
    } catch (e) {
      if (!big || (e instanceof XtreamError && e.status)) throw e;
      return this.request(action, extra, big);
    }
  }

  private async request(action: string | undefined, extra: Record<string, string> | undefined, big: boolean): Promise<unknown> {
    const start = now();
    const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null;
    const limit = big ? IDLE_MS : 20000;
    let timer = setTimeout(() => ctrl?.abort(), limit);
    const alive = () => {
      clearTimeout(timer);
      timer = setTimeout(() => ctrl?.abort(), limit);
    };
    let text: string;
    try {
      const res = await this.fetcher(this.wrap(this.apiUrl(action, extra)), { signal: ctrl?.signal, cache: 'no-store' });
      if (!res.ok) throw new XtreamError(tr('O servidor respondeu com o erro {0}.', res.status), res.status);
      text = big ? await readText(res, (n) => (alive(), reportReceived(n))) : await res.text();
    } catch (e) {
      if (e instanceof XtreamError) throw e;
      throw new XtreamError(
        big ? tr('O servidor deixou de enviar o catálogo. Verifique a internet e tente de novo.') : tr('Não foi possível ligar ao servidor. Verifique a internet e o endereço.'),
      );
    } finally {
      clearTimeout(timer);
      if (big) reportReceived(-1);
    }
    this.onTiming?.({ action: action ?? 'conta', ms: Math.round(now() - start), bytes: text.length });
    try {
      return JSON.parse(text);
    } catch {
      throw new XtreamError(tr('O servidor não respondeu como um servidor Xtream.'));
    }
  }

  /** Entra na conta. Falha se o utilizador ou a palavra-passe estiverem errados. */
  async login(): Promise<UserInfo> {
    if (this.account.m3u) {
      const p = await this.playlist();
      if (!p.live.length && !p.movies.length && !p.series.length) throw new XtreamError(tr('A lista está vazia ou não é uma lista M3U.'));
      return { status: 'Active', expiresAt: null, maxConnections: null };
    }
    const data = (await this.api()) as Record<string, unknown> | null;
    const info = data && typeof data === 'object' ? (data.user_info as Record<string, unknown> | undefined) : undefined;
    if (!info || String(info.auth) !== '1') {
      throw new XtreamError(tr('Utilizador ou palavra-passe incorretos.'));
    }
    const exp = Number(info.exp_date);
    const max = Number(info.max_connections);
    return {
      status: String(info.status ?? ''),
      expiresAt: Number.isFinite(exp) && exp > 0 ? new Date(exp * 1000) : null,
      maxConnections: Number.isFinite(max) && max > 0 ? max : null,
    };
  }

  async liveCategories(): Promise<Category[]> {
    if (this.account.m3u) return (await this.playlist()).liveCats;
    const data = await this.api('get_live_categories');
    if (!Array.isArray(data)) return [];
    return data
      .filter((r): r is Record<string, unknown> => !!r && typeof r === 'object')
      .map((r) => ({ id: String(r.category_id ?? ''), name: String(r.category_name ?? '').trim() }))
      .filter((c) => c.id && c.name);
  }

  /** Canais em direto; sem categoria devolve todos. */
  async liveStreams(categoryId?: string): Promise<Channel[]> {
    if (this.account.m3u) {
      const all = (await this.playlist()).live;
      return categoryId ? all.filter((c) => c.categoryId === categoryId) : all;
    }
    const data = await this.api('get_live_streams', categoryId ? { category_id: categoryId } : {});
    if (!Array.isArray(data)) return [];
    return data
      .filter((r): r is Record<string, unknown> => !!r && typeof r === 'object')
      .map((r) => {
        const logo = String(r.stream_icon ?? '').trim();
        return {
          id: String(r.stream_id ?? ''),
          num: Number(r.num) || 0,
          name: String(r.name ?? '').trim(),
          logo: /^https?:\/\//.test(logo) ? logo : '',
          categoryId: String(r.category_id ?? ''),
          epgId: String(r.epg_channel_id ?? ''),
          catchup: String(r.tv_archive) === '1',
          archiveDays: archiveDaysOf(r),
        };
      })
      .filter((c) => /^\d+$/.test(c.id) && c.name);
  }

  /** Guia curto de um canal (agora, a seguir…). */
  /**
   * Guia do dia inteiro, com o que já passou (get_simple_data_table). Serve o
   * "Ver de novo"; se o servidor não o tiver, usa o guia curto.
   */
  async dayEpg(ch: EpgChannel): Promise<EpgProgram[]> {
    const x = this.guide?.programsFor(ch);
    if (x?.length) return x;
    const streamId = ch.id;
    if (this.account.m3u) return [];
    if (!/^\d+$/.test(streamId)) return [];
    try {
      const list = parseShortEpg(await this.api('get_simple_data_table', { stream_id: streamId }));
      if (list.length) return list;
    } catch {
      // segue para o guia curto
    }
    return this.shortEpg(ch, 12);
  }

  /** Guia XMLTV externo (quando carregado, tem prioridade). */
  guide: XmltvGuide | null = null;

  /** Endereço do guia do próprio servidor (xmltv.php). */
  serverXmltvUrl(): string | null {
    if (this.account.m3u) return null;
    return `${this.base}/xmltv.php?username=${encodeURIComponent(this.account.username)}&password=${encodeURIComponent(this.account.password)}`;
  }

  /** Endereço do guia indicado na própria lista M3U (url-tvg). */
  async playlistGuideUrl(): Promise<string | null> {
    if (!this.account.m3u) return null;
    try {
      return (await this.playlist()).tvgUrl || null;
    } catch {
      return null;
    }
  }

  /** Descarrega aos bocados (guias grandes), com o limite de 30 s sem dados. */
  async fetchChunks(url: string, onChunk: (bytes: Uint8Array) => void): Promise<void> {
    const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null;
    let timer = setTimeout(() => ctrl?.abort(), IDLE_MS);
    try {
      const res = await this.fetcher(this.wrap(url), { signal: ctrl?.signal, cache: 'no-store' });
      if (!res.ok) throw new XtreamError(tr('O servidor respondeu com o erro {0}.', res.status), res.status);
      const body = res.body;
      if (!body) {
        onChunk(new Uint8Array(await res.arrayBuffer()));
        return;
      }
      const reader = body.getReader();
      let n = 0;
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        clearTimeout(timer);
        timer = setTimeout(() => ctrl?.abort(), IDLE_MS);
        if (value) {
          n += value.length;
          onChunk(value);
          reportReceived(n);
        }
      }
    } catch (e) {
      if (e instanceof XtreamError) throw e;
      throw new XtreamError(tr('Não foi possível descarregar o guia. Verifique a internet e o endereço.'));
    } finally {
      clearTimeout(timer);
      reportReceived(-1);
    }
  }

  private list: Promise<M3uPlaylist> | null = null;
  /** Lista M3U descarregada e lida uma vez (com o mesmo limite de 30 s sem dados). */
  private playlist(): Promise<M3uPlaylist> {
    if (!this.list) {
      this.list = this.fetchPlaylist().catch((e) => {
        this.list = null;
        throw e;
      });
    }
    return this.list;
  }

  private async fetchPlaylist(): Promise<M3uPlaylist> {
    const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null;
    let timer = setTimeout(() => ctrl?.abort(), IDLE_MS);
    const alive = () => {
      clearTimeout(timer);
      timer = setTimeout(() => ctrl?.abort(), IDLE_MS);
    };
    let text: string;
    try {
      const res = await this.fetcher(this.wrap(this.base), { signal: ctrl?.signal, cache: 'no-store' });
      if (!res.ok) throw new XtreamError(tr('O servidor respondeu com o erro {0}.', res.status), res.status);
      text = await readText(res, (n) => (alive(), reportReceived(n)));
    } catch (e) {
      if (e instanceof XtreamError) throw e;
      throw new XtreamError(tr('Não foi possível descarregar a lista. Verifique a internet e o endereço.'));
    } finally {
      clearTimeout(timer);
      reportReceived(-1);
    }
    if (!/#EXTINF/i.test(text.slice(0, 200000))) throw new XtreamError(tr('A lista está vazia ou não é uma lista M3U.'));
    return parseM3u(text);
  }

  private offset: Promise<number> | null = null;
  /** Fuso do servidor em minutos (para o timeshift), lido uma vez. */
  serverOffset(): Promise<number> {
    if (this.account.m3u) return Promise.resolve(0);
    if (!this.offset) {
      this.offset = this.api()
        .then((d) => serverOffsetFrom((d as { server_info?: Record<string, unknown> } | null)?.server_info))
        .catch(() => {
          this.offset = null;
          return 0;
        });
    }
    return this.offset;
  }

  /** Endereço do "Ver de novo" de [program] em [channel]. */
  catchupUrl(channel: Pick<Channel, 'id'>, program: EpgProgram, offsetMin: number): string {
    if (!/^\d+$/.test(channel.id)) throw new XtreamError(tr('Conteúdo inválido.'));
    const u = encodeURIComponent(this.account.username);
    const p = encodeURIComponent(this.account.password);
    return `${this.base}/timeshift/${u}/${p}/${timeshiftMinutes(program)}/${timeshiftStart(program.start, offsetMin)}/${channel.id}.ts`;
  }

  async shortEpg(ch: EpgChannel, limit = 4): Promise<EpgProgram[]> {
    const x = this.guide?.programsFor(ch);
    if (x?.length) {
      const now = Date.now();
      return x.filter((p) => p.end.getTime() > now).slice(0, limit);
    }
    const streamId = ch.id;
    if (this.account.m3u) return [];
    if (!/^\d+$/.test(streamId)) return [];
    try {
      return parseShortEpg(await this.api('get_short_epg', { stream_id: streamId, limit: String(limit) }));
    } catch {
      return [];
    }
  }

  async vodCategories(kind: VodKind): Promise<Category[]> {
    if (this.account.m3u) {
      const p = await this.playlist();
      return kind === 'movie' ? p.movieCats : p.seriesCats;
    }
    const data = await this.api(kind === 'movie' ? 'get_vod_categories' : 'get_series_categories');
    if (!Array.isArray(data)) return [];
    const seen = new Set<string>();
    return data
      .filter((r): r is Record<string, unknown> => !!r && typeof r === 'object')
      .map((r) => ({ id: String(r.category_id ?? ''), name: String(r.category_name ?? '').trim() }))
      .filter((c) => c.id && c.name && !seen.has(c.id) && !!seen.add(c.id));
  }

  /** Catálogo completo de filmes ou séries. */
  async vodItems(kind: VodKind): Promise<VodItem[]> {
    if (this.account.m3u) {
      const p = await this.playlist();
      return kind === 'movie' ? p.movies : p.series;
    }
    const data = await this.api(kind === 'movie' ? 'get_vod_streams' : 'get_series');
    if (!Array.isArray(data)) throw new XtreamError(tr('O servidor enviou um catálogo inválido. Tente de novo dentro de alguns minutos.'));
    return data
      .filter((r): r is Record<string, unknown> => !!r && typeof r === 'object')
      .map((r) => {
        const name = String(r.name ?? '').trim();
        return {
          id: String((kind === 'series' ? r.series_id : r.stream_id) ?? ''),
          name,
          kind,
          ext: String(r.container_extension ?? ''),
          categoryId: String(r.category_id ?? ''),
          cover: String((kind === 'series' ? r.cover : r.stream_icon) ?? '').trim(),
          rating: String(r.rating ?? '').trim(),
          added: Number(r.added ?? r.last_modified) || 0,
          year: releaseYearOf(r, name),
        };
      })
      .filter((i) => /^\d+$/.test(i.id) && i.name);
  }

  /** Sinopse, elenco, imagens de um filme ou série. */
  async vodInfo(item: Pick<VodItem, 'id' | 'kind'>): Promise<VodInfo> {
    if (this.account.m3u) return parseVodInfo(null);
    if (!/^\d+$/.test(item.id)) throw new XtreamError(tr('Conteúdo inválido.'));
    const series = item.kind === 'series';
    return parseVodInfo(await this.api(series ? 'get_series_info' : 'get_vod_info', { [series ? 'series_id' : 'vod_id']: item.id }));
  }

  async episodes(seriesId: string): Promise<Map<string, VodItem[]>> {
    if (this.account.m3u) return (await this.playlist()).episodes.get(seriesId) ?? new Map();
    if (!/^\d+$/.test(seriesId)) throw new XtreamError(tr('Série inválida.'));
    return parseEpisodes(await this.api('get_series_info', { series_id: seriesId }));
  }

  /** Endereço de um filme ou episódio. */
  vodUrl(item: Pick<VodItem, 'id' | 'kind' | 'ext' | 'url'>): string {
    if (item.url) return item.url;
    if (!/^\d+$/.test(item.id)) throw new XtreamError(tr('Conteúdo inválido.'));
    const ext = item.ext.toLowerCase();
    if (!/^[a-z0-9]{1,8}$/.test(ext)) throw new XtreamError(tr('O fornecedor não indica o formato deste vídeo. Escolha outro conteúdo.'));
    const u = encodeURIComponent(this.account.username);
    const p = encodeURIComponent(this.account.password);
    return `${this.base}/${item.kind === 'movie' ? 'movie' : 'series'}/${u}/${p}/${item.id}.${ext}`;
  }

  /** Chave da conta para guardar favoritos e recentes (sem a palavra-passe). */
  get accountKey(): string {
    return `${this.base}|${this.account.username}`;
  }

  /** Nome opaco da conta para chaves guardadas na TV (sem servidor nem utilizador). */
  get storeId(): string {
    return storeId(this.accountKey);
  }

  private secretList?: string[];
  /** Credenciais a tirar dos endereços antes de os guardar (ver core/accountStore.ts). */
  get secrets(): string[] {
    return (this.secretList ??= accountSecrets(this.account));
  }

  /** Endereço do vídeo em direto (TS ou HLS). */
  liveUrl(channel: Pick<Channel, 'id' | 'url'>, format: LiveFormat): string {
    if (channel.url) return channel.url;
    if (!/^\d+$/.test(channel.id)) throw new XtreamError(tr('Conteúdo inválido.'));
    const u = encodeURIComponent(this.account.username);
    const p = encodeURIComponent(this.account.password);
    return `${this.base}/live/${u}/${p}/${channel.id}.${format}`;
  }
}

function now(): number {
  return typeof performance !== 'undefined' ? performance.now() : Date.now();
}
