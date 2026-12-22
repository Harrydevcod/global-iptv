// Favoritos, recentes e último canal, por conta (como lib/core/channel_library.dart).
import type { Channel, VodItem } from './xtream';

export type ChannelRef = Pick<Channel, 'id' | 'name' | 'logo' | 'num' | 'categoryId' | 'epgId' | 'url'>;

interface Data {
  favorites: ChannelRef[];
  recents: ChannelRef[];
  /** "A minha lista": filmes e séries guardados, mais recentes primeiro. */
  myList: VodItem[];
}

const MAX_RECENTS = 30;
const prefix = 'giptv.library.';

export function libraryKey(account: string): string {
  let h = 2166136261;
  for (let i = 0; i < account.length; i++) h = Math.imul(h ^ account.charCodeAt(i), 16777619);
  return prefix + (h >>> 0).toString(16);
}

const ref = (c: ChannelRef): ChannelRef => ({ id: c.id, name: c.name, logo: c.logo, num: c.num, categoryId: c.categoryId, epgId: c.epgId, ...(c.url ? { url: c.url } : {}) });

export class ChannelLibrary {
  private data: Data;
  private listeners = new Set<() => void>();

  constructor(private readonly account: string, private readonly storage: Pick<Storage, 'getItem' | 'setItem'> = localStorage) {
    let d: Partial<Data> = {};
    try {
      d = JSON.parse(storage.getItem(libraryKey(account)) ?? '{}');
    } catch {
      d = {};
    }
    this.data = {
      favorites: Array.isArray(d.favorites) ? d.favorites : [],
      recents: Array.isArray(d.recents) ? d.recents : [],
      myList: Array.isArray(d.myList) ? d.myList : [],
    };
  }

  get favorites(): ChannelRef[] {
    return this.data.favorites;
  }

  get recents(): ChannelRef[] {
    return this.data.recents;
  }

  isFavorite(id: string): boolean {
    return this.data.favorites.some((c) => c.id === id);
  }

  toggleFavorite(c: ChannelRef): boolean {
    const on = !this.isFavorite(c.id);
    this.data.favorites = on ? [...this.data.favorites, ref(c)] : this.data.favorites.filter((f) => f.id !== c.id);
    this.save();
    return on;
  }

  get myList(): VodItem[] {
    return this.data.myList;
  }

  inMyList(item: Pick<VodItem, 'id' | 'kind'>): boolean {
    return this.data.myList.some((i) => i.id === item.id && i.kind === item.kind);
  }

  /** Junta ou tira da "A minha lista"; devolve true se ficou na lista. */
  toggleMyList(item: VodItem): boolean {
    const on = !this.inMyList(item);
    const { plot: _p, episode: _e, replay: _r, ...keep } = item;
    this.data.myList = on ? [keep, ...this.data.myList] : this.data.myList.filter((i) => !(i.id === item.id && i.kind === item.kind));
    this.save();
    return on;
  }

  /** Canal visto: passa para o início dos recentes. */
  watched(c: ChannelRef, privateMode = false): void {
    if (privateMode) return;
    this.data.recents = [ref(c), ...this.data.recents.filter((r) => r.id !== c.id)].slice(0, MAX_RECENTS);
    this.save();
  }

  removeRecent(id: string): void {
    this.data.recents = this.data.recents.filter((r) => r.id !== id);
    this.save();
  }

  clearRecents(): void {
    this.data.recents = [];
    this.save();
  }

  subscribe(fn: () => void): () => void {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  private save(): void {
    try {
      this.storage.setItem(libraryKey(this.account), JSON.stringify(this.data));
    } catch {
      // armazenamento cheio: fica só em memória
    }
    this.listeners.forEach((fn) => fn());
  }
}
