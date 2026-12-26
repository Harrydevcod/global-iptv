// Canais e categorias em direto, em memória enquanto a app está aberta.
import { mapUrls, redact, restore } from './accountStore';
import { FRESH_MS, readMigrating, writeList } from './catalogStore';
import type { Category, Channel, XtreamClient } from './xtream';

export interface LiveData {
  categories: Category[];
  channels: Channel[];
  at: Date;
}

const data = new Map<string, LiveData>();
const running = new Map<string, Promise<LiveData>>();

/** Na memória fica só a conta em uso. */
function keepAccount(client: XtreamClient): void {
  for (const k of [...data.keys()]) if (k !== client.accountKey) data.delete(k);
}

export const peekLive = (client: XtreamClient): LiveData | undefined => data.get(client.accountKey);

function fetchLive(client: XtreamClient): Promise<LiveData> {
  const key = client.accountKey;
  const r = running.get(key);
  if (r) return r;
  const p = Promise.all([client.liveCategories(), client.liveStreams()])
    .then(([categories, channels]) => {
      const d = { categories, channels, at: new Date() };
      // Na TV fica sem credenciais nos endereços (listas M3U) e com nome opaco.
      const sec = client.secrets;
      void writeList(`${client.storeId}|live`, { ...d, channels: mapUrls(channels, (u) => redact(u, sec)) });
      keepAccount(client);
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
    const sec = client.secrets;
    const stored = await readMigrating<LiveData>(`${client.storeId}|live`, `${key}|live`, (v) => ({ ...v, channels: mapUrls(v.channels ?? [], (u) => redact(u, sec)) }));
    const saved = stored && Array.isArray(stored.channels) ? { ...stored, channels: mapUrls(stored.channels, (u) => restore(u, sec)) } : stored;
    if (saved && Array.isArray(saved.channels) && saved.channels.length) {
      keepAccount(client);
      data.set(key, saved);
      if (Date.now() - new Date(saved.at).getTime() > FRESH_MS) fetchLive(client).catch(() => undefined);
      return saved;
    }
  }
  return fetchLive(client);
}
