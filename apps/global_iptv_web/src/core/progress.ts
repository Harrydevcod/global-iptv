// "Continuar a ver" de filmes e episódios, por conta (como lib/core/watch_progress.dart).
import { openText, sealText } from './secretStore';
import type { VodItem } from './xtream';

export interface ProgressEntry {
  /** Item visto (filme ou episódio). */
  item: VodItem;
  /** Série a que o episódio pertence. */
  series?: VodItem;
  position: number;
  duration: number;
  at: number;
}

const MAX = 60;

export function progressKey(account: string): string {
  let h = 2166136261;
  for (let i = 0; i < account.length; i++) h = Math.imul(h ^ account.charCodeAt(i), 16777619);
  return 'giptv.progress.' + (h >>> 0).toString(16);
}

// Episódios e séries partilham o tipo "series" mas têm números próprios.
const id = (i: Pick<VodItem, 'kind' | 'id'>, episode: boolean) => `${episode ? 'ep' : i.kind}:${i.id}`;
const entryId = (e: ProgressEntry) => id(e.item, !!e.series);

export class WatchProgress {
  private list: ProgressEntry[];
  private listeners = new Set<() => void>();

  constructor(private readonly account: string, private readonly storage: Pick<Storage, 'getItem' | 'setItem'> = localStorage) {
    try {
      const raw = storage.getItem(progressKey(account));
      const v = raw ? JSON.parse(openText(raw) ?? '[]') : [];
      this.list = Array.isArray(v) ? v : [];
      if (raw && raw.startsWith('[')) this.storage.setItem(progressKey(account), sealText(JSON.stringify(this.list)));
    } catch {
      this.list = [];
    }
  }

  /** Mais recentes primeiro. */
  get entries(): ProgressEntry[] {
    return this.list;
  }

  /** Onde retomar (ms) ou 0. Quase no fim conta como visto. */
  resumeAt(item: Pick<VodItem, 'kind' | 'id'>, episode = false): number {
    const e = this.list.find((x) => entryId(x) === id(item, episode));
    if (!e || !e.duration || e.position / e.duration > 0.95 || e.position < 30000) return 0;
    return e.position;
  }

  /** Fração vista (0–1) de um filme, ou do último episódio de uma série. */
  fraction(item: Pick<VodItem, 'kind' | 'id'>): number {
    const e =
      item.kind === 'series'
        ? this.list.find((x) => x.series?.id === item.id)
        : this.list.find((x) => entryId(x) === id(item, false));
    return e && e.duration ? Math.min(1, e.position / e.duration) : 0;
  }

  /** Fração vista de um episódio. */
  episodeFraction(ep: Pick<VodItem, 'kind' | 'id'>): number {
    const e = this.list.find((x) => entryId(x) === id(ep, true));
    return e && e.duration ? Math.min(1, e.position / e.duration) : 0;
  }

  /** Último episódio visto desta série. */
  lastEpisode(seriesId: string): ProgressEntry | undefined {
    return this.list.find((x) => x.series?.id === seriesId);
  }

  record(item: VodItem, position: number, duration: number, series?: VodItem, privateMode = false): void {
    if (privateMode || !duration || position < 5000) return;
    const e: ProgressEntry = { item, series, position: Math.round(position), duration: Math.round(duration), at: Date.now() };
    this.list = [e, ...this.list.filter((x) => entryId(x) !== entryId(e))].slice(0, MAX);
    this.save();
  }

  forget(item: Pick<VodItem, 'kind' | 'id'>, episode = false): void {
    this.list = this.list.filter((x) => entryId(x) !== id(item, episode));
    this.save();
  }

  clear(): void {
    this.list = [];
    this.save();
  }

  subscribe(fn: () => void): () => void {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  private save(): void {
    try {
      this.storage.setItem(progressKey(this.account), sealText(JSON.stringify(this.list)));
    } catch {
      // cheio
    }
    this.listeners.forEach((fn) => fn());
  }
}
