// Mini-leitor de filmes e episódios: Voltar no ecrã inteiro deixa o vídeo a
// tocar num canto (como na app PC/Android) enquanto se navega na app.
import type { Rect } from '../player';
import type { VodItem } from './xtream';

export interface MiniVod {
  queue: VodItem[];
  index: number;
  series?: VodItem;
  /** Endereço a tocar: se o leitor abrir outra coisa, o mini-leitor fecha. */
  url: string;
}

/** Canto inferior direito, 16:9, no desenho de 1280x720. */
export const MINI: Rect = { x: 872, y: 480, w: 384, h: 216 };

let current: MiniVod | null = null;
const listeners = new Set<(m: MiniVod | null) => void>();

export const miniVod = {
  get: (): MiniVod | null => current,
  set(m: MiniVod | null): void {
    if (m === current) return;
    current = m;
    listeners.forEach((f) => f(m));
  },
  subscribe(f: (m: MiniVod | null) => void): () => void {
    listeners.add(f);
    return () => listeners.delete(f);
  },
};
