export interface PlayerEvents {
  /** Primeira imagem no ecrã (para medir o zapping). */
  onFirstFrame(): void;
  onBuffering(buffering: boolean): void;
  onError(message: string): void;
  /** Filme/episódio chegou ao fim. */
  onEnded?(): void;
}

export interface OpenOptions {
  /** Começar nesta posição (ms), para "Continuar". */
  startAt?: number;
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
  stop(): void;
  destroy(): void;
}
