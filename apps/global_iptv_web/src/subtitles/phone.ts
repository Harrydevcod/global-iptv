// O que o telemóvel envia pelo intermediário (página /l#m=sub ou m=keys).
import { openJson } from '../core/phoneLogin';
import { subtitleFromArchive, type SubtitleDoc, type SubtitleSettings } from './online';

const str = (v: unknown, max: number): string | null => (typeof v === 'string' && v.length <= max ? v : null);

function b64ToBytes(s: string): Uint8Array {
  const bin = atob(s);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

/** Legenda (.srt/.vtt ou .zip) enviada do telemóvel. */
export function parsePhoneSubtitle(key: Uint8Array, payload: { iv: string; ct: string }): SubtitleDoc | null {
  const d = openJson(key, payload) as { kind?: unknown; name?: unknown; data?: unknown } | null;
  if (!d || d.kind !== 'sub') return null;
  const name = str(d.name, 200);
  const data = str(d.data, 1_400_000);
  if (!name || !data) return null;
  try {
    const doc = subtitleFromArchive(b64ToBytes(data), name);
    return doc.cues.length ? doc : null;
  } catch {
    return null;
  }
}

/** Chaves das legendas online e da IA escritas no telemóvel (só as preenchidas). */
export function parsePhoneKeys(key: Uint8Array, payload: { iv: string; ct: string }): Partial<SubtitleSettings> | null {
  const d = openJson(key, payload) as Record<string, unknown> | null;
  if (!d || d.kind !== 'keys') return null;
  const out: Partial<SubtitleSettings> = {};
  for (const k of ['opensubtitles', 'subdl', 'aiKey'] as const) {
    const v = str(d[k], 300);
    if (v === null) return null;
    if (v.trim()) out[k] = v.trim();
  }
  if (d.aiEngine === 'gemini' || d.aiEngine === 'groq') out.aiEngine = d.aiEngine;
  return Object.keys(out).length ? out : null;
}

/** Chaves recebidas: as do telemóvel ou o cofre inteiro enviado pela app PC/Android. */
export interface PhoneKeys extends Partial<SubtitleSettings> {
  /** Cofre da app PC/Android: { gemini, groq, tmdb, opensubtitles, subdl } (só as que tiver). */
  vault?: Partial<Record<'gemini' | 'groq' | 'tmdb' | 'opensubtitles' | 'subdl', string>>;
}

/**
 * Aceita o formato da página do telemóvel e o da app PC/Android
 * ({ kind: 'keys', keys: { gemini, groq, tmdb, opensubtitles, subdl }, aiEngine }).
 * Outras chaves (ex.: deepl) são ignoradas.
 */
export function parseAnyKeys(key: Uint8Array, payload: { iv: string; ct: string }): PhoneKeys | null {
  const d = openJson(key, payload) as Record<string, unknown> | null;
  if (!d || d.kind !== 'keys') return null;
  if (d.keys && typeof d.keys === 'object') {
    const src = d.keys as Record<string, unknown>;
    const vault: PhoneKeys['vault'] = {};
    for (const k of ['gemini', 'groq', 'tmdb', 'opensubtitles', 'subdl'] as const) {
      const v = str(src[k], 300)?.trim();
      if (v) vault[k] = v;
    }
    const out: PhoneKeys = { vault };
    if (d.aiEngine === 'gemini' || d.aiEngine === 'groq') out.aiEngine = d.aiEngine;
    return Object.keys(vault).length ? out : null;
  }
  return parsePhoneKeys(key, payload);
}
