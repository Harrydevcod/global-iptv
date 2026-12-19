// Canais e categorias em direto, em memória enquanto a app está aberta.
import type { Category, Channel, XtreamClient } from './xtream';

export interface LiveData {
  categories: Category[];
  channels: Channel[];
  at: Date;
}

const data = new Map<string, LiveData>();
const running = new Map<string, Promise<LiveData>>();

export const peekLive = (client: XtreamClient): LiveData | undefined => data.get(client.accountKey);

export function loadLive(client: XtreamClient, force = false): Promise<LiveData> {
  const key = client.accountKey;
  const hit = data.get(key);
  if (hit && !force) return Promise.resolve(hit);
  const r = running.get(key);
  if (r) return r;
  const p = Promise.all([client.liveCategories(), client.liveStreams()])
    .then(([categories, channels]) => {
      const d = { categories, channels, at: new Date() };
      data.set(key, d);
      return d;
    })
    .finally(() => running.delete(key));
  running.set(key, p);
  return p;
}
