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
