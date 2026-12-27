import Hls from 'hls.js';
import { traceMark } from '../core/trace';
import mpegts from 'mpegts.js';
import { NO_TRACKS, aspectRect, type AudioState, type Aspect, type OpenOptions, type Player, type PlayerEvents, type Rect, type Tracks } from './types';
import { trackLabel } from './trackNames';
import { plainSubtitle } from './avplay';
import { tr } from '../i18n';
import { platform } from '../platform/platform';

// Leitor HTML5: hls.js (dá faixas de áudio/legendas) ou HLS nativo; MPEG-TS com mpegts.js (MSE).
// Usado na LG, no PC e na Samsung quando se escolhe "HTML5" nas opções.
export class Html5Player implements Player {
  readonly name = 'HTML5';
  readonly underlay = false;
  private video: HTMLVideoElement;
  /** Fundo preto do retângulo inteiro (com 4:3 a imagem não o enche). */
  private back: HTMLDivElement;
  private hls: Hls | null = null;
  private ts: mpegts.Player | null = null;
  private session = 0;
  private rect: Rect = { x: 0, y: 0, w: 1280, h: 720 };
  private aspect: Aspect = 'fit';
  private textId = -1;
  private delay = 0;
  private subPoll: ReturnType<typeof setInterval> | undefined;
  private lastSub: string | null = null;
  readonly aspects: Aspect[] = ['fit', 'fill', 'wide', 'classic'];
  onSubtitle: ((text: string | null) => void) | null = null;

  constructor(host: HTMLElement) {
    this.back = document.createElement('div');
    this.back.style.cssText = 'position:absolute;left:0;top:0;width:1280px;height:720px;background:var(--c-black)';
    host.appendChild(this.back);
    this.video = document.createElement('video');
    this.video.style.cssText = 'position:absolute;left:0;top:0;width:1280px;height:720px;background:var(--c-black)';
    this.video.autoplay = true;
    this.video.setAttribute('playsinline', '');
    host.appendChild(this.video);
    // LG: ao carregar em Início a app fica em segundo plano e o vídeo
    // continuava a dar som. Pausa ao esconder e retoma ao voltar.
    document.addEventListener('visibilitychange', this.onVisibility);
  }

  private hiddenPaused = false;
  private readonly onVisibility = (): void => {
    if (document.hidden) {
      if (!this.video.paused) {
        this.hiddenPaused = true;
        this.video.pause();
      }
    } else if (this.hiddenPaused) {
      this.hiddenPaused = false;
      this.resume();
    }
  };

  open(url: string, events: PlayerEvents, options: OpenOptions = {}): void {
    this.teardown();
    const id = ++this.session;
    const live = () => id === this.session;
    const v = this.video;
    let first = false;
    v.onplaying = () => {
      if (!live()) return;
      events.onBuffering(false);
      if (!first) {
        first = true;
        events.onFirstFrame();
      }
    };
    v.onwaiting = () => live() && events.onBuffering(true);
    v.onerror = () => live() && events.onError(tr('Erro do leitor ({0}).', v.error?.code ?? '?'));
    const fail = (msg: string) => live() && events.onError(msg);
    const isHls = /\.m3u8(\?|$)/.test(url) || url.includes('.m3u8%');
    // Filmes e episódios (mp4, mkv…): o próprio vídeo HTML5.
    const isFile = !isHls && !/\.ts(\?|$)/.test(url) && !url.includes('.ts%') && !url.includes('.ts&');
    v.onended = () => live() && events.onEnded?.();
    if (options.startAt && options.startAt > 0) {
      const at = options.startAt / 1000;
      v.onloadedmetadata = () => {
        if (live()) v.currentTime = at;
        v.onloadedmetadata = null;
      };
    } else v.onloadedmetadata = null;

    // Pré-visualização na TV: o HLS do próprio aparelho não usa MSE nem memória
    // do JavaScript (mpegts.js/hls.js guardam o vídeo em memória da app, e a TV
    // de 2020 fica sem memória e prende o comando ao percorrer as listas).
    const nativeHls = isHls && !!v.canPlayType('application/vnd.apple.mpegurl');
    if (isFile) {
      v.src = url;
    } else if ((options.preview || platform === 'webos') && nativeHls) {
      // LG: o HLS do próprio aparelho (descodificação da TV); o hls.js/mpegts.js
      // em JavaScript encravava no arranque e dava travamentos.
      v.src = url;
    } else if (isHls && Hls.isSupported()) {
      const low = options.latency === 'low';
      const hls = new Hls(
        options.preview
          ? { lowLatencyMode: false, maxBufferLength: 6, maxMaxBufferLength: 8, backBufferLength: 0, maxBufferSize: 8 * 1000 * 1000 }
          : low
          ? { lowLatencyMode: true, maxBufferLength: 6, backBufferLength: 10, liveSyncDuration: 3, liveMaxLatencyDuration: 8, maxLiveSyncPlaybackRate: 1.05 }
          : { lowLatencyMode: false, maxBufferLength: 10, backBufferLength: 10 },
      );
      hls.on(Hls.Events.ERROR, (_e, d) => d.fatal && fail(tr('O canal não abriu ({0}).', `HLS: ${d.details}`)));
      hls.loadSource(url);
      hls.attachMedia(v);
      this.hls = hls;
    } else if (nativeHls) {
      // Sem MSE: HLS do próprio navegador (sem escolha de faixas).
      v.src = url;
    } else if (!isHls && mpegts.isSupported()) {
      // Sem limpeza o vídeo guardava todo o direto já visto: na pré-visualização
      // a memória da TV de 2020 esgotava-se e a navegação parava segundos.
      const clean = { autoCleanupSourceBuffer: true, autoCleanupMaxBackwardDuration: 20, autoCleanupMinBackwardDuration: 10 };
      const p = mpegts.createPlayer(
        { type: 'mpegts', isLive: true, url },
        options.latency === 'low'
          ? { ...clean, enableWorker: false, lazyLoad: false, liveBufferLatencyChasing: true, liveBufferLatencyMaxLatency: 3, liveBufferLatencyMinRemain: 0.5 }
          : { ...clean, enableWorker: false, lazyLoad: false, liveBufferLatencyChasing: true, liveBufferLatencyMaxLatency: 6, liveBufferLatencyMinRemain: 1 },
      );
      p.on(mpegts.Events.ERROR, (type: string, detail: string) => fail(tr('O canal não abriu ({0}).', `${type}: ${detail}`)));
      p.attachMediaElement(v);
      p.load();
      this.ts = p;
    } else {
      fail(tr('Este aparelho não consegue tocar este formato. Experimente mudar TS/HLS nas opções.'));
      return;
    }
    const played = v.play();
    if (played && typeof played.catch === 'function') played.catch(() => undefined);
  }

  setRect(rect: Rect): void {
    this.rect = rect;
    const r = aspectRect(rect, this.aspect);
    const bs = this.back.style;
    bs.left = `${rect.x}px`;
    bs.top = `${rect.y}px`;
    bs.width = `${rect.w}px`;
    bs.height = `${rect.h}px`;
    const st = this.video.style;
    st.objectFit = this.aspect === 'fill' ? 'cover' : this.aspect === 'fit' ? 'contain' : 'fill';
    st.left = `${r.x}px`;
    st.top = `${r.y}px`;
    st.width = `${r.w}px`;
    st.height = `${r.h}px`;
  }

  setAspect(aspect: Aspect): void {
    this.aspect = aspect;
    this.setRect(this.rect);
  }

  tracks(): Tracks {
    const hls = this.hls;
    if (hls) {
      return {
        audio: hls.audioTracks.map((t, i) => ({ id: i, label: t.name && !/^audio/i.test(t.name) ? t.name : trackLabel(i, t.lang) })),
        text: hls.subtitleTracks.map((t, i) => ({ id: i, lang: t.lang, label: t.name || trackLabel(i, t.lang) })),
        audioId: hls.audioTrack,
        textId: this.textId,
      };
    }
    if (this.ts) return NO_TRACKS;
    const out: Tracks = { audio: [], text: [], audioId: -1, textId: this.textId };
    const at = (this.video as unknown as { audioTracks?: ArrayLike<{ language: string; label: string; enabled: boolean }> }).audioTracks;
    if (at) {
      for (let i = 0; i < at.length; i++) {
        out.audio.push({ id: i, label: at[i].label || trackLabel(i, at[i].language) });
        if (at[i].enabled) out.audioId = i;
      }
    }
    const tt = this.video.textTracks;
    for (let i = 0; i < tt.length; i++) {
      if (tt[i].kind === 'subtitles' || tt[i].kind === 'captions') out.text.push({ id: i, lang: tt[i].language, label: tt[i].label || trackLabel(i, tt[i].language) });
    }
    return out;
  }

  selectAudio(id: number): void {
    if (this.hls) {
      this.hls.audioTrack = id;
      return;
    }
    const at = (this.video as unknown as { audioTracks?: ArrayLike<{ enabled: boolean }> }).audioTracks;
    if (at) for (let i = 0; i < at.length; i++) at[i].enabled = i === id;
  }

  /** A TextTrack que está a ser lida (escondida: a app desenha o texto). */
  private activeTextTrack(): TextTrack | null {
    const tt = this.video.textTracks;
    if (this.textId < 0) return null;
    if (this.hls) {
      for (let i = 0; i < tt.length; i++) if (tt[i].mode === 'hidden' || tt[i].mode === 'showing') return tt[i];
      return null;
    }
    return tt[this.textId] ?? null;
  }

  selectText(id: number): void {
    this.textId = id;
    const tt = this.video.textTracks;
    if (this.hls) {
      this.hls.subtitleDisplay = false;
      this.hls.subtitleTrack = id;
    } else {
      for (let i = 0; i < tt.length; i++) tt[i].mode = i === id ? 'hidden' : 'disabled';
    }
    for (let i = 0; i < tt.length; i++) if (tt[i].mode === 'showing') tt[i].mode = 'hidden';
    clearInterval(this.subPoll);
    this.emit(null);
    if (id >= 0) this.subPoll = setInterval(() => this.pollSubtitle(), 200);
  }

  setSubtitleDelay(ms: number): void {
    this.delay = ms;
  }

  private emit(text: string | null): void {
    if (text === this.lastSub) return;
    this.lastSub = text;
    this.onSubtitle?.(text);
  }

  private pollSubtitle(): void {
    const track = this.activeTextTrack();
    const cues = track?.cues;
    if (!cues) return this.emit(null);
    const t = this.video.currentTime - this.delay / 1000;
    const lines: string[] = [];
    for (let i = 0; i < cues.length; i++) {
      const c = cues[i] as VTTCue;
      if (c.startTime <= t && t <= c.endTime) lines.push(plainSubtitle(c.text ?? ''));
    }
    this.emit(lines.length ? lines.join('\n') : null);
  }

  stats(): [string, string][] {
    const v = this.video;
    const out: [string, string][] = [['Motor', this.hls ? 'HTML5 · hls.js' : this.ts ? 'HTML5 · mpegts.js' : 'HTML5']];
    if (v.videoWidth) out.push(['Resolução', `${v.videoWidth}x${v.videoHeight}`]);
    const q = v.getVideoPlaybackQuality?.();
    if (q) out.push(['Imagens perdidas', `${q.droppedVideoFrames} / ${q.totalVideoFrames}`]);
    if (this.hls && this.hls.currentLevel >= 0) {
      const l = this.hls.levels[this.hls.currentLevel];
      if (l?.bitrate) out.push(['Débito do vídeo', `${(l.bitrate / 1e6).toFixed(1)} Mbit/s`]);
      if (l?.videoCodec) out.push(['Vídeo', l.videoCodec]);
    }
    if (this.ts) {
      const s = this.ts.statisticsInfo as { speed?: number; decodedFrames?: number; droppedFrames?: number };
      if (s?.speed) out.push(['Ligação', `${((s.speed * 8) / 1000).toFixed(1)} Mbit/s`]);
    }
    const b = v.buffered;
    if (b.length) out.push(['Reserva', `${Math.max(0, b.end(b.length - 1) - v.currentTime).toFixed(1)} s`]);
    return out;
  }

  pause(): void {
    this.video.pause();
  }

  resume(): void {
    const p = this.video.play();
    if (p && typeof p.catch === 'function') p.catch(() => undefined);
  }

  seek(ms: number): void {
    try {
      this.video.currentTime = Math.max(0, ms / 1000);
    } catch {
      // segue
    }
  }

  time(): { position: number; duration: number } {
    const d = this.video.duration;
    return { position: (this.video.currentTime || 0) * 1000, duration: Number.isFinite(d) ? d * 1000 : 0 };
  }

  private audioSeen = false;
  private lastBytes = { a: 0, v: 0 };

  /**
   * O Chromium conta os bytes de áudio e de vídeo descodificados. Se a imagem
   * continua a andar e o áudio, que já tinha tocado, parou, o som perdeu-se.
   */
  audioState(): AudioState {
    const v = this.video as HTMLVideoElement & { webkitAudioDecodedByteCount?: number; webkitVideoDecodedByteCount?: number };
    if (v.webkitAudioDecodedByteCount === undefined || v.webkitVideoDecodedByteCount === undefined) return 'unknown';
    const a = v.webkitAudioDecodedByteCount;
    const vb = v.webkitVideoDecodedByteCount;
    const prev = this.lastBytes;
    this.lastBytes = { a, v: vb };
    if (v.paused || v.readyState < 3 || v.playbackRate === 0) return 'unknown';
    if (a > prev.a) {
      this.audioSeen = true;
      return v.muted || v.volume === 0 ? 'lost' : 'ok';
    }
    return this.audioSeen && vb > prev.v ? 'lost' : 'unknown';
  }

  fixAudio(): void {
    const v = this.video;
    v.muted = false;
    v.volume = 1;
    if (this.hls && this.hls.audioTracks.length) {
      const cur = this.hls.audioTrack;
      this.hls.audioTrack = cur >= 0 ? cur : 0;
    }
  }

  private teardown(): void {
    const t0 = performance.now();
    this.session++;
    this.audioSeen = false;
    this.lastBytes = { a: 0, v: 0 };
    clearInterval(this.subPoll);
    this.textId = -1;
    this.emit(null);
    this.hls?.destroy();
    this.hls = null;
    if (this.ts) {
      try {
        this.ts.pause();
        this.ts.unload();
        this.ts.detachMediaElement();
        this.ts.destroy();
      } catch {
        // já fechado
      }
      this.ts = null;
    }
    this.video.removeAttribute('src');
    try {
      this.video.load();
    } catch {
      // segue
    }
    traceMark('html5.teardown', Math.round(performance.now() - t0));
  }

  stop(): void {
    this.teardown();
  }

  setMuted(muted: boolean): void {
    this.video.muted = muted;
  }

  destroy(): void {
    document.removeEventListener('visibilitychange', this.onVisibility);
    this.teardown();
    this.video.remove();
    this.back.remove();
  }
}
