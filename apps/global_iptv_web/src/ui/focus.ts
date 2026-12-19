import { useEffect } from 'react';
import {
  init,
  SpatialNavigation,
  navigateByDirection,
  pause,
  resume,
  setFocus,
  useFocusable,
  type UseFocusableConfig,
} from '@noriginmedia/norigin-spatial-navigation';

export { FocusContext, setFocus, getCurrentFocusKey, doesFocusableExist, navigateByDirection } from '@noriginmedia/norigin-spatial-navigation';

let started = false;

/** Navegação por setas (Norigin), com medidas reais do ecrã (a app está ampliada 1,5x). */
export function startNavigation(): void {
  if (started) return;
  started = true;
  init({ useGetBoundingClientRect: true, throttle: 0, distanceCalculationMethod: 'center' });
  // Para os testes automáticos no PC.
  if (import.meta.env.DEV) (window as unknown as Record<string, unknown>).__nav = SpatialNavigation;
}

/**
 * Elemento focável com o comando. Ao receber o foco fica à vista na sua
 * lista (sem animações pesadas nas TVs lentas).
 */
export function useTv<E extends HTMLElement = HTMLDivElement, P = object>(cfg: UseFocusableConfig<P> & { scroll?: boolean } = {}) {
  const { scroll = true, onFocus, ...rest } = cfg;
  const r = useFocusable<P, E>({
    ...rest,
    onFocus: (layout, props, details) => {
      if (scroll) {
        const el = layout.node as HTMLElement | undefined;
        try {
          el?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
        } catch {
          // segue
        }
      }
      onFocus?.(layout, props, details);
    },
  });
  return r;
}

/** Foca [key] quando o ecrã abre (depois de os elementos existirem). */
export function useInitialFocus(key: string | null, deps: unknown[] = []): void {
  useEffect(() => {
    if (!key) return;
    const t = setTimeout(() => setFocus(key), 0);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);
}

/** Campo de texto: enquanto se escreve, as setas mexem no texto e não no foco. */
export const editing = {
  start(): void {
    pause();
  },
  stop(direction?: 'up' | 'down'): void {
    resume();
    if (direction) navigateByDirection(direction, {});
  },
};
