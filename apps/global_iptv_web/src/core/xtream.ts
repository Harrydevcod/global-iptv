// Cliente Xtream Codes mínimo (porte de apps/global_iptv/lib/core/xtream.dart).
// Só o que o protótipo precisa: conta, categorias, canais e endereço do vídeo.

import { parseShortEpg, type EpgProgram } from './epg';

export interface XtreamAccount {
  server: string;
  username: string;
  password: string;
  /** Nome dado pelo utilizador (opcional). */
  name?: string;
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
}

export type LiveFormat = 'ts' | 'm3u8';

export class XtreamError extends Error {}

/** Valida e normaliza o endereço do servidor (sem barra final). */
export function parseServer(value: string): string {
  let url: URL;
  try {
    url = new URL(value.trim());
  } catch {
    throw new XtreamError('Introduza um endereço de servidor HTTP ou HTTPS válido.');
  }
  if (!/^https?:$/.test(url.protocol) || !url.hostname || url.username || url.password || url.search || url.hash) {
    throw new XtreamError('Introduza um endereço de servidor HTTP ou HTTPS válido.');
  }
  return `${url.protocol}//${url.host}${url.pathname.replace(/\/+$/, '')}`;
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
    this.base = parseServer(account.server);
  }

  private apiUrl(action?: string, extra: Record<string, string> = {}): string {
    const q = new URLSearchParams({ username: this.account.username, password: this.account.password });
    if (action) q.set('action', action);
    for (const [k, v] of Object.entries(extra)) q.set(k, v);
    return `${this.base}/player_api.php?${q.toString()}`;
  }

  private async api(action?: string, extra?: Record<string, string>): Promise<unknown> {
    const start = now();
    const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null;
    const timer = setTimeout(() => ctrl?.abort(), 20000);
    let text: string;
    try {
      const res = await this.fetcher(this.wrap(this.apiUrl(action, extra)), { signal: ctrl?.signal, cache: 'no-store' });
      if (!res.ok) throw new XtreamError(`O servidor respondeu com o erro ${res.status}.`);
      text = await res.text();
    } catch (e) {
      if (e instanceof XtreamError) throw e;
      throw new XtreamError('Não foi possível ligar ao servidor. Verifique a internet e o endereço.');
    } finally {
      clearTimeout(timer);
    }
    this.onTiming?.({ action: action ?? 'conta', ms: Math.round(now() - start), bytes: text.length });
    try {
      return JSON.parse(text);
    } catch {
      throw new XtreamError('O servidor não respondeu como um servidor Xtream.');
    }
  }

  /** Entra na conta. Falha se o utilizador ou a palavra-passe estiverem errados. */
  async login(): Promise<UserInfo> {
    const data = (await this.api()) as Record<string, unknown> | null;
    const info = data && typeof data === 'object' ? (data.user_info as Record<string, unknown> | undefined) : undefined;
    if (!info || String(info.auth) !== '1') {
      throw new XtreamError('Utilizador ou palavra-passe incorretos.');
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
    const data = await this.api('get_live_categories');
    if (!Array.isArray(data)) return [];
    return data
      .filter((r): r is Record<string, unknown> => !!r && typeof r === 'object')
      .map((r) => ({ id: String(r.category_id ?? ''), name: String(r.category_name ?? '').trim() }))
      .filter((c) => c.id && c.name);
  }

  /** Canais em direto; sem categoria devolve todos. */
  async liveStreams(categoryId?: string): Promise<Channel[]> {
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
        };
      })
      .filter((c) => /^\d+$/.test(c.id) && c.name);
  }

  /** Guia curto de um canal (agora, a seguir…). */
  async shortEpg(streamId: string, limit = 4): Promise<EpgProgram[]> {
    if (!/^\d+$/.test(streamId)) return [];
    try {
      return parseShortEpg(await this.api('get_short_epg', { stream_id: streamId, limit: String(limit) }));
    } catch {
      return [];
    }
  }

  /** Chave da conta para guardar favoritos e recentes (sem a palavra-passe). */
  get accountKey(): string {
    return `${this.base}|${this.account.username}`;
  }

  /** Endereço do vídeo em direto (TS ou HLS). */
  liveUrl(channel: Pick<Channel, 'id'>, format: LiveFormat): string {
    if (!/^\d+$/.test(channel.id)) throw new XtreamError('Conteúdo inválido.');
    const u = encodeURIComponent(this.account.username);
    const p = encodeURIComponent(this.account.password);
    return `${this.base}/live/${u}/${p}/${channel.id}.${format}`;
  }
}

function now(): number {
  return typeof performance !== 'undefined' ? performance.now() : Date.now();
}
