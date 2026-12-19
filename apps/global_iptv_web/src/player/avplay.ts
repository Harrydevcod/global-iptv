import type { Player, PlayerEvents, Rect } from './types';

// Leitor nativo da Samsung: https://developer.samsung.com/smarttv/develop/api-references/samsung-product-api-references/avplay-api.html
// O vídeo é desenhado por baixo da página; as coordenadas são sempre de 1920x1080.

interface AVPlay {
  open(url: string): void;
  close(): void;
  stop(): void;
  play(): void;
  prepareAsync(ok: () => void, fail: (e: unknown) => void): void;
  setDisplayRect(x: number, y: number, w: number, h: number): void;
  setDisplayMethod(m: string): void;
  setListener(l: Record<string, (...a: unknown[]) => void>): void;
  setTimeoutForBuffering?(s: number): void;
  getState(): string;
}

function api(): AVPlay | null {
  return ((window.webapis as { avplay?: AVPlay } | undefined)?.avplay) ?? null;
}

export const avplayAvailable = (): boolean => api() !== null;

const k = 1920 / 1280;

export class AvPlayPlayer implements Player {
  readonly name = 'AVPlay';
  readonly underlay = true;
  private obj: HTMLObjectElement;
  private session = 0;
  private rect: Rect = { x: 0, y: 0, w: 1280, h: 720 };

  constructor(host: HTMLElement) {
    this.obj = document.createElement('object');
    this.obj.type = 'application/avplayer';
    this.obj.style.cssText = 'position:absolute;left:0;top:0;width:1px;height:1px';
    host.appendChild(this.obj);
  }

  private applyRect(av: AVPlay): void {
    const r = this.rect;
    try {
      av.setDisplayRect(Math.round(r.x * k), Math.round(r.y * k), Math.round(r.w * k), Math.round(r.h * k));
    } catch {
      // ainda não aberto
    }
  }

  setRect(rect: Rect): void {
    this.rect = rect;
    const av = api();
    if (av && av.getState() !== 'NONE') this.applyRect(av);
  }

  open(url: string, events: PlayerEvents): void {
    const av = api();
    if (!av) return events.onError('AVPlay não está disponível nesta TV.');
    this.close(av);
    const id = ++this.session;
    const live = () => id === this.session;
    let first = false;
    try {
      av.open(url);
      this.applyRect(av);
      av.setDisplayMethod('PLAYER_DISPLAY_MODE_LETTER_BOX');
      av.setTimeoutForBuffering?.(10);
      av.setListener({
        onbufferingstart: () => live() && events.onBuffering(true),
        onbufferingcomplete: () => live() && events.onBuffering(false),
        oncurrentplaytime: () => {
          if (live() && !first) {
            first = true;
            events.onBuffering(false);
            events.onFirstFrame();
          }
        },
        onerror: (e: unknown) => live() && events.onError(`Erro do leitor: ${String(e)}`),
        onstreamcompleted: () => live() && events.onError('O canal terminou a emissão.'),
      });
      av.prepareAsync(
        () => {
          if (live()) av.play();
        },
        (e) => live() && events.onError(`O canal não abriu: ${String((e as { name?: string })?.name ?? e)}`),
      );
    } catch (e) {
      events.onError(`O canal não abriu: ${String((e as { name?: string })?.name ?? e)}`);
    }
  }

  private close(av: AVPlay): void {
    try {
      if (av.getState() !== 'NONE') {
        av.stop();
        av.close();
      }
    } catch {
      // já fechado
    }
  }

  stop(): void {
    this.session++;
    const av = api();
    if (av) this.close(av);
  }

  destroy(): void {
    this.stop();
    this.obj.remove();
  }
}
