// Canais e categorias em direto, em memória enquanto a app está aberta.
import { FRESH_MS, readList, writeList } from './catalogStore';
import type { Category, Channel, XtreamClient } from './xtream';

export interface LiveData {
  categories: Category[];
  channels: Channel[];
  at: Date;
}

const data = new Map<string, LiveData>();
const running = new Map<string, Promise<LiveData>>();

export const peekLive = (client: XtreamClient): LiveData | undefined => data.get(client.accountKey);

function fetchLive(client: XtreamClient): Promise<LiveData> {
  const key = client.accountKey;
  const r = running.get(key);
  if (r) return r;
  const p = Promise.all([client.liveCategories(), client.liveStreams()])
    .then(([categories, channels]) => {
      const d = { categories, channels, at: new Date() };
      void writeList(`${key}|live`, d);
      data.set(key, d);
      return d;
    })
    .finally(() => running.delete(key));
  running.set(key, p);
  return p;
}

/** Canais: da memória, senão da cópia na TV (atualiza em 2.º plano), senão do servidor. */
export async function loadLive(client: XtreamClient, force = false): Promise<LiveData> {
  const key = client.accountKey;
  const hit = data.get(key);
  if (hit && !force) return hit;
  if (!force) {
    const saved = await readList<LiveData>(`${key}|live`);
    if (saved && Array.isArray(saved.channels) && saved.channels.length) {
      data.set(key, saved);
      if (Date.now() - new Date(saved.at).getTime() > FRESH_MS) fetchLive(client).catch(() => undefined);
      return saved;
    }
  }
  return fetchLive(client);
}
