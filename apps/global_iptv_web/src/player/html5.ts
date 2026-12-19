import Hls from 'hls.js';
import mpegts from 'mpegts.js';
import type { OpenOptions, Player, PlayerEvents, Rect } from './types';
import { tr } from '../i18n';

// Leitor HTML5: HLS nativo ou hls.js; MPEG-TS com mpegts.js (MSE).
// Usado na LG, no PC e na Samsung quando se escolhe "HTML5" nas opções.
export class Html5Player implements Player {
  readonly name = 'HTML5';
  readonly underlay = false;
  private video: HTMLVideoElement;
  private hls: Hls | null = null;
  private ts: mpegts.Player | null = null;
  private session = 0;

  constructor(host: HTMLElement) {
    this.video = document.createElement('video');
    this.video.style.cssText = 'position:absolute;left:0;top:0;width:1280px;height:720px;background:#000';
    this.video.autoplay = true;
    this.video.setAttribute('playsinline', '');
    host.appendChild(this.video);
  }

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

    if (isFile) {
      v.src = url;
    } else if (isHls && v.canPlayType('application/vnd.apple.mpegurl')) {
      v.src = url;
    } else if (isHls && Hls.isSupported()) {
      const hls = new Hls({ lowLatencyMode: false, maxBufferLength: 10 });
      hls.on(Hls.Events.ERROR, (_e, d) => d.fatal && fail(tr('O canal não abriu ({0}).', `HLS: ${d.details}`)));
      hls.loadSource(url);
      hls.attachMedia(v);
      this.hls = hls;
    } else if (!isHls && mpegts.isSupported()) {
      const p = mpegts.createPlayer(
        { type: 'mpegts', isLive: true, url },
        { enableWorker: false, lazyLoad: false, liveBufferLatencyChasing: true, liveBufferLatencyMaxLatency: 6, liveBufferLatencyMinRemain: 1 },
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

  setRect(r: Rect): void {
    const st = this.video.style;
    st.left = `${r.x}px`;
    st.top = `${r.y}px`;
    st.width = `${r.w}px`;
    st.height = `${r.h}px`;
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

  private teardown(): void {
    this.session++;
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
  }

  stop(): void {
    this.teardown();
  }

  destroy(): void {
    this.teardown();
    this.video.remove();
  }
}
