// Diagnóstico do vídeo (Definições > Leitor): faixas à volta do vídeo meio
// transparentes e medidas no ecrã. Serve para ver na TV se o AVPlay desenha
// fora do retângulo (o vídeo aparece por trás das faixas) ou se algo o tapa.
const KEY = 'giptv.videoDebug';
const subs = new Set<(on: boolean) => void>();

export const videoDebug = (): boolean => localStorage.getItem(KEY) === '1';

export function setVideoDebug(on: boolean): void {
  if (on) localStorage.setItem(KEY, '1');
  else localStorage.removeItem(KEY);
  subs.forEach((f) => f(on));
}

export function onVideoDebug(f: (on: boolean) => void): () => void {
  subs.add(f);
  return () => subs.delete(f);
}

/** Último retângulo enviado ao AVPlay (píxeis do ecrã), para mostrar no diagnóstico. */
export const avplayLast: { sent: string; state: string } = { sent: '-', state: '-' };
