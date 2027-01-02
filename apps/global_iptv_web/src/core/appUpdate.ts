// Liga a app ao carregador de atualizações (src/updater/loader.ts), que só
// existe no pacote da TV. No PC (npm run dev) não há carregador.
import { useEffect, useState } from 'react';
import type { GiptvUpdate } from '../updater/loader';

export function updater(): GiptvUpdate | null {
  return (typeof window !== 'undefined' && window.giptvUpdate) || null;
}

/** Diz ao carregador que a app arrancou (senão, à 2.ª falha volta à versão do pacote). */
export function markBooted() {
  updater()?.booted();
  lastUpdateCheck();
}

let lastCheck: Date | null = null;
let hooked = false;
/** Hora da última procura terminada (vista pela app, desde que abriu). */
export function lastUpdateCheck(): Date | null {
  const u = updater();
  if (u && !hooked) {
    hooked = true;
    u.onChange(() => {
      if (u.status !== 'checking' && u.status !== 'downloading' && u.status !== 'idle') lastCheck = new Date();
    });
  }
  return lastCheck;
}

export function useUpdater(): GiptvUpdate | null {
  const u = updater();
  const [, setTick] = useState(0);
  useEffect(() => u?.onChange(() => setTick((t) => t + 1)), [u]);
  return u;
}

/** Endereço do manifesto (o mesmo do carregador; ver scripts/build-loader.mjs). */
export const UPDATE_URL: string =
  (import.meta.env.VITE_TV_UPDATE_URL as string | undefined) || 'https://raw.githubusercontent.com/Harrydevcod/global-iptv/tv-updates/tizen/manifest.json';

/** Novidades da versão descarregada (campo notes do manifesto), ou []. */
export async function pendingNotes(build: number): Promise<string[]> {
  try {
    const r = await fetch(`${UPDATE_URL}${UPDATE_URL.includes('?') ? '&' : '?'}t=${Date.now()}`, { cache: 'no-store' });
    const m = (await r.json()) as { build?: number; notes?: unknown };
    if (m.build !== build || !Array.isArray(m.notes)) return [];
    return m.notes.filter((n): n is string => typeof n === 'string').map((n) => n.slice(0, 200)).slice(0, 12);
  } catch {
    return [];
  }
}

const SEEN = 'giptv.seenVersion';
const LATER = 'giptv.update.later';

/** Versão vista da última vez; guarda a atual. Devolve a anterior ('' no 1.º arranque). */
export function takeSeenVersion(current: string): string {
  let seen = '';
  try {
    seen = localStorage.getItem(SEEN) ?? '';
    localStorage.setItem(SEEN, current);
  } catch {
    // sem armazenamento
  }
  return seen;
}

/** "Depois" na janela de nova versão: não volta a perguntar por esta. */
export function postponed(build: number): boolean {
  return localStorage.getItem(LATER) === String(build);
}
export function postpone(build: number): void {
  localStorage.setItem(LATER, String(build));
}
