// Modo noite: menos luz azul e menos brilho, para ver TV às escuras.
import type { NightMode } from './storage';

/** Das 19h às 7h, no modo automático. */
export function isNight(mode: NightMode, now = new Date()): boolean {
  if (mode === 'on') return true;
  if (mode === 'off') return false;
  const h = now.getHours();
  return h >= 19 || h < 7;
}

/** Liga ou desliga as cores de noite (bloco :root[data-night] em index.css). */
export function applyNight(on: boolean): void {
  const el = document.documentElement;
  if (on) el.setAttribute('data-night', '1');
  else el.removeAttribute('data-night');
}
