// Receber as chaves de API da app do PC pela rede local (PC/Android 0.44.0:
// Definições > Chaves de API > "Enviar para a TV" abre 5 min um servidor em
// <ip>:9124 e mostra um código de 6 dígitos; funciona uma vez).
import type { PhoneKeys } from '../subtitles/phone';

export const PC_KEYS_PORT = 9124;
const LAST = 'giptv.keys.pc';

type Fetch = (url: string, init?: RequestInit) => Promise<Response>;

export function lastPcHost(): string {
  try {
    const saved = localStorage.getItem(LAST);
    if (saved) return saved;
    const log = JSON.parse(localStorage.getItem('giptv.remoteLog') ?? 'null') as { host?: string } | null;
    return (log?.host ?? '').replace(/:\d+$/, '');
  } catch {
    return '';
  }
}

/** "192.168.2.250", "192.168.2.250:9124" ou "http://…" → URL base. */
export function pcBase(input: string): string | null {
  const t = input.trim().replace(/^https?:\/\//i, '').replace(/\/.*$/, '');
  if (!/^[A-Za-z0-9.-]+(:\d{1,5})?$/.test(t)) return null;
  return `http://${/:\d+$/.test(t) ? t : `${t}:${PC_KEYS_PORT}`}`;
}

/** Lê a resposta do PC: só as chaves que a TV usa (deepl/youtube ficam de fora). */
export function parsePcKeys(d: unknown): PhoneKeys | null {
  if (!d || typeof d !== 'object') return null;
  const o = d as Record<string, unknown>;
  if (o.kind !== 'keys' || !o.keys || typeof o.keys !== 'object') return null;
  const src = o.keys as Record<string, unknown>;
  const vault: NonNullable<PhoneKeys['vault']> = {};
  for (const k of ['gemini', 'groq', 'tmdb', 'opensubtitles', 'subdl'] as const) {
    const v = src[k];
    if (typeof v === 'string' && v.trim() && v.length <= 300) vault[k] = v.trim();
  }
  if (!Object.keys(vault).length) return null;
  const out: PhoneKeys = { vault };
  if (o.translate === 'gemini' || o.translate === 'groq') out.aiEngine = o.translate;
  return out;
}

export type PcResult = PhoneKeys | 'pin' | 'empty' | 'offline' | 'address';

export async function fetchPcKeys(host: string, pin: string, http: Fetch = (u, i) => fetch(u, i)): Promise<PcResult> {
  const base = pcBase(host);
  if (!base) return 'address';
  const ctl = typeof AbortController !== 'undefined' ? new AbortController() : null;
  const timer = setTimeout(() => ctl?.abort(), 8000);
  try {
    const r = await http(`${base}/global-iptv/chaves?pin=${encodeURIComponent(pin.trim())}`, { cache: 'no-store', signal: ctl?.signal });
    if (r.status === 403) return 'pin';
    if (r.status !== 200) return 'offline';
    try {
      localStorage.setItem(LAST, host.trim());
    } catch {
      /* sem espaço */
    }
    return parsePcKeys(await r.json()) ?? 'empty';
  } catch {
    return 'offline';
  } finally {
    clearTimeout(timer);
  }
}
