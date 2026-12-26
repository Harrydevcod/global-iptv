// Aviso de conta a terminar (como a app Android: 7 dias antes).
import { storeId } from './accountStore';
import type { XtreamClient } from './xtream';

export const WARN_DAYS = 7;
const REFRESH_MS = 12 * 3600 * 1000;
// Nome opaco: o antigo ('giptv.expiry.' + conta) mostrava servidor e utilizador.
const key = (account: string) => 'giptv.expiry.' + storeId(account);
const oldKey = (account: string) => 'giptv.expiry.' + account;

/** Dias que faltam (arredondado para cima); negativo = já terminou. null = sem data. */
export function daysLeft(expiresAt: number | null, now = Date.now()): number | null {
  if (!expiresAt) return null;
  const ms = expiresAt - now;
  return ms <= 0 ? -1 : Math.ceil(ms / 86400000);
}

/** Mostra o aviso só nos últimos 7 dias ou depois de terminar. */
export function shouldWarn(days: number | null): boolean {
  return days !== null && days <= WARN_DAYS;
}

interface Saved {
  exp: number | null;
  at: number;
}

function read(account: string, storage: Pick<Storage, 'getItem'>): Saved | null {
  try {
    const v = JSON.parse(storage.getItem(key(account)) ?? 'null');
    return v && typeof v.at === 'number' ? v : null;
  } catch {
    return null;
  }
}

/** Data de fim da conta: guardada (12 h) ou pedida ao servidor. */
export async function accountExpiry(
  client: Pick<XtreamClient, 'accountKey' | 'login'>,
  storage: Pick<Storage, 'getItem' | 'setItem'> = localStorage,
  now = Date.now(),
): Promise<number | null> {
  const saved = read(client.accountKey, storage);
  if (saved && now - saved.at < REFRESH_MS) return saved.exp;
  try {
    const info = await client.login();
    const exp = info.expiresAt ? info.expiresAt.getTime() : null;
    storage.setItem(key(client.accountKey), JSON.stringify({ exp, at: now }));
    (storage as Partial<Storage>).removeItem?.(oldKey(client.accountKey));
    return exp;
  } catch {
    return saved?.exp ?? null;
  }
}
