import { useEffect, useRef } from 'react';
import { keyOf, type Key } from './platform/platform';

/** Recebe as teclas do comando enquanto [active]. Devolve true se tratou. */
export function useKeys(handler: (key: Key, e: KeyboardEvent) => boolean | void, active = true): void {
  const ref = useRef(handler);
  ref.current = handler;
  useEffect(() => {
    if (!active) return;
    const listener = (e: KeyboardEvent) => {
      const key = keyOf(e);
      if (!key) return;
      if (ref.current(key, e) !== false) e.preventDefault();
    };
    window.addEventListener('keydown', listener);
    return () => window.removeEventListener('keydown', listener);
  }, [active]);
}

export const clamp = (v: number, min: number, max: number): number => Math.max(min, Math.min(max, v));
