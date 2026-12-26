import type { XtreamAccount, LiveFormat } from './xtream';
import type { QualityMode } from './quality';
import { readSealed, writeSealed } from './secretStore';

// As TVs não têm cofre de credenciais: contas guardadas cifradas (core/secretStore.ts).
const KEY = 'giptv.account';
const SETTINGS = 'giptv.settings';

export const defaultServer: string = (import.meta.env.VITE_DEFAULT_SERVER as string | undefined) ?? '';

export function loadAccount(): XtreamAccount | null {
  try {
    const v = readSealed<XtreamAccount>(KEY);
    if (v && typeof v.server === 'string' && typeof v.username === 'string' && typeof v.password === 'string') return v;
  } catch {
    // estragado
  }
  return null;
}

export function saveAccount(a: XtreamAccount | null): void {
  if (a) {
    writeSealed(KEY, a);
    rememberAccount(a);
  } else localStorage.removeItem(KEY);
}

// ---- Várias contas Xtream (como "Contas Xtream" na app Android) ----
const ACCOUNTS = 'giptv.accounts';

/** Identificador de uma conta: servidor + utilizador. */
export function accountId(a: Pick<XtreamAccount, 'server' | 'username'>): string {
  return `${a.server.trim().replace(/\/+$/, '').toLowerCase()}|${a.username.trim()}`;
}

const valid = (v: unknown): v is XtreamAccount =>
  !!v && typeof v === 'object' && typeof (v as XtreamAccount).server === 'string' && typeof (v as XtreamAccount).username === 'string' && typeof (v as XtreamAccount).password === 'string';

/** Contas guardadas nesta TV (a ativa também, se ainda não estiver na lista). */
export function loadAccounts(): XtreamAccount[] {
  let list: XtreamAccount[] = [];
  try {
    const v = readSealed<unknown>(ACCOUNTS) ?? [];
    if (Array.isArray(v)) list = v.filter(valid);
  } catch {
    list = [];
  }
  const active = loadAccount();
  if (active && !list.some((x) => accountId(x) === accountId(active))) list.unshift(active);
  return list;
}

function saveAccounts(list: XtreamAccount[]): void {
  writeSealed(ACCOUNTS, list);
}

/** Junta ou atualiza a conta na lista (fica em primeiro). */
export function rememberAccount(a: XtreamAccount): void {
  const id = accountId(a);
  saveAccounts([a, ...loadAccounts().filter((x) => accountId(x) !== id)]);
}

/** Tira a conta da lista (não mexe na ativa). */
export function forgetAccount(id: string): void {
  saveAccounts(loadAccounts().filter((x) => accountId(x) !== id));
}

export type Engine = 'auto' | 'avplay' | 'html5';

export interface Settings {
  format: LiveFormat;
  engine: Engine;
  lastChannel?: string;
  lastCategory?: string;
  /** Versão dos canais (SD/HD/FHD/4K). */
  quality: QualityMode;
  /** Atraso no direto. */
  latency: Latency;
  /** Filmes e séries em mosaico ou lista. */
  vodLayout: 'grid' | 'list';
  /** Modo noite: cores quentes e menos brilho (auto = das 19h às 7h). */
  night: NightMode;
  /** Destaque de Filmes toca sozinho (sem som) depois de uns segundos. */
  heroPreview: boolean;
  /** Ao abrir a app, vai direto para o último canal visto (como na app PC/Android). */
  openLast: boolean;
}

export type NightMode = 'auto' | 'on' | 'off';

export type Latency = 'normal' | 'low';

export function loadSettings(): Settings {
  try {
    const v = JSON.parse(localStorage.getItem(SETTINGS) ?? '{}');
    return {
      format: v.format === 'm3u8' ? 'm3u8' : 'ts',
      engine: ['avplay', 'html5'].includes(v.engine) ? v.engine : 'auto',
      lastChannel: v.lastChannel,
      lastCategory: v.lastCategory,
      quality: ['chosen', 'saver'].includes(v.quality) ? v.quality : 'auto',
      latency: v.latency === 'low' ? 'low' : 'normal',
      vodLayout: v.vodLayout === 'list' ? 'list' : 'grid',
      night: v.night === 'on' || v.night === 'off' ? v.night : 'auto',
      heroPreview: v.heroPreview !== false,
      openLast: v.openLast === true,
    };
  } catch {
    return { format: 'ts', engine: 'auto', quality: 'auto', latency: 'normal', vodLayout: 'grid', night: 'auto', heroPreview: true, openLast: false };
  }
}

export function saveSettings(s: Settings): void {
  localStorage.setItem(SETTINGS, JSON.stringify(s));
}
