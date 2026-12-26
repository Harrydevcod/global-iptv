import { createContext, useContext, useEffect, useState } from 'react';
import type { ChannelLibrary } from '../core/library';
import type { Settings } from '../core/storage';
import type { WatchProgress } from '../core/progress';
import type { ParentalControl } from '../core/parental';
import type { Profile, ProfileStore } from '../core/profiles';
import type { Category, Channel, VodItem, XtreamAccount, XtreamClient } from '../core/xtream';

import type { Listened } from '../audio/listening';
export type Route =
  | { name: 'home' }
  | { name: 'login'; fresh?: boolean }
  | { name: 'accounts' }
  | { name: 'sourceTest' }
  | { name: 'catalog'; tab: 0 | 1 | 2; search?: boolean }
  | { name: 'player'; channels: Channel[]; index: number }
  | { name: 'settings' }
  | { name: 'search' }
  | { name: 'profiles' }
  | { name: 'groups' }
  | { name: 'radio'; play?: Listened }
  | { name: 'podcasts'; resume?: Listened }
  | { name: 'guide'; channels: Channel[]; index: number }
  | { name: 'details'; item: VodItem }
  | { name: 'episodes'; series: VodItem }
  | { name: 'vod'; queue: VodItem[]; index: number; series?: VodItem };

export interface AppState {
  account: XtreamAccount | null;
  client: XtreamClient | null;
  library: ChannelLibrary | null;
  progress: WatchProgress | null;
  parental: ParentalControl;
  profiles: ProfileStore;
  profile: Profile;
  /** Categoria à vista (PIN parental e perfil Crianças). */
  allowCategory(cat: Category): boolean;
  settings: Settings;
  privateMode: boolean;
  route: Route;
  push(r: Route): void;
  replace(r: Route): void;
  back(): void;
  setSettings(s: Settings): void;
  setPrivateMode(on: boolean): void;
  login(account: XtreamAccount, client: XtreamClient): void;
  logout(): void;
  toast(text: string): void;
}

export const AppContext = createContext<AppState>(null as unknown as AppState);
export const useApp = (): AppState => useContext(AppContext);

/** Re-desenha quando a biblioteca (favoritos/recentes) muda. */
export function useLibraryVersion(): number {
  const { library } = useApp();
  const [v, setV] = useState(0);
  useEffect(() => library?.subscribe(() => setV((x) => x + 1)), [library]);
  return v;
}

/** Re-desenha quando o "continuar a ver" muda. */
export function useProgressVersion(): number {
  const { progress } = useApp();
  const [v, setV] = useState(0);
  useEffect(() => progress?.subscribe(() => setV((x) => x + 1)), [progress]);
  return v;
}

/** Só os itens de categorias permitidas (PIN e perfil Crianças). */
export function filterAllowed<T extends { categoryId: string }>(
  app: Pick<AppState, 'allowCategory' | 'profile'>,
  items: T[],
  categories: Category[] | undefined,
): { items: T[]; categories: Category[]; hidden: number } {
  const cats = categories ?? [];
  const ok = cats.filter((c) => app.allowCategory(c));
  if (ok.length === cats.length) return { items, categories: cats, hidden: 0 };
  const ids = new Set(ok.map((c) => c.id));
  const known = new Set(cats.map((c) => c.id));
  return {
    items: items.filter((i) => ids.has(i.categoryId) || (!known.has(i.categoryId) && !app.profile.kids)),
    categories: ok,
    hidden: cats.length - ok.length,
  };
}

export function useAllowed<T extends { categoryId: string }>(items: T[], categories: Category[] | undefined): { items: T[]; categories: Category[]; hidden: number } {
  return filterAllowed(useApp(), items, categories);
}
