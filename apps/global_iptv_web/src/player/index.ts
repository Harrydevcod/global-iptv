import type { Engine } from '../core/storage';
import { timed, traceMark } from '../core/trace';
import { loadSubtitleSettings } from '../subtitles/online';
import { preferredTextTrack } from '../subtitles/prefs';
import { AvPlayPlayer, avplayAvailable } from './avplay';
import { cueAt, type Cue } from '../subtitles/parse';
import { Html5Player } from './html5';
import { tr } from '../i18n';
import { FULL, NO_TRACKS, type Aspect, type OpenOptions, type Player, type PlayerEvents, type Rect, type Tracks } from './types';

export type { Player, PlayerEvents, Rect, Aspect, Tracks, Track } from './types';
export { FULL } from './types';

export interface VideoState {
  /** Há vídeo a tocar (ou a abrir). */
  active: boolean;
  rect: Rect;
  underlay: boolean;
  url: string | null;
  engine: string;
  /** Legenda a mostrar agora (null = nada). */
  subtitle: string | null;
  /** Atraso das legendas em ms. */
  subtitleDelay: number;
  aspect: Aspect;
  /** Legenda de ficheiro (pen/disco, telemóvel…) em uso, em vez das do vídeo. */
  external: string | null;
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
  private cues: Cue[] | null = null;
  private cueTimer: ReturnType<typeof setInterval> | undefined;
  private autoTimer: ReturnType<typeof setInterval> | undefined;
  private audioTimer: ReturnType<typeof setInterval> | undefined;
  private lastOpen: { url: string; options?: OpenOptions } | null = null;
  private fixes: number[] = [];
  state: VideoState = { active: false, rect: FULL, underlay: false, url: null, engine: '', subtitle: null, subtitleDelay: 0, aspect: 'fit', external: null };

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

  /** Motor em uso agora (AVPlay/HTML5), para diagnóstico. */
  engineName(): string | null {
    return this.player?.name ?? null;
  }

  private failed = false;
  /** Abertura pendente (cancelada por outra abertura ou por stop()). */
  private openToken = 0;
  private shown = false;

  private ensure(small = false): Player {
    // Automático: o AVPlay não mostra imagem em retângulos pequenos em algumas
    // Samsung (UN43TU700: pré-visualização preta só com som; HTML5 funciona).
    // Pré-visualização usa HTML5; ecrã inteiro usa AVPlay.
    const wantAv = (this.engine === 'avplay' || (this.engine === 'auto' && !small)) && avplayAvailable();
    if (this.player && (this.player.name === 'AVPlay') !== wantAv) {
      const old = this.player;
      timed(`destroy.${old.name}`, () => old.destroy());
      this.player = null;
    }
    if (!this.player) {
      if (!this.host) throw new Error('VideoLayer ainda não montado');
      const useAv = wantAv;
      this.player = useAv ? new AvPlayPlayer(this.host) : new Html5Player(this.host);
      this.player.onSubtitle = (text) => {
        if (!this.cues) this.update({ subtitle: text });
      };
      this.player.setAspect(this.state.aspect);
    }
    return this.player;
  }

  /**
   * Abre [url] em [rect]. Se já estiver a tocar o mesmo endereço, só muda o
   * retângulo e devolve true (o vídeo já está no ecrã).
   */
  play(url: string, rect: Rect, events: PlayerEvents, options?: OpenOptions): boolean {
    // Só aproveita o que já está aberto se não falhou (a pré-visualização pode
    // ter dado erro e o ecrã inteiro ficaria preto sem aviso). Ao passar ao ecrã
    // inteiro o mesmo canal continua no motor em que já está (sem cortar).
    const small = rect.w < FULL.w * 0.9 || rect.h < FULL.h * 0.9;
    // No ecrã inteiro o Automático volta ao AVPlay: o HTML5 (mpegts.js) pesa na
    // TV (comando lento) e não mostra faixas de áudio/legendas do AVPlay.
    const wrongEngine = !small && this.engine === 'auto' && avplayAvailable() && this.player?.name !== 'AVPlay';
    // E o contrário: num retângulo pequeno o AVPlay fica preto (só som) nesta
    // Samsung, por isso a pré-visualização e o mini-leitor reabrem em HTML5.
    const wrongSmall = small && this.engine === 'auto' && avplayAvailable() && this.player?.name === 'AVPlay';
    if (this.player && this.state.url === url && this.state.active && !this.failed && !wrongEngine && !wrongSmall) {
      this.player.setRect(rect);
      this.events = events;
      this.update({ rect });
      return this.shown;
    }
    const p = this.ensure(small);
    p.setRect(rect);
    this.events = events;
    this.failed = false;
    this.shown = false;
    if (this.muted) {
      this.muted = false;
      p.setMuted?.(false);
    }
    // Abre depois de o ecrã novo aparecer: open/close do AVPlay são síncronos e
    // na TV de 2020 levam segundos; feitos dentro da tecla OK, o ecrã ficava
    // parado e o utilizador carregava outra vez (registo da TV, 0.28.0).
    const token = ++this.openToken;
    const doOpen = () => {
      if (token !== this.openToken || this.player !== p) return;
      traceMark('open.start', 0, { engine: p.name, vod: !!options?.vod });
      p.open(url, {
        onFirstFrame: () => {
          this.shown = true;
          traceMark('open.firstFrame', Math.round(performance.now() - t0));
          this.events?.onFirstFrame();
        },
        onBuffering: (b) => this.events?.onBuffering(b),
        onError: (m) => {
          this.failed = true;
          this.events?.onError(m);
        },
        onEnded: () => this.events?.onEnded?.(),
      }, options);
    };
    const t0 = performance.now();
    requestAnimationFrame(() => setTimeout(doOpen, 0));
    this.clearExternal();
    this.autoSubtitles();
    this.lastOpen = { url, options };
    this.watchAudio();
    this.update({ active: true, rect, url, underlay: p.underlay, engine: p.name, subtitle: null, subtitleDelay: 0 });
    return false;
  }

  /** Muda quem recebe os eventos (ex.: a pré-visualização passa ao ecrã inteiro). */
  listen(events: PlayerEvents | null): void {
    this.events = events;
  }

  pause(): void {
    this.userPaused = true;
    this.player?.pause();
  }

  resume(): void {
    this.userPaused = false;
    this.lagBase = null; // quem pausou quis ficar atrás: conta a partir daqui
    this.player?.resume();
  }

  seek(ms: number): void {
    this.player?.seek(ms);
  }

  time(): { position: number; duration: number } {
    return this.player?.time() ?? { position: 0, duration: 0 };
  }

  /**
   * Passa o que está a tocar para um retângulo pequeno (mini-leitor). Se for
   * o AVPlay em Automático, reabre em HTML5 no mesmo ponto (o AVPlay ficaria
   * preto). Devolve false se não havia nada a tocar.
   */
  shrink(rect: Rect): boolean {
    const last = this.lastOpen;
    if (!this.player || !last || !this.state.active) return false;
    if (this.player.name === 'AVPlay' && this.engine === 'auto' && avplayAvailable()) {
      const at = last.options?.vod ? this.time().position : 0;
      const events = this.events ?? { onFirstFrame: () => undefined, onBuffering: () => undefined, onError: () => undefined };
      this.play(last.url, rect, events, { ...last.options, startAt: at > 5000 ? at : undefined });
      return true;
    }
    this.setRect(rect);
    return true;
  }

  setRect(rect: Rect): void {
    this.player?.setRect(rect);
    this.update({ rect });
  }

  tracks(): Tracks {
    return this.player?.tracks() ?? NO_TRACKS;
  }

  selectAudio(id: number): void {
    this.player?.selectAudio(id);
  }

  selectText(id: number): void {
    clearInterval(this.autoTimer);
    this.clearExternal();
    this.player?.selectText(id);
    if (id < 0) this.update({ subtitle: null });
  }

  setSubtitleDelay(ms: number): void {
    if (!this.cues) this.player?.setSubtitleDelay(ms);
    this.update({ subtitleDelay: ms });
  }

  /** Usa uma legenda de ficheiro: desliga as do vídeo e desenha esta pela posição do leitor. */
  setExternal(cues: Cue[], label: string): void {
    clearInterval(this.autoTimer);
    this.player?.selectText(-1);
    this.player?.setSubtitleDelay(0);
    this.cues = cues;
    clearInterval(this.cueTimer);
    this.cueTimer = setInterval(() => {
      if (!this.cues) return;
      const t = this.time().position - this.state.subtitleDelay;
      const text = cueAt(this.cues, t);
      if (text !== this.state.subtitle) this.update({ subtitle: text });
    }, 200);
    this.update({ external: label, subtitle: null });
  }

  /**
   * Liga a legenda do vídeo na 1.ª língua preferida que existir (Definições >
   * Legendas). As faixas só aparecem depois de o vídeo arrancar: procura
   * durante 20 s; escolher outra legenda à mão para esta procura.
   */
  private autoSubtitles(): void {
    clearInterval(this.autoTimer);
    const s = loadSubtitleSettings();
    if (!s.auto || !s.langs.length) return;
    let tries = 0;
    this.autoTimer = setInterval(() => {
      const t = this.tracks();
      if (++tries > 20) return clearInterval(this.autoTimer);
      if (!t.text.length) return;
      clearInterval(this.autoTimer);
      const id = preferredTextTrack(t.text, s.langs);
      if (id >= 0 && id !== t.textId && !this.cues) this.player?.selectText(id);
    }, 1000);
  }

  /**
   * Vigia do som (a cada 3 s). Som perdido 2 vezes seguidas: primeiro volta a
   * escolher a faixa de áudio; se 2 verificações depois continuar sem som,
   * reabre o vídeo (filmes no mesmo sítio). No máximo 3 reaberturas em 2 min,
   * para não ficar em ciclo num canal que não tem mesmo som.
   */
  private muted = false;

  /** Sem som de propósito (destaque a tocar sozinho). false se o motor não deixa. */
  setMuted(muted: boolean): boolean {
    if (!this.player?.setMuted) return false;
    this.muted = muted;
    this.player.setMuted(muted);
    return true;
  }

  private userPaused = false;
  /** Ponto de partida para medir o atraso ao direto: hora real e posição do vídeo. */
  private lagBase: { wall: number; pos: number } | null = null;
  private lagTick = 0;

  /**
   * Atraso ao direto: cada paragem a carregar deixa o canal mais atrás da emissão
   * (o AVPlay e o HLS da TV não aceleram o vídeo). Mede-se o tempo real que passou
   * contra o vídeo que andou; acima de 45 s (20 s em baixa latência) religa no direto.
   */
  private watchLag(p: Player): void {
    const o = this.lastOpen;
    // Só no ecrã inteiro (a pré-visualização pode passar a ecrã inteiro sem reabrir).
    const r = this.state.rect;
    const small = !r || r.w < FULL.w * 0.9 || r.h < FULL.h * 0.9;
    if (!o || o.options?.vod || small || /\/timeshift\//.test(o.url) || this.userPaused || !this.shown) {
      this.lagBase = null;
      return;
    }
    if (++this.lagTick % 2) return; // de 6 em 6 s: cada consulta ao AVPlay custa
    const pos = p.time().position;
    const wall = performance.now();
    if (!pos) return;
    if (!this.lagBase || pos < this.lagBase.pos) {
      this.lagBase = { wall, pos };
      return;
    }
    const lag = wall - this.lagBase.wall - (pos - this.lagBase.pos);
    if (lag > (o.options?.latency === 'low' ? 20000 : 45000)) {
      traceMark('live.behind', Math.round(lag));
      this.lagBase = null;
      this.reopen(tr('O canal ficou atrasado. De volta ao direto…'), true);
    }
  }

  private watchAudio(): void {
    clearInterval(this.audioTimer);
    let lost = 0;
    let fixed = false;
    this.lagBase = null;
    this.userPaused = false;
    this.audioTimer = setInterval(() => {
      const p = this.player;
      if (p && this.state.active && !this.muted) this.watchLag(p);
      // Filmes/episódios: não vigia (cada consulta ao AVPlay é síncrona e, na
      // TV de 2020, atrasava o comando; perder o som é coisa do direto).
      if (!p?.audioState || !this.state.active || this.muted || this.lastOpen?.options?.vod) return;
      const s = p.audioState();
      if (s !== 'lost') {
        if (s === 'ok') {
          if (fixed) this.events?.onNotice?.(tr('Som recuperado.'));
          lost = 0;
          fixed = false;
        }
        return;
      }
      lost++;
      if (lost === 2) {
        p.fixAudio?.();
        fixed = true;
      } else if (lost >= 4) {
        lost = 0;
        fixed = false;
        this.reopen(tr('O som falhou. A religar…'));
      }
    }, 3000);
  }

  /** Volta a abrir o que está a tocar (botão "Recuperar o som" ou vigia). */
  reopen(notice?: string, live = false): boolean {
    const now = Date.now();
    this.fixes = this.fixes.filter((t) => now - t < 120000);
    if (!this.lastOpen || !this.player || this.fixes.length >= 3) return false;
    this.fixes.push(now);
    const t = this.player.time();
    const { url, options } = this.lastOpen;
    const events = this.events;
    if (notice) events?.onNotice?.(notice);
    this.state = { ...this.state, url: null };
    this.failed = false;
    this.shown = false;
    this.player.open(url, {
      onFirstFrame: () => {
        this.shown = true;
        this.events?.onFirstFrame();
      },
      onBuffering: (b) => this.events?.onBuffering(b),
      onError: (m) => {
        this.failed = true;
        this.events?.onError(m);
      },
      onEnded: () => this.events?.onEnded?.(),
      onNotice: (m) => this.events?.onNotice?.(m),
    }, t.duration > 0 && !live ? { ...options, startAt: t.position } : options);
    this.lagBase = null;
    this.update({ url });
    return true;
  }

  /** Recuperar o som à mão: escolher a faixa de novo e, se não chegar, reabrir. */
  recoverAudio(): void {
    this.player?.fixAudio?.();
    this.fixes = [];
    this.reopen();
  }

  /** Falas da legenda de ficheiro em uso (para traduzir). */
  externalCues(): Cue[] | null {
    return this.cues;
  }

  private clearExternal(): void {
    if (!this.cues) return;
    this.cues = null;
    clearInterval(this.cueTimer);
    this.update({ external: null, subtitle: null });
  }

  aspects(): Aspect[] {
    return this.player?.aspects ?? ['fit'];
  }

  setAspect(aspect: Aspect): void {
    const ok = this.aspects().includes(aspect) ? aspect : 'fit';
    this.player?.setAspect(ok);
    this.update({ aspect: ok });
  }

  stats(): [string, string][] {
    return this.player?.stats() ?? [];
  }

  /** Fecha já (sem esperar pelo ecrã): antes de recarregar a app. */
  stopNow(): void {
    this.stop();
    this.openToken++;
    const p = this.player;
    if (p) p.stop();
  }

  stop(): void {
    clearInterval(this.autoTimer);
    clearInterval(this.audioTimer);
    this.lastOpen = null;
    const token = ++this.openToken;
    this.clearExternal();
    this.events = null;
    this.update({ active: false, url: null });
    // Fecha depois de o ecrã seguinte aparecer: stop/close do AVPlay levam ~5 s
    // na TV de 2020 (registo 0.28.0: Return preso 5 s). Se entretanto abrir
    // outro vídeo, o próprio open fecha o anterior e isto não faz nada.
    const p = this.player;
    if (!p) return;
    requestAnimationFrame(() =>
      setTimeout(() => {
        if (token === this.openToken && this.player === p) timed(`stop.${p.name}`, () => p.stop());
      }, 0),
    );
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
