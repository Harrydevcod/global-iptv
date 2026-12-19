export interface PlayerEvents {
  /** Primeira imagem no ecrã (para medir o zapping). */
  onFirstFrame(): void;
  onBuffering(buffering: boolean): void;
  onError(message: string): void;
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
  open(url: string, events: PlayerEvents): void;
  setRect(rect: Rect): void;
  stop(): void;
  destroy(): void;
}
