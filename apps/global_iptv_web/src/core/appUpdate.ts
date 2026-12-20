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
}

export function useUpdater(): GiptvUpdate | null {
  const u = updater();
  const [, setTick] = useState(0);
  useEffect(() => u?.onChange(() => setTick((t) => t + 1)), [u]);
  return u;
}
