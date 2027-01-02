// Estatísticas anónimas da app GLOBAL IPTV (PC/Android).
//
// POST /api/stats  — um resumo por aparelho e por dia: minutos por canal
//   (só o nome), erros de reprodução e mediana do zapping. Sem conta,
//   endereço, IP guardado nem identificador do aparelho.
// GET /api/stats?day=AAAA-MM-DD  — totais do dia, só com o cabeçalho
//   x-stats-token igual ao segredo STATS_TOKEN (wrangler secret put).
// Cada dia é um Durable Object que se apaga sozinho ao fim de 90 dias.

interface Storage {
  get<T>(key: string): Promise<T | undefined>;
  put(key: string, value: unknown): Promise<void>;
  deleteAll(): Promise<void>;
  setAlarm(time: number): Promise<void>;
}
interface State {
  storage: Storage;
}
interface Stub {
  fetch(req: Request): Promise<Response>;
}
interface Namespace {
  idFromName(name: string): unknown;
  get(id: unknown): Stub;
}
export interface StatsEnv {
  STATS: Namespace;
  STATS_TOKEN?: string;
}

const DAY_RE = /^\d{4}-\d{2}-\d{2}$/;
const KEEP_MS = 90 * 24 * 3600 * 1000;
const MAX_CHANNELS = 300;

function reply(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' },
  });
}

interface Report {
  day: string;
  platform: string;
  version: string;
  minutes: Record<string, number>;
  errors: { live: number; vod: number };
  zapMedianMs?: number;
}

/** Valida e limita o que o aparelho mandou (nada além destes campos). */
export function cleanReport(raw: unknown, today: string): Report | null {
  if (!raw || typeof raw !== 'object') return null;
  const r = raw as Record<string, unknown>;
  const day = typeof r.day === 'string' && DAY_RE.test(r.day) ? r.day : null;
  // Só ontem ou anteontem (a app envia o dia anterior ao abrir).
  if (!day || day > today) return null;
  const word = (v: unknown, max: number) =>
    typeof v === 'string' ? v.replace(/[^\w.\- ]/g, '').slice(0, max) : '';
  const minutes: Record<string, number> = {};
  if (r.minutes && typeof r.minutes === 'object') {
    for (const [k, v] of Object.entries(r.minutes as Record<string, unknown>).slice(0, 50)) {
      const name = k.replace(/https?:\/\/\S+/g, '').trim().slice(0, 60);
      if (name && typeof v === 'number' && v > 0 && v <= 1440) minutes[name] = Math.round(v);
    }
  }
  const e = (r.errors ?? {}) as Record<string, unknown>;
  const count = (v: unknown) => (typeof v === 'number' && v >= 0 && v < 10000 ? Math.round(v) : 0);
  const zap = typeof r.zapMedianMs === 'number' && r.zapMedianMs > 0 && r.zapMedianMs < 60000 ? Math.round(r.zapMedianMs) : undefined;
  return {
    day,
    platform: word(r.platform, 12) || 'outro',
    version: word(r.version, 16),
    minutes,
    errors: { live: count(e.live), vod: count(e.vod) },
    zapMedianMs: zap,
  };
}

export async function handleStats(req: Request, env: StatsEnv): Promise<Response | null> {
  const url = new URL(req.url);
  if (url.pathname !== '/api/stats') return null;
  if (req.method === 'POST') {
    const len = Number(req.headers.get('content-length') ?? '0');
    if (len > 16_000) return reply({ error: 'too_large' }, 413);
    let raw: unknown;
    try {
      raw = JSON.parse((await req.text()).slice(0, 16_000));
    } catch {
      return reply({ error: 'bad_request' }, 400);
    }
    const report = cleanReport(raw, new Date().toISOString().slice(0, 10));
    if (!report) return reply({ error: 'bad_request' }, 400);
    const stub = env.STATS.get(env.STATS.idFromName('day:' + report.day));
    return stub.fetch(new Request('https://do/add', { method: 'POST', body: JSON.stringify(report) }));
  }
  if (req.method === 'GET') {
    if (!env.STATS_TOKEN || req.headers.get('x-stats-token') !== env.STATS_TOKEN) {
      return reply({ error: 'forbidden' }, 403);
    }
    const day = url.searchParams.get('day') ?? '';
    if (!DAY_RE.test(day)) return reply({ error: 'bad_request' }, 400);
    return env.STATS.get(env.STATS.idFromName('day:' + day)).fetch(new Request('https://do/read'));
  }
  return reply({ error: 'not_found' }, 404);
}

/** Totais de um dia. */
export class StatsDay {
  constructor(private readonly state: State) {}

  async fetch(req: Request): Promise<Response> {
    const s = this.state.storage;
    const path = new URL(req.url).pathname;
    const totals = (await s.get<{
      reports: number;
      minutes: Record<string, number>;
      platforms: Record<string, number>;
      versions: Record<string, number>;
      errors: { live: number; vod: number };
      zap: number[];
    }>('totals')) ?? { reports: 0, minutes: {}, platforms: {}, versions: {}, errors: { live: 0, vod: 0 }, zap: [] };
    if (path === '/read') {
      const zap = [...totals.zap].sort((a, b) => a - b);
      const top = Object.entries(totals.minutes).sort((a, b) => b[1] - a[1]).slice(0, 50);
      return reply({
        reports: totals.reports,
        platforms: totals.platforms,
        versions: totals.versions,
        errors: totals.errors,
        zapMedianMs: zap.length ? zap[Math.floor(zap.length / 2)] : null,
        topChannels: top,
      });
    }
    if (path === '/add') {
      const r = (await req.json()) as Report;
      if (totals.reports === 0) await s.setAlarm(Date.now() + KEEP_MS);
      totals.reports++;
      totals.platforms[r.platform] = (totals.platforms[r.platform] ?? 0) + 1;
      if (r.version) totals.versions[r.version] = (totals.versions[r.version] ?? 0) + 1;
      totals.errors.live += r.errors.live;
      totals.errors.vod += r.errors.vod;
      if (r.zapMedianMs && totals.zap.length < 5000) totals.zap.push(r.zapMedianMs);
      for (const [name, min] of Object.entries(r.minutes)) {
        if (name in totals.minutes || Object.keys(totals.minutes).length < MAX_CHANNELS) {
          totals.minutes[name] = (totals.minutes[name] ?? 0) + min;
        }
      }
      await s.put('totals', totals);
      return new Response(null, { status: 204 });
    }
    return reply({ error: 'not_found' }, 404);
  }

  async alarm(): Promise<void> {
    await this.state.storage.deleteAll();
  }
}
