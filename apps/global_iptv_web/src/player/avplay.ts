import { NO_TRACKS, aspectRect, type AudioState, type Aspect, type OpenOptions, type Player, type PlayerEvents, type Rect, type Tracks } from './types';
import { channelsLabel, trackLabel } from './trackNames';
import { tr } from '../i18n';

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
  setBufferingParam?(option: string, unit: string, amount: number): void;
  getState(): string;
  pause(): void;
  seekTo(ms: number, ok?: () => void, fail?: () => void): void;
  getCurrentTime(): number;
  getDuration(): number;
  getTotalTrackInfo?(): StreamInfo[];
  getCurrentStreamInfo?(): StreamInfo[];
  setSelectTrack?(type: string, index: number): void;
  setSilentSubtitle?(silent: boolean): void;
  setSubtitlePosition?(ms: number): void;
  getStreamingProperty?(name: string): string;
  suspend?(): void;
  restore?(): void;
}

interface StreamInfo {
  index: number;
  type: 'VIDEO' | 'AUDIO' | 'TEXT' | string;
  extra_info: string;
}

function extra(info: StreamInfo): Record<string, string> {
  try {
    return JSON.parse(info.extra_info) as Record<string, string>;
  } catch {
    return {};
  }
}

/** Texto da legenda sem etiquetas (<i>, <font>…). */
export function plainSubtitle(text: string): string {
  return text
    .replace(/<br\s*\/?>/gi, '\n')
    .replace(/<[^>]+>/g, '')
    .replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .trim();
}

function api(): AVPlay | null {
  return ((window.webapis as { avplay?: AVPlay } | undefined)?.avplay) ?? null;
}

export const avplayAvailable = (): boolean => api() !== null;

import { avplayLast } from '../core/videoDebug';
import { timed, traceMark } from '../core/trace';

const k = 1920 / 1280;

export class AvPlayPlayer implements Player {
  readonly name = 'AVPlay';
  readonly underlay = true;
  private obj: HTMLObjectElement;
  private session = 0;
  private rect: Rect = { x: 0, y: 0, w: 1280, h: 720 };
  private aspect: Aspect = 'fit';
  private textOn = false;
  private subTimer: ReturnType<typeof setTimeout> | undefined;
  readonly aspects: Aspect[] = ['fit', 'wide', 'classic'];
  onSubtitle: ((text: string | null) => void) | null = null;

  constructor(host: HTMLElement) {
    this.obj = document.createElement('object');
    this.obj.type = 'application/avplayer';
    this.obj.style.cssText = 'position:absolute;left:0;top:0;width:1px;height:1px';
    host.appendChild(this.obj);
    // Ao sair para o menu da TV e voltar, o AVPlay perde muitas vezes o som
    // (ou a imagem) se não for suspenso e reposto (guia da Samsung).
    document.addEventListener('visibilitychange', this.onVisibility);
  }

  // Guardado para poder tirar em destroy() (o motor troca entre pré-visualização
  // e ecrã inteiro; sem isto juntavam-se ouvintes a suspender o mesmo AVPlay).
  private readonly onVisibility = (): void => {
    {
      const av = api();
      if (!av || av.getState() === 'NONE') return;
      try {
        if (document.hidden) av.suspend?.();
        else av.restore?.();
      } catch {
        // segue
      }
    }
  };

  private audioSig = '';
  private audioCurSeen = false;
  private audioLang = '';
  private changed = false;

  /**
   * Som perdido no AVPlay: a lista de faixas de áudio mudou a meio (o canal
   * trocou de codec, ex. AC3 → AAC) ou deixou de haver faixa de áudio ativa.
   */
  audioState(): AudioState {
    const av = api();
    if (!av?.getTotalTrackInfo || av.getState() !== 'PLAYING') return 'unknown';
    try {
      const all = av.getTotalTrackInfo().filter((t) => t.type === 'AUDIO');
      if (!all.length) return 'unknown';
      const cur = (av.getCurrentStreamInfo?.() ?? []).find((t) => t.type === 'AUDIO');
      const sig = all.map((t) => `${t.index}:${t.extra_info}`).join('|');
      if (cur) {
        this.audioLang = extra(cur).language || this.audioLang;
        this.audioCurSeen = true;
      }
      if (this.audioSig !== '' && sig !== this.audioSig) this.changed = true;
      this.audioSig = sig;
      // Muitos filmes (MKV/MP4) nunca dizem a faixa ativa: sem a ter visto
      // antes, não é perda de som (antes reabria o filme a cada 12 s).
      if (this.changed) return 'lost';
      if (!cur) return this.audioCurSeen ? 'lost' : 'unknown';
      return 'ok';
    } catch {
      return 'unknown';
    }
  }

  fixAudio(): void {
    const av = api();
    if (!av?.getTotalTrackInfo) return;
    try {
      const all = av.getTotalTrackInfo().filter((t) => t.type === 'AUDIO');
      const pick = all.find((t) => this.audioLang && extra(t).language === this.audioLang) ?? all[0];
      if (pick) av.setSelectTrack?.('AUDIO', pick.index);
      this.changed = false;
    } catch {
      // segue
    }
  }

  private applyRect(av: AVPlay): void {
    const r = aspectRect(this.rect, this.aspect);
    // Em várias TVs (Tizen 5.5 incluído) a imagem só aparece dentro da área do
    // próprio <object>: com 1 px no canto, o ecrã inteiro funcionava mas a
    // pré-visualização ficava preta só com som. O objeto segue o retângulo.
    const st = this.obj.style;
    st.left = `${r.x}px`;
    st.top = `${r.y}px`;
    st.width = `${Math.max(1, r.w)}px`;
    st.height = `${Math.max(1, r.h)}px`;
    try {
      av.setDisplayRect(Math.round(r.x * k), Math.round(r.y * k), Math.round(r.w * k), Math.round(r.h * k));
      avplayLast.sent = `${Math.round(r.x * k)},${Math.round(r.y * k)} ${Math.round(r.w * k)}x${Math.round(r.h * k)}`;
      avplayLast.state = av.getState();
      av.setDisplayMethod(this.aspect === 'fit' ? 'PLAYER_DISPLAY_MODE_LETTER_BOX' : 'PLAYER_DISPLAY_MODE_FULL_SCREEN');
    } catch {
      // ainda não aberto
    }
  }

  setAspect(aspect: Aspect): void {
    this.aspect = this.aspects.includes(aspect) ? aspect : 'fit';
    const av = api();
    if (av && av.getState() !== 'NONE') this.applyRect(av);
  }

  private showSubtitle(text: string | null, ms = 0): void {
    clearTimeout(this.subTimer);
    this.onSubtitle?.(text);
    if (text && ms > 0) this.subTimer = setTimeout(() => this.onSubtitle?.(null), ms);
  }

  tracks(): Tracks {
    const av = api();
    if (!av?.getTotalTrackInfo || av.getState() === 'NONE') return NO_TRACKS;
    try {
      const all = av.getTotalTrackInfo();
      const cur = av.getCurrentStreamInfo?.() ?? [];
      const audio = all.filter((t) => t.type === 'AUDIO').map((t, i) => {
        const x = extra(t);
        return { id: t.index, lang: x.language, label: trackLabel(i, x.language, [x.fourCC, channelsLabel(Number(x.channels))].filter(Boolean).join(' ')) };
      });
      const text = all.filter((t) => t.type === 'TEXT').map((t, i) => {
        const x = extra(t);
        return { id: t.index, lang: x.track_lang || x.language, label: trackLabel(i, x.track_lang || x.language) };
      });
      const audioId = cur.find((t) => t.type === 'AUDIO')?.index ?? audio[0]?.id ?? -1;
      const curText = cur.find((t) => t.type === 'TEXT')?.index;
      return { audio, text, audioId, textId: this.textOn && curText !== undefined ? curText : -1 };
    } catch {
      return NO_TRACKS;
    }
  }

  selectAudio(id: number): void {
    try {
      api()?.setSelectTrack?.('AUDIO', id);
    } catch {
      // segue
    }
  }

  selectText(id: number): void {
    const av = api();
    if (!av) return;
    try {
      if (id < 0) {
        this.textOn = false;
        av.setSilentSubtitle?.(true);
        this.showSubtitle(null);
        return;
      }
      av.setSelectTrack?.('TEXT', id);
      av.setSilentSubtitle?.(false);
      this.textOn = true;
    } catch {
      // segue
    }
  }

  setSubtitleDelay(ms: number): void {
    try {
      api()?.setSubtitlePosition?.(Math.round(ms));
    } catch {
      // segue
    }
  }

  stats(): [string, string][] {
    const av = api();
    if (!av || av.getState() === 'NONE') return [];
    const out: [string, string][] = [['Motor', 'AVPlay']];
    try {
      for (const t of av.getCurrentStreamInfo?.() ?? []) {
        const x = extra(t);
        if (t.type === 'VIDEO') {
          if (x.Width && x.Height) out.push(['Resolução', `${x.Width}x${x.Height}`]);
          if (x.fourCC) out.push(['Vídeo', x.fourCC]);
          if (x.framerate) out.push(['Imagens/s', String(Math.round(Number(x.framerate) / (Number(x.framerate) > 1000 ? 1000 : 1)))]);
          if (Number(x.Bit_rate) > 0) out.push(['Débito do vídeo', `${(Number(x.Bit_rate) / 1e6).toFixed(1)} Mbit/s`]);
        } else if (t.type === 'AUDIO') {
          out.push(['Áudio', [x.fourCC, channelsLabel(Number(x.channels)), x.sample_rate ? `${Math.round(Number(x.sample_rate) / 1000)} kHz` : ''].filter(Boolean).join(' · ')]);
        }
      }
    } catch {
      // segue
    }
    try {
      const bw = Number(av.getStreamingProperty?.('CURRENT_BANDWIDTH'));
      if (bw > 0) out.push(['Ligação', `${(bw / 1e6).toFixed(1)} Mbit/s`]);
    } catch {
      // nem todos os conteúdos têm
    }
    try {
      const { position } = this.time();
      out.push(['Estado', av.getState()]);
      if (position) out.push(['Posição', `${Math.round(position / 1000)} s`]);
    } catch {
      // segue
    }
    return out;
  }

  setRect(rect: Rect): void {
    this.rect = rect;
    const av = api();
    if (av && av.getState() !== 'NONE') this.applyRect(av);
  }

  open(url: string, events: PlayerEvents, options: OpenOptions = {}): void {
    const av = api();
    if (!av) return events.onError(tr('AVPlay não está disponível nesta TV.'));
    timed('avplay.close', () => this.close(av));
    const id = ++this.session;
    const live = () => id === this.session;
    let first = false;
    this.audioSig = '';
    this.changed = false;
    this.audioCurSeen = false;
    try {
      timed('avplay.open', () => av.open(url));
      timed('avplay.rect', () => this.applyRect(av));
      this.textOn = false;
      this.showSubtitle(null);
      av.setTimeoutForBuffering?.(10);
      if (options.vod) {
        // Filmes: 10 s para começar e 15 s depois de parar, menos paragens a meio.
        try {
          av.setBufferingParam?.('PLAYER_BUFFER_FOR_PLAY', 'PLAYER_BUFFER_SIZE_IN_SECOND', 10);
          av.setBufferingParam?.('PLAYER_BUFFER_FOR_RESUME', 'PLAYER_BUFFER_SIZE_IN_SECOND', 15);
        } catch {
          // TV antiga sem este ajuste.
        }
      } else if (options.latency === 'low') {
        // Reserva mínima que o AVPlay aceita (4 s) para ficar perto do direto.
        try {
          av.setBufferingParam?.('PLAYER_BUFFER_FOR_PLAY', 'PLAYER_BUFFER_SIZE_IN_SECOND', 4);
          av.setBufferingParam?.('PLAYER_BUFFER_FOR_RESUME', 'PLAYER_BUFFER_SIZE_IN_SECOND', 4);
        } catch {
          // TV antiga sem este ajuste.
        }
      }
      av.setListener({
        onbufferingstart: () => live() && events.onBuffering(true),
        onbufferingcomplete: () => live() && events.onBuffering(false),
        oncurrentplaytime: () => {
          if (live() && !first) {
            first = true;
            this.applyRect(av);
            events.onBuffering(false);
            events.onFirstFrame();
          }
        },
        onsubtitlechange: (duration: unknown, text: unknown) => {
          if (live() && this.textOn) this.showSubtitle(plainSubtitle(String(text ?? '')) || null, Number(duration) || 4000);
        },
        onerror: (e: unknown) => live() && events.onError(tr('Erro do leitor: {0}', String(e))),
        onstreamcompleted: () => {
          if (!live()) return;
          if (events.onEnded) events.onEnded();
          else events.onError(tr('O canal terminou a emissão.'));
        },
      });
      const t0 = performance.now();
      av.prepareAsync(
        () => {
          if (!live()) return;
          traceMark('avplay.prepare', Math.round(performance.now() - t0));
          // Algumas TVs esquecem o retângulo no prepare: o vídeo ia para o ecrã
          // inteiro, por baixo da página, e só se ouvia o som.
          this.applyRect(av);
          const go = () => {
            if (live()) timed('avplay.play', () => av.play());
          };
          if (options.startAt && options.startAt > 0) {
            // Retomar: seekTo com respostas (assíncrono). Sem elas, a TV de 2020
            // ficava segundos presa e o comando sem responder.
            let done = false;
            const once = () => {
              if (done) return;
              done = true;
              traceMark('avplay.seek', Math.round(performance.now() - t1));
              go();
            };
            const t1 = performance.now();
            try {
              av.seekTo(options.startAt, once, once);
              setTimeout(once, 8000);
            } catch {
              once();
            }
          } else go();
        },
        (e) => live() && events.onError(tr('O canal não abriu: {0}', String((e as { name?: string })?.name ?? e))),
      );
    } catch (e) {
      events.onError(tr('O canal não abriu: {0}', String((e as { name?: string })?.name ?? e)));
    }
  }

  private close(av: AVPlay): void {
    try {
      if (av.getState() !== 'NONE') {
        timed('avplay.stop', () => av.stop());
        timed('avplay.closeOnly', () => av.close());
      }
    } catch {
      // já fechado
    }
  }

  pause(): void {
    try {
      api()?.pause();
    } catch {
      // segue
    }
  }

  resume(): void {
    try {
      api()?.play();
    } catch {
      // segue
    }
  }

  seek(ms: number): void {
    try {
      api()?.seekTo(Math.max(0, Math.round(ms)));
    } catch {
      // segue
    }
  }

  time(): { position: number; duration: number } {
    try {
      const av = api();
      if (!av || av.getState() === 'NONE') return { position: 0, duration: 0 };
      return { position: av.getCurrentTime() || 0, duration: av.getDuration() || 0 };
    } catch {
      return { position: 0, duration: 0 };
    }
  }

  stop(): void {
    this.session++;
    this.showSubtitle(null);
    const av = api();
    if (av) this.close(av);
  }

  destroy(): void {
    document.removeEventListener('visibilitychange', this.onVisibility);
    this.stop();
    this.obj.remove();
  }
}
