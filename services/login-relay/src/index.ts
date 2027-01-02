// Intermediário do "Entrar com o telemóvel" (app Samsung/LG da GLOBAL IPTV).
//
// 1. A TV pede um código: POST /api/pair → { id, token }. Gera ela própria uma
//    chave AES-256 que só vai no QR, depois de "#" (nunca chega a este servidor).
// 2. O telemóvel abre /l#p=<id>&k=<chave>&s=<servidor>[&m=sub|keys], cifra os
//    dados (conta, ficheiro de legenda ou chaves das legendas/IA) e envia-os: PUT /api/pair/<id> { iv, ct } (só uma vez).
// 3. A TV pergunta a cada 2 s: GET /api/pair/<id> com o cabeçalho x-token.
//    Recebe { iv, ct } uma única vez; o registo é apagado logo a seguir.
// Tudo expira ao fim de 10 minutos. Este serviço nunca vê nada em claro.
import { phonePage } from './page';
import { handleStats, StatsDay, type StatsEnv } from './stats';

export { StatsDay };

interface DurableObjectStorage {
  get<T>(key: string): Promise<T | undefined>;
  put(key: string, value: unknown): Promise<void>;
  deleteAll(): Promise<void>;
  setAlarm(time: number): Promise<void>;
}
interface DurableObjectState {
  storage: DurableObjectStorage;
}
interface DurableObjectStub {
  fetch(req: Request): Promise<Response>;
}
interface DurableObjectNamespace {
  idFromName(name: string): unknown;
  get(id: unknown): DurableObjectStub;
}
export interface Env extends StatsEnv {
  PAIRS: DurableObjectNamespace;
}

const TTL_MS = 10 * 60 * 1000;
// Uma legenda (até ~700 KB) cifrada e em base64 cabe em 1,5 MB (limite de um
// valor no Durable Object com SQLite: 2 MB).
const MAX_BODY = 1_500_000;
const MAX_PAIRS_PER_IP = 30; // por 10 minutos

const cors = {
  'access-control-allow-origin': '*',
  'access-control-allow-methods': 'GET, POST, PUT, OPTIONS',
  'access-control-allow-headers': 'content-type, x-token',
  'access-control-max-age': '600',
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', ...cors } });
}
function empty(status: number): Response {
  return new Response(null, { status, headers: { 'cache-control': 'no-store', ...cors } });
}

function randomId(bytes = 16): string {
  const a = new Uint8Array(bytes);
  crypto.getRandomValues(a);
  let s = '';
  for (const b of a) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

const ID_RE = /^[A-Za-z0-9_-]{16,64}$/;
const B64_RE = /^[A-Za-z0-9_-]+$/;

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const url = new URL(req.url);
    if (req.method === 'OPTIONS') return empty(204);

    if (req.method === 'GET' && (url.pathname === '/' || url.pathname === '/l')) {
      return new Response(phonePage, {
        headers: {
          'content-type': 'text/html; charset=utf-8',
          'cache-control': 'no-store',
          'referrer-policy': 'no-referrer',
          'x-frame-options': 'DENY',
          'x-content-type-options': 'nosniff',
          'content-security-policy': "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; form-action 'none'; base-uri 'none'; frame-ancestors 'none'",
        },
      });
    }

    // Estatísticas: o mesmo limite por IP do login (30 envios por 10 min),
    // para ninguém inflacionar os totais.
    if (url.pathname === '/api/stats' && req.method === 'POST') {
      const ip = req.headers.get('cf-connecting-ip') ?? 'local';
      const limiter = env.PAIRS.get(env.PAIRS.idFromName('stats-ip:' + ip));
      const ok = await limiter.fetch(new Request('https://do/limit', { method: 'POST' }));
      if (ok.status !== 204) return json({ error: 'too_many' }, 429);
    }
    const stats = await handleStats(req, env);
    if (stats) return stats;

    if (url.pathname === '/api/pair' && req.method === 'POST') {
      const ip = req.headers.get('cf-connecting-ip') ?? 'local';
      const limiter = env.PAIRS.get(env.PAIRS.idFromName('ip:' + ip));
      const ok = await limiter.fetch(new Request('https://do/limit', { method: 'POST' }));
      if (ok.status !== 204) return json({ error: 'Demasiados pedidos. Tente daqui a alguns minutos.' }, 429);
      const id = randomId(18);
      const token = randomId(18);
      const stub = env.PAIRS.get(env.PAIRS.idFromName('pair:' + id));
      await stub.fetch(new Request('https://do/create', { method: 'POST', body: token }));
      return json({ id, token, ttl: TTL_MS / 1000 });
    }

    const m = url.pathname.match(/^\/api\/pair\/([^/]+)(\/status)?$/);
    if (m && ID_RE.test(m[1])) {
      const stub = env.PAIRS.get(env.PAIRS.idFromName('pair:' + m[1]));
      if (req.method === 'GET' && m[2]) return stub.fetch(new Request('https://do/status'));
      if (req.method === 'GET') return stub.fetch(new Request('https://do/take', { headers: { 'x-token': req.headers.get('x-token') ?? '' } }));
      if (req.method === 'PUT') {
        const len = Number(req.headers.get('content-length') ?? '0');
        if (len > MAX_BODY) return json({ error: 'too_large' }, 413);
        const text = await req.text();
        if (text.length > MAX_BODY) return json({ error: 'too_large' }, 413);
        let body: { iv?: unknown; ct?: unknown };
        try {
          body = JSON.parse(text);
        } catch {
          return json({ error: 'bad_request' }, 400);
        }
        if (typeof body.iv !== 'string' || typeof body.ct !== 'string' || body.iv.length !== 16 || !B64_RE.test(body.iv) || !B64_RE.test(body.ct)) {
          return json({ error: 'bad_request' }, 400);
        }
        return stub.fetch(new Request('https://do/put', { method: 'PUT', body: JSON.stringify({ iv: body.iv, ct: body.ct }) }));
      }
    }
    return json({ error: 'not_found' }, 404);
  },
};

/** Um emparelhamento (ou um contador por IP). Apaga-se sozinho por alarme. */
export class Pairing {
  constructor(private readonly state: DurableObjectState) {}

  async fetch(req: Request): Promise<Response> {
    const s = this.state.storage;
    const path = new URL(req.url).pathname;
    const now = Date.now();
    const expires = (await s.get<number>('expires')) ?? 0;
    const alive = expires > now;

    if (path === '/limit') {
      const count = alive ? ((await s.get<number>('count')) ?? 0) : 0;
      if (!alive) {
        await s.put('expires', now + TTL_MS);
        await s.setAlarm(now + TTL_MS);
      }
      if (count >= MAX_PAIRS_PER_IP) return empty(429);
      await s.put('count', count + 1);
      return empty(204);
    }
    if (path === '/create') {
      await s.put('token', await req.text());
      await s.put('expires', now + TTL_MS);
      await s.setAlarm(now + TTL_MS);
      return empty(204);
    }
    if (!alive) return json({ error: 'expired' }, 404);
    if (path === '/status') {
      return json({ ok: true, sent: !!(await s.get('payload')), expiresIn: Math.round((expires - now) / 1000) });
    }
    if (path === '/put') {
      if (await s.get('payload')) return json({ error: 'already_used' }, 409);
      await s.put('payload', await req.text());
      return empty(204);
    }
    if (path === '/take') {
      const token = await s.get<string>('token');
      if (!token || req.headers.get('x-token') !== token) return json({ error: 'forbidden' }, 403);
      const payload = await s.get<string>('payload');
      if (!payload) return empty(204);
      await s.deleteAll();
      return new Response(payload, { status: 200, headers: { 'content-type': 'application/json', 'cache-control': 'no-store', ...cors } });
    }
    return json({ error: 'not_found' }, 404);
  }

  async alarm(): Promise<void> {
    await this.state.storage.deleteAll();
  }
}
