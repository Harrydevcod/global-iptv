// Cofre das chaves de API (OpenSubtitles, SubDL, Gemini, Groq, TMDB).
// - Ficam cifradas (secretStore) numa só entrada; antes estavam em claro em
//   giptv.subtitles e giptv.content e são mudadas para aqui na 1.ª leitura.
// - Uma chave por serviço: trocar Gemini ↔ Groq já não apaga a outra.
// - Reconhece o serviço pela forma da chave e testa-a no próprio serviço,
//   guardando o resultado (válida / recusada) para o ecrã mostrar.
// - No ecrã só aparecem os 4 últimos caracteres.
import type { Fetcher } from '../subtitles/online';
import { readSealed, writeSealed } from './secretStore';

export type KeyKind = 'opensubtitles' | 'subdl' | 'gemini' | 'groq' | 'tmdb';
export const keyKinds: KeyKind[] = ['gemini', 'groq', 'tmdb', 'opensubtitles', 'subdl'];
export type AiKind = 'gemini' | 'groq';

export interface KeyCheck {
  /** true = o serviço aceitou; false = recusou; ausente = não foi possível saber (rede). */
  ok?: boolean;
  at: number;
}

export interface KeyVault {
  keys: Partial<Record<KeyKind, string>>;
  checks: Partial<Record<KeyKind, KeyCheck>>;
  /** IA preferida; se não tiver chave usa a outra. */
  ai: AiKind;
}

const VAULT = 'giptv.keys';
const OLD_SUBS = 'giptv.subtitles';
const OLD_CONTENT = 'giptv.content';
const MAX_LEN = 300;

const empty = (): KeyVault => ({ keys: {}, checks: {}, ai: 'gemini' });

/** Tira espaços, aspas e prefixos colados por engano ("Bearer ", "api_key="). */
export function cleanKey(raw: string): string {
  return raw
    .trim()
    .replace(/^["'`]+|["'`]+$/g, '')
    .replace(/^(bearer\s+|api[_-]?key\s*[:=]\s*)/i, '')
    .replace(/\s+/g, '')
    .slice(0, MAX_LEN);
}

/**
 * Serviço provável pela forma da chave. Gemini, Groq e o token v4 do TMDB têm
 * forma própria; 32 hexadecimais em minúsculas = TMDB v3. OpenSubtitles e SubDL
 * não têm forma fixa: null (o ecrã pergunta ou testa).
 */
export function detectKind(raw: string): KeyKind | null {
  const k = cleanKey(raw);
  if (/^AIza[0-9A-Za-z_-]{30,}$/.test(k)) return 'gemini';
  if (/^gsk_[0-9A-Za-z]{20,}$/.test(k)) return 'groq';
  if (/^[0-9a-f]{32}$/.test(k)) return 'tmdb';
  if (/^eyJ[0-9A-Za-z_-]+\.[0-9A-Za-z_-]+\.[0-9A-Za-z_-]+$/.test(k)) return 'tmdb';
  return null;
}

/** "•••• 1a2b" para mostrar no ecrã. */
export const maskKey = (k: string | undefined): string => (k ? `•••• ${k.slice(-4)}` : '');

function sane(v: unknown): KeyVault {
  const out = empty();
  if (!v || typeof v !== 'object') return out;
  const o = v as Partial<KeyVault>;
  for (const kind of keyKinds) {
    const k = o.keys?.[kind];
    if (typeof k === 'string' && k.trim()) out.keys[kind] = cleanKey(k);
    const c = o.checks?.[kind];
    if (c && typeof c.at === 'number' && out.keys[kind]) out.checks[kind] = typeof c.ok === 'boolean' ? { ok: c.ok, at: c.at } : { at: c.at };
  }
  if (o.ai === 'groq') out.ai = 'groq';
  return out;
}

/** Muda as chaves que estavam em claro para o cofre e apaga-as de lá. */
function migrate(v: KeyVault): boolean {
  let moved = false;
  try {
    const raw = localStorage.getItem(OLD_SUBS);
    if (raw) {
      const s = JSON.parse(raw) as Record<string, unknown>;
      const take = (field: string, kind: KeyKind) => {
        const k = typeof s[field] === 'string' ? cleanKey(s[field] as string) : '';
        if (k && !v.keys[kind]) v.keys[kind] = k;
        if (field in s) {
          delete s[field];
          moved = true;
        }
      };
      take('opensubtitles', 'opensubtitles');
      take('subdl', 'subdl');
      const engine: AiKind = s.aiEngine === 'groq' ? 'groq' : 'gemini';
      if (typeof s.aiKey === 'string' && s.aiKey.trim()) {
        // A chave antiga era de um só campo: pela forma, sabe-se de qual IA é.
        const kind = detectKind(s.aiKey);
        v.keys[kind === 'groq' || kind === 'gemini' ? kind : engine] ??= cleanKey(s.aiKey);
      }
      if ('aiKey' in s) {
        delete s.aiKey;
        moved = true;
      }
      if ('aiEngine' in s) {
        v.ai = engine;
        delete s.aiEngine;
        moved = true;
      }
      if (moved) localStorage.setItem(OLD_SUBS, JSON.stringify(s));
    }
  } catch {
    // valor estragado: fica como está
  }
  try {
    const raw = localStorage.getItem(OLD_CONTENT);
    if (raw) {
      const c = JSON.parse(raw) as Record<string, unknown>;
      if ('tmdbKey' in c) {
        const k = typeof c.tmdbKey === 'string' ? cleanKey(c.tmdbKey) : '';
        if (k && !v.keys.tmdb) v.keys.tmdb = k;
        delete c.tmdbKey;
        localStorage.setItem(OLD_CONTENT, JSON.stringify(c));
        moved = true;
      }
    }
  } catch {
    // idem
  }
  return moved;
}

let cached: KeyVault | null = null;
const listeners = new Set<() => void>();

export function loadVault(): KeyVault {
  if (cached) return cached;
  const v = sane(readSealed<unknown>(VAULT));
  if (migrate(v)) writeSealed(VAULT, v);
  cached = v;
  return v;
}

function save(v: KeyVault): void {
  cached = v;
  writeSealed(VAULT, v);
  listeners.forEach((f) => f());
}

export function onVaultChange(f: () => void): () => void {
  listeners.add(f);
  return () => listeners.delete(f);
}

export const getKey = (kind: KeyKind): string => loadVault().keys[kind] ?? '';

/** Guarda (ou apaga, com texto vazio) a chave de um serviço; esquece o teste anterior. */
export function setKey(kind: KeyKind, raw: string): void {
  const v = loadVault();
  const k = cleanKey(raw);
  const next: KeyVault = { ...v, keys: { ...v.keys }, checks: { ...v.checks } };
  if (k) next.keys[kind] = k;
  else delete next.keys[kind];
  if (k !== v.keys[kind]) delete next.checks[kind];
  save(next);
}

export function setPreferredAi(ai: AiKind): void {
  save({ ...loadVault(), ai });
}

/** IA a usar: a preferida se tiver chave, senão a outra; null sem nenhuma. */
export function activeAi(v = loadVault()): { kind: AiKind; key: string } | null {
  const other: AiKind = v.ai === 'gemini' ? 'groq' : 'gemini';
  // Uma chave recusada no último teste só é usada se não houver alternativa.
  const usable = (k: AiKind) => !!v.keys[k] && v.checks[k]?.ok !== false;
  for (const k of [v.ai, other]) if (usable(k)) return { kind: k, key: v.keys[k]! };
  for (const k of [v.ai, other]) if (v.keys[k]) return { kind: k, key: v.keys[k]! };
  return null;
}

/** Pedido mínimo que cada serviço só aceita com chave válida. */
export function probe(kind: KeyKind, key: string): { url: string; headers?: Record<string, string> } {
  const e = encodeURIComponent;
  switch (kind) {
    case 'gemini':
      return { url: `https://generativelanguage.googleapis.com/v1beta/models?pageSize=1&key=${e(key)}` };
    case 'groq':
      return { url: 'https://api.groq.com/openai/v1/models', headers: { Authorization: `Bearer ${key}` } };
    case 'tmdb':
      return key.startsWith('eyJ')
        ? { url: 'https://api.themoviedb.org/3/configuration', headers: { Authorization: `Bearer ${key}` } }
        : { url: `https://api.themoviedb.org/3/configuration?api_key=${e(key)}` };
    case 'opensubtitles':
      return { url: 'https://api.opensubtitles.com/api/v1/infos/formats', headers: { 'Api-Key': key, Accept: 'application/json', 'X-User-Agent': 'GlobalIPTV v0.1' } };
    case 'subdl':
      return { url: `https://api.subdl.com/api/v1/subtitles?api_key=${e(key)}&film_name=matrix&subs_per_page=1` };
  }
}

/** Lê a resposta do teste: true aceite, false recusada, undefined sem saber. */
export async function judge(kind: KeyKind, r: { status: number; bytes(): Promise<Uint8Array> }): Promise<boolean | undefined> {
  if (kind === 'subdl') {
    // O SubDL responde 200 com {status:false, error:"...api key..."} se a chave for má.
    if (r.status !== 200) return r.status === 401 || r.status === 403 ? false : undefined;
    try {
      const d = JSON.parse(new TextDecoder().decode(await r.bytes())) as { status?: boolean; error?: string };
      if (d.status === true) return true;
      return /api|key/i.test(d.error ?? '') ? false : true;
    } catch {
      return undefined;
    }
  }
  if (r.status === 200) return true;
  if (r.status === 400 || r.status === 401 || r.status === 403) return false;
  return undefined;
}

/** Testa a chave guardada e grava o resultado. */
export async function checkKey(kind: KeyKind, http: Fetcher): Promise<boolean | undefined> {
  const key = getKey(kind);
  if (!key) return undefined;
  let ok: boolean | undefined;
  try {
    const p = probe(kind, key);
    ok = await judge(kind, await http(p.url, { headers: p.headers }));
  } catch {
    ok = undefined;
  }
  const v = loadVault();
  if (v.keys[kind] === key) save({ ...v, checks: { ...v.checks, [kind]: ok === undefined ? { at: Date.now() } : { ok, at: Date.now() } } });
  return ok;
}

/**
 * Chave colada sem dizer de quê: reconhece pela forma; se não der, experimenta
 * OpenSubtitles e SubDL (os dois sem forma fixa). Devolve o serviço onde ficou.
 */
export async function placeKey(raw: string, http: Fetcher, hint?: KeyKind): Promise<{ kind: KeyKind | null; ok?: boolean }> {
  const k = cleanKey(raw);
  if (!k) return { kind: null };
  const d = detectKind(k);
  // A forma da chave ganha à pista só nas IAs (gsk_/AIza são inconfundíveis).
  const known = d === 'gemini' || d === 'groq' ? d : (hint ?? d);
  // 32 hexadecimais costuma ser TMDB, mas pode ser de legendas: se o TMDB recusar, experimenta-as.
  const tryKinds: KeyKind[] = known === 'tmdb' && !hint ? ['tmdb', 'opensubtitles', 'subdl'] : known ? [known] : ['opensubtitles', 'subdl'];
  for (const kind of tryKinds) {
    let ok: boolean | undefined;
    try {
      const p = probe(kind, k);
      ok = await judge(kind, await http(p.url, { headers: p.headers }));
    } catch {
      ok = undefined;
    }
    if (ok !== false || tryKinds.length === 1) {
      setKey(kind, k);
      const v = loadVault();
      save({ ...v, checks: { ...v.checks, [kind]: ok === undefined ? { at: Date.now() } : { ok, at: Date.now() } } });
      return { kind, ok };
    }
  }
  return { kind: null, ok: false };
}

/** Só para testes. */
export const resetVaultCache = (): void => {
  cached = null;
};
