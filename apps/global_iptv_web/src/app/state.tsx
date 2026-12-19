import { createContext, useContext, useEffect, useState } from 'react';
import type { ChannelLibrary } from '../core/library';
import type { Settings } from '../core/storage';
import type { WatchProgress } from '../core/progress';
import type { Channel, VodItem, XtreamAccount, XtreamClient } from '../core/xtream';

export type Route =
  | { name: 'home' }
  | { name: 'login' }
  | { name: 'catalog'; tab: 0 | 1 | 2; search?: boolean }
  | { name: 'player'; channels: Channel[]; index: number }
  | { name: 'settings' }
  | { name: 'details'; item: VodItem }
  | { name: 'episodes'; series: VodItem }
  | { name: 'vod'; queue: VodItem[]; index: number; series?: VodItem };

export interface AppState {
  account: XtreamAccount | null;
  client: XtreamClient | null;
  library: ChannelLibrary | null;
  progress: WatchProgress | null;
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
