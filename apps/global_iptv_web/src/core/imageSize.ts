// Pede imagens do TMDB no tamanho que a TV mostra (muitos servidores IPTV
// mandam "original": 2000×3000 px = ~24 MB descodificados por capa).
const TMDB = /^(https?:\/\/image\.tmdb\.org\/t\/p\/)(original|w\d+|h\d+)(\/.+)$/i;
const SIZES = [92, 154, 185, 342, 500, 780, 1280];

/** width = largura em píxeis do ecrã da app (1280); a TV amplia 1,5×. */
export function sizedImage(url: string, width: number): string {
  const m = TMDB.exec(url);
  if (!m) return url;
  const want = width * 1.5;
  const size = SIZES.find((s) => s >= want) ?? 1280;
  // Os tamanhos de capa e de fundo do TMDB são listas diferentes; w780/w1280 só
  // existem para fundos, w92–w500 para capas (w342/w500 existem nos dois).
  const ok = size <= 500 || size === 780 || size === 1280 ? size : 1280;
  return `${m[1]}w${ok}${m[3]}`;
}
