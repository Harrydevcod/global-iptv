import Hls from 'hls.js';
import { video } from '../player';

// Leitor de áudio da rádio e dos podcasts (como lib/core/audio_session.dart).
// Usa um <audio> próprio: o vídeo é parado antes de tocar, para a TV não ter
// dois descodificadores ao mesmo tempo.

export interface AudioItem {
  url: string;
  title: string;
  subtitle?: string;
  image?: string;
  live?: boolean;
  /** Começar aqui (segundos), para retomar episódios. */
  startAt?: number;
  /** Posição a cada ~5 s e no fim (done). */
  onProgress?: (position: number, duration: number, done: boolean) => void;
}

export interface AudioState {
  item: AudioItem | null;
  playing: boolean;
  loading: boolean;
  error: boolean;
  position: number;
  duration: number;
}

type Listener = (s: AudioState) => void;

class AudioController {
  private el: HTMLAudioElement | null = null;
  private hls: Hls | null = null;
  private listeners = new Set<Listener>();
  private lastSaved = 0;
  state: AudioState = { item: null, playing: false, loading: false, error: false, position: 0, duration: 0 };

  subscribe(fn: Listener): () => void {
    this.listeners.add(fn);
    fn(this.state);
    return () => this.listeners.delete(fn);
  }

  private set(patch: Partial<AudioState>): void {
    this.state = { ...this.state, ...patch };
    this.listeners.forEach((l) => l(this.state));
  }

  private element(): HTMLAudioElement {
    if (this.el) return this.el;
    const el = document.createElement('audio');
    el.preload = 'auto';
    el.addEventListener('playing', () => this.set({ playing: true, loading: false, error: false }));
    el.addEventListener('pause', () => this.set({ playing: false }));
    el.addEventListener('waiting', () => this.set({ loading: true }));
    el.addEventListener('error', () => this.state.item && this.set({ error: true, loading: false, playing: false }));
    el.addEventListener('loadedmetadata', () => {
      const item = this.state.item;
      if (item?.startAt && !item.live && isFinite(el.duration) && item.startAt < el.duration - 5) el.currentTime = item.startAt;
    });
    el.addEventListener('timeupdate', () => {
      const duration = isFinite(el.duration) ? el.duration : 0;
      this.set({ position: el.currentTime, duration });
      const item = this.state.item;
      if (item?.onProgress && !item.live && Math.abs(el.currentTime - this.lastSaved) >= 5) {
        this.lastSaved = el.currentTime;
        item.onProgress(el.currentTime, duration, false);
      }
    });
    el.addEventListener('ended', () => {
      const item = this.state.item;
      item?.onProgress?.(0, 0, true);
      this.set({ playing: false });
    });
    document.body.appendChild(el);
    this.el = el;
    return el;
  }

  play(item: AudioItem): void {
    video.stopNow();
    this.detach();
    const el = this.element();
    this.lastSaved = item.startAt ?? 0;
    this.set({ item, playing: false, loading: true, error: false, position: item.startAt ?? 0, duration: 0 });
    if (/\.m3u8(\?|$)/i.test(item.url) && Hls.isSupported()) {
      const hls = new Hls({ backBufferLength: 10 });
      hls.on(Hls.Events.ERROR, (_e, d) => d.fatal && this.set({ error: true, loading: false }));
      hls.loadSource(item.url);
      hls.attachMedia(el);
      this.hls = hls;
    } else {
      el.src = item.url;
    }
    void el.play().catch(() => undefined);
  }

  toggle(): void {
    const el = this.el;
    if (!el || !this.state.item) return;
    if (el.paused) void el.play().catch(() => undefined);
    else el.pause();
  }

  seekBy(seconds: number): void {
    const el = this.el;
    if (!el || this.state.item?.live || !isFinite(el.duration)) return;
    el.currentTime = Math.max(0, Math.min(el.duration - 1, el.currentTime + seconds));
  }

  private detach(): void {
    const el = this.el;
    const item = this.state.item;
    if (el && item?.onProgress && !item.live && el.currentTime > 0) item.onProgress(el.currentTime, isFinite(el.duration) ? el.duration : 0, false);
    this.hls?.destroy();
    this.hls = null;
    if (el) {
      el.pause();
      el.removeAttribute('src');
      el.load();
    }
  }

  stop(): void {
    this.detach();
    this.set({ item: null, playing: false, loading: false, error: false, position: 0, duration: 0 });
  }
}

export const audio = new AudioController();
