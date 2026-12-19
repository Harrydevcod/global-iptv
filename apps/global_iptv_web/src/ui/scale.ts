// A app é desenhada a 1280x720 e ampliada para o ecrã (1,5x numa TV 1920x1080).
export const DESIGN_W = 1280;
export const DESIGN_H = 720;

export let uiScale = 1;

export function fitToScreen(root: HTMLElement): void {
  const apply = () => {
    uiScale = Math.min(window.innerWidth / DESIGN_W, window.innerHeight / DESIGN_H) || 1;
    root.style.transform = `scale(${uiScale})`;
  };
  apply();
  window.addEventListener('resize', apply);
}

/** Retângulo de um elemento no espaço de desenho (para pôr o vídeo por cima). */
export function designRect(el: Element): { x: number; y: number; w: number; h: number } {
  const r = el.getBoundingClientRect();
  return { x: Math.round(r.left / uiScale), y: Math.round(r.top / uiScale), w: Math.round(r.width / uiScale), h: Math.round(r.height / uiScale) };
}
