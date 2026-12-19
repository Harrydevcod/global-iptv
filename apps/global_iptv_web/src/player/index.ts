import type { Engine } from '../core/storage';
import { AvPlayPlayer, avplayAvailable } from './avplay';
import { Html5Player } from './html5';
import { FULL, type OpenOptions, type Player, type PlayerEvents, type Rect } from './types';

export type { Player, PlayerEvents, Rect } from './types';
export { FULL } from './types';

export interface VideoState {
  /** Há vídeo a tocar (ou a abrir). */
  active: boolean;
  rect: Rect;
  underlay: boolean;
  url: string | null;
  engine: string;
}

/**
 * Um só leitor para toda a app (como o handoff da app Flutter): a
 * pré-visualização passa a ecrã inteiro sem voltar a abrir o canal, o que
 * importa para contas Xtream com uma só ligação.
 */
class VideoController {
  private player: Player | null = null;
  private engine: Engine = 'auto';
  private host: HTMLElement | null = null;
  private listeners = new Set<(s: VideoState) => void>();
  private events: PlayerEvents | null = null;
  state: VideoState = { active: false, rect: FULL, underlay: false, url: null, engine: '' };

  attach(host: HTMLElement): void {
    this.host = host;
  }

  setEngine(engine: Engine): void {
    if (engine === this.engine) return;
    this.engine = engine;
    this.player?.destroy();
    this.player = null;
    this.update({ active: false, url: null });
  }

  private ensure(): Player {
    if (!this.player) {
      if (!this.host) throw new Error('VideoLayer ainda não montado');
      const useAv = (this.engine === 'avplay' || this.engine === 'auto') && avplayAvailable();
      this.player = useAv ? new AvPlayPlayer(this.host) : new Html5Player(this.host);
    }
    return this.player;
  }

  /**
   * Abre [url] em [rect]. Se já estiver a tocar o mesmo endereço, só muda o
   * retângulo e devolve true (o vídeo já está no ecrã).
   */
  play(url: string, rect: Rect, events: PlayerEvents, options?: OpenOptions): boolean {
    const p = this.ensure();
    p.setRect(rect);
    this.events = events;
    if (this.state.url === url && this.state.active) {
      this.update({ rect });
      return true;
    }
    p.open(url, {
      onFirstFrame: () => this.events?.onFirstFrame(),
      onBuffering: (b) => this.events?.onBuffering(b),
      onError: (m) => this.events?.onError(m),
      onEnded: () => this.events?.onEnded?.(),
    }, options);
    this.update({ active: true, rect, url, underlay: p.underlay, engine: p.name });
    return false;
  }

  /** Muda quem recebe os eventos (ex.: a pré-visualização passa ao ecrã inteiro). */
  listen(events: PlayerEvents | null): void {
    this.events = events;
  }

  pause(): void {
    this.player?.pause();
  }

  resume(): void {
    this.player?.resume();
  }

  seek(ms: number): void {
    this.player?.seek(ms);
  }

  time(): { position: number; duration: number } {
    return this.player?.time() ?? { position: 0, duration: 0 };
  }

  setRect(rect: Rect): void {
    this.player?.setRect(rect);
    this.update({ rect });
  }

  stop(): void {
    this.player?.stop();
    this.events = null;
    this.update({ active: false, url: null });
  }

  subscribe(fn: (s: VideoState) => void): () => void {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  private update(patch: Partial<VideoState>): void {
    this.state = { ...this.state, ...patch };
    this.listeners.forEach((fn) => fn(this.state));
  }
}

export const video = new VideoController();
