// Línguas da interface (como lib/l10n/strings.dart da app Flutter): o texto
// português é a chave; tr() devolve a tradução inglesa quando a língua é 'en'.
// As frases vêm da app Flutter (en.flutter.json, tools/sync-en.mjs) e as que
// só existem aqui de en.web.ts.
import flutter from './en.flutter.json';
import { enWeb } from './en.web';

export type Lang = 'pt' | 'en';
export const languages: { value: Lang; label: string }[] = [
  { value: 'pt', label: 'Português' },
  { value: 'en', label: 'English' },
];

const KEY = 'giptv.lang';
const en: Record<string, string> = { ...(flutter as Record<string, string>), ...enWeb };

function initial(): Lang {
  try {
    const saved = localStorage.getItem(KEY);
    if (saved === 'pt' || saved === 'en') return saved;
  } catch {
    // sem armazenamento
  }
  // App do operador em Cabo Verde: português até o cliente escolher outra.
  return 'pt';
}

let current: Lang = initial();
const listeners = new Set<() => void>();

export function lang(): Lang {
  return current;
}

export function setLang(l: Lang): void {
  if (l === current) return;
  current = l;
  try {
    localStorage.setItem(KEY, l);
  } catch {
    // segue
  }
  if (typeof document !== 'undefined') document.documentElement.lang = l;
  listeners.forEach((f) => f());
}

export function onLangChange(fn: () => void): () => void {
  listeners.add(fn);
  return () => listeners.delete(fn);
}

/** Texto na língua da interface; {0}, {1}… são trocados por args. */
export function tr(pt: string, ...args: unknown[]): string {
  let text = current === 'en' ? (en[pt] ?? pt) : pt;
  for (let i = 0; i < args.length; i++) text = text.split(`{${i}}`).join(String(args[i]));
  return text;
}

/** Só para testes. */
export function hasTranslation(pt: string): boolean {
  return pt in en;
}
