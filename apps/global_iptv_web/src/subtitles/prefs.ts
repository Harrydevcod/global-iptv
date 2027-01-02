// Línguas preferidas das legendas (até 3, por ordem), em Definições > Legendas.
// Servem para ligar sozinha a legenda do vídeo e para ordenar as legendas online.
import { lang } from '../i18n';
import type { Track } from '../player/types';
import { baseLanguage } from '../player/trackNames';

export const MAX_SUB_LANGS = 3;
export const DEFAULT_SUB_LANGS = ['pt-pt', 'pt-br', 'en'];

/** Línguas que se podem escolher (códigos como os do OpenSubtitles). */
export const SUB_LANGS: { code: string; pt: string; en: string }[] = [
  { code: 'pt-pt', pt: 'Português (Portugal)', en: 'Portuguese (Portugal)' },
  { code: 'pt-br', pt: 'Português (Brasil)', en: 'Portuguese (Brazil)' },
  { code: 'en', pt: 'Inglês', en: 'English' },
  { code: 'es', pt: 'Espanhol', en: 'Spanish' },
  { code: 'fr', pt: 'Francês', en: 'French' },
  { code: 'it', pt: 'Italiano', en: 'Italian' },
  { code: 'de', pt: 'Alemão', en: 'German' },
  { code: 'nl', pt: 'Neerlandês', en: 'Dutch' },
  { code: 'ar', pt: 'Árabe', en: 'Arabic' },
  { code: 'ru', pt: 'Russo', en: 'Russian' },
  { code: 'tr', pt: 'Turco', en: 'Turkish' },
  { code: 'zh', pt: 'Chinês', en: 'Chinese' },
];

export function subLangName(code: string): string {
  const l = SUB_LANGS.find((x) => x.code === code);
  return l ? (lang() === 'en' ? l.en : l.pt) : code.toUpperCase();
}

/** Limpa uma lista vinda do armazenamento: códigos conhecidos, sem repetidos, no máximo 3. */
export function cleanSubLangs(v: unknown): string[] {
  if (!Array.isArray(v)) return [...DEFAULT_SUB_LANGS];
  const out: string[] = [];
  for (const c of v) if (typeof c === 'string' && SUB_LANGS.some((x) => x.code === c) && !out.includes(c) && out.length < MAX_SUB_LANGS) out.push(c);
  return out;
}

/** Junta ou tira [code] da lista (a ordem é a ordem em que se escolheu). */
export function toggleSubLang(list: string[], code: string): string[] {
  if (list.includes(code)) return list.filter((c) => c !== code);
  return list.length >= MAX_SUB_LANGS ? list : [...list, code];
}

const isBrazil = (t: Track): boolean => /(^|[-_])br$|^pob$/i.test(t.lang ?? '') || /bra[sz]il|\bbr\b|pt-br/i.test(t.label);

function trackMatches(t: Track, pref: string): boolean {
  const base = baseLanguage(t.lang) || baseLanguage(t.label);
  const want = pref.split('-')[0];
  if (base !== want) return false;
  if (pref === 'pt-pt') return !isBrazil(t);
  return true;
}

/** Faixa de legendas do vídeo que mais se aproxima das preferências, ou -1. */
export function preferredTextTrack(text: Track[], prefs: string[]): number {
  for (const p of prefs) {
    const t = text.find((x) => trackMatches(x, p));
    if (t) return t.id;
  }
  return -1;
}
