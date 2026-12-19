export interface PlayerEvents {
  /** Primeira imagem no ecrã (para medir o zapping). */
  onFirstFrame(): void;
  onBuffering(buffering: boolean): void;
  onError(message: string): void;
}

/** Leitor comum: uma implementação por motor (AVPlay na Samsung, HTML5 no resto). */
export interface Player {
  readonly name: string;
  open(url: string, events: PlayerEvents): void;
  stop(): void;
  destroy(): void;
}
