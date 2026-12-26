export interface PlayerEvents {
  /** Primeira imagem no ecrã (para medir o zapping). */
  onFirstFrame(): void;
  onBuffering(buffering: boolean): void;
  onError(message: string): void;
  /** Filme/episódio chegou ao fim. */
  onEnded?(): void;
  /** Aviso curto para o ecrã (ex.: o som foi recuperado). */
  onNotice?(message: string): void;
}

/** Estado do som: ok, perdido (imagem anda mas o áudio parou) ou não se sabe. */
export type AudioState = 'ok' | 'lost' | 'unknown';

/** Faixa de áudio ou de legendas do vídeo. id = índice do próprio motor. */
export interface Track {
  id: number;
  label: string;
  /** Código de língua do motor (pt, por, pt-BR…), se houver. */
  lang?: string;
}

export interface Tracks {
  audio: Track[];
  text: Track[];
  /** id da faixa ativa; -1 = nenhuma (legendas desligadas). */
  audioId: number;
  textId: number;
}

export const NO_TRACKS: Tracks = { audio: [], text: [], audioId: -1, textId: -1 };

/** Proporção da imagem (como AspectMode da app Android). */
export type Aspect = 'fit' | 'fill' | 'wide' | 'classic';

/** Retângulo ocupado pela imagem dentro de [r] para uma proporção forçada. */
export function aspectRect(r: Rect, aspect: Aspect): Rect {
  if (aspect !== 'classic') return r;
  const w = Math.min(r.w, Math.round((r.h * 4) / 3));
  return { x: r.x + Math.round((r.w - w) / 2), y: r.y, w, h: r.h };
}

export interface OpenOptions {
  /** Começar nesta posição (ms), para "Continuar". */
  startAt?: number;
  /** Direto: 'low' fica mais perto da emissão (reserva curta). */
  latency?: 'normal' | 'low';
  /** Filme/episódio: reserva maior para não parar (não há direto a acompanhar). */
  vod?: boolean;
  /** Pré-visualização pequena: preferir o HLS do próprio aparelho e reservas curtas (menos memória). */
  preview?: boolean;
}

/** Retângulo no espaço de desenho da app (1280x720). */
export interface Rect {
  x: number;
  y: number;
  w: number;
  h: number;
}

export const FULL: Rect = { x: 0, y: 0, w: 1280, h: 720 };

/** Leitor comum: uma implementação por motor (AVPlay na Samsung, HTML5 no resto). */
export interface Player {
  readonly name: string;
  /** O vídeo fica por baixo da página (é preciso um "buraco" no fundo). */
  readonly underlay: boolean;
  open(url: string, events: PlayerEvents, options?: OpenOptions): void;
  pause(): void;
  resume(): void;
  /** Salta para [ms]. */
  seek(ms: number): void;
  /** Posição e duração em ms (duração 0 = direto ou desconhecida). */
  time(): { position: number; duration: number };
  setRect(rect: Rect): void;
  /** Faixas de áudio/legendas que o motor conhece (pode mudar depois de abrir). */
  tracks(): Tracks;
  selectAudio(id: number): void;
  /** -1 desliga as legendas do vídeo. */
  selectText(id: number): void;
  /** Atraso das legendas em ms (+ mostra mais tarde). */
  setSubtitleDelay(ms: number): void;
  /** Proporções que este motor consegue fazer. */
  readonly aspects: Aspect[];
  setAspect(aspect: Aspect): void;
  /** Linhas "nome: valor" para a janela de estatísticas. */
  stats(): [string, string][];
  /** Texto da legenda a mostrar agora (a app desenha-o por cima do vídeo). */
  onSubtitle: ((text: string | null) => void) | null;
  /** Vigia do som (ver player/index.ts). */
  audioState?(): AudioState;
  /** Tentativa leve de recuperar o som sem reabrir (volta a escolher a faixa). */
  fixAudio?(): void;
  stop(): void;
  destroy(): void;
  /** Sem som (só HTML5; o AVPlay não tem). */
  setMuted?(muted: boolean): void;
}
