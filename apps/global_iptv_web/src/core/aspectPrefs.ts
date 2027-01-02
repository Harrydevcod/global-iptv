// Proporção escolhida no leitor, guardada por canal (como na app Android) ou para os filmes.
import type { Aspect } from '../player';

const KEY = 'giptv.aspect';
const MAX = 300;

function read(): Record<string, Aspect> {
  try {
    return (JSON.parse(localStorage.getItem(KEY) ?? '{}') as Record<string, Aspect>) || {};
  } catch {
    return {};
  }
}

export function loadAspect(key: string): Aspect {
  return read()[key] ?? 'fit';
}

export function saveAspect(key: string, aspect: Aspect): void {
  const all = read();
  delete all[key];
  if (aspect !== 'fit') all[key] = aspect;
  const keys = Object.keys(all);
  for (const k of keys.slice(0, Math.max(0, keys.length - MAX))) delete all[k];
  try {
    localStorage.setItem(KEY, JSON.stringify(all));
  } catch {
    // sem espaço: fica só nesta sessão
  }
}
