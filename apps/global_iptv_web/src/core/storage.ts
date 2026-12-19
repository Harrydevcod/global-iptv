import type { XtreamAccount, LiveFormat } from './xtream';

// As TVs não têm cofre de credenciais: o localStorage da app é isolado por app.
const KEY = 'giptv.account';
const SETTINGS = 'giptv.settings';

export const defaultServer: string = (import.meta.env.VITE_DEFAULT_SERVER as string | undefined) ?? '';

export function loadAccount(): XtreamAccount | null {
  try {
    const v = JSON.parse(localStorage.getItem(KEY) ?? 'null');
    if (v && typeof v.server === 'string' && typeof v.username === 'string' && typeof v.password === 'string') return v;
  } catch {
    // estragado
  }
  return null;
}

export function saveAccount(a: XtreamAccount | null): void {
  if (a) localStorage.setItem(KEY, JSON.stringify(a));
  else localStorage.removeItem(KEY);
}

export type Engine = 'auto' | 'avplay' | 'html5';

export interface Settings {
  format: LiveFormat;
  engine: Engine;
  lastChannel?: string;
  lastCategory?: string;
}

export function loadSettings(): Settings {
  try {
    const v = JSON.parse(localStorage.getItem(SETTINGS) ?? '{}');
    return { format: v.format === 'm3u8' ? 'm3u8' : 'ts', engine: ['avplay', 'html5'].includes(v.engine) ? v.engine : 'auto', lastChannel: v.lastChannel, lastCategory: v.lastCategory };
  } catch {
    return { format: 'ts', engine: 'auto' };
  }
}

export function saveSettings(s: Settings): void {
  localStorage.setItem(SETTINGS, JSON.stringify(s));
}
