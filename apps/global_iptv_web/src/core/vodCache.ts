// Catálogos de filmes/séries e detalhes em memória enquanto a app está aberta.
import { mapUrls, redact, restore } from './accountStore';
import { FRESH_MS, readMigrating, writeList } from './catalogStore';
import type { Category, VodInfo, VodItem, VodKind, XtreamClient } from './xtream';

export interface VodData {
  categories: Category[];
  items: VodItem[];
  at: Date;
}

const data = new Map<string, VodData>();
const running = new Map<string, Promise<VodData>>();
const infos = new Map<string, Promise<VodInfo>>();
const MAX_INFOS = 150;

/** Na memória fica só a conta em uso: catálogos de outras contas saem (a TV tem pouca memória). */
function keepAccount(client: XtreamClient): void {
  const a = client.accountKey;
  for (const k of [...data.keys()]) if (k !== a + 'movie' && k !== a + 'series') data.delete(k);
}

export function peekVod(client: XtreamClient, kind: VodKind): VodData | undefined {
  return data.get(client.accountKey + kind);
}

function fetchVod(client: XtreamClient, kind: VodKind): Promise<VodData> {
  const key = client.accountKey + kind;
  const r = running.get(key);
  if (r) return r;
  const p = Promise.all([client.vodCategories(kind), client.vodItems(kind)])
    .then(([categories, items]) => {
      const d = { categories, items, at: new Date() };
      const sec = client.secrets;
      void writeList(client.storeId + kind, { ...d, items: mapUrls(items, (u) => redact(u, sec)) });
      keepAccount(client);
      data.set(key, d);
      return d;
    })
    .finally(() => running.delete(key));
  running.set(key, p);
  return p;
}

/**
 * Catálogo de filmes/séries: da memória, senão da cópia guardada na TV (abre
 * já e, se tiver mais de 30 min, atualiza em segundo plano), senão do servidor.
 */
export async function loadVod(client: XtreamClient, kind: VodKind, force = false): Promise<VodData> {
  const key = client.accountKey + kind;
  const hit = data.get(key);
  if (hit && !force) return hit;
  if (!force) {
    const sec = client.secrets;
    const stored = await readMigrating<VodData>(client.storeId + kind, key, (v) => ({ ...v, items: mapUrls(v.items ?? [], (u) => redact(u, sec)) }));
    const saved = stored && Array.isArray(stored.items) ? { ...stored, items: mapUrls(stored.items, (u) => restore(u, sec)) } : stored;
    if (saved && Array.isArray(saved.items) && saved.items.length) {
      keepAccount(client);
      data.set(key, saved);
      if (Date.now() - new Date(saved.at).getTime() > FRESH_MS) fetchVod(client, kind).catch(() => undefined);
      return saved;
    }
  }
  return fetchVod(client, kind);
}

export function loadInfo(client: XtreamClient, item: Pick<VodItem, 'kind' | 'id'>): Promise<VodInfo> {
  const key = `${client.accountKey}|${item.kind}:${item.id}`;
  let p = infos.get(key);
  if (!p) {
    p = client.vodInfo(item);
    p.catch(() => infos.delete(key));
    infos.set(key, p);
    // Detalhes vistos: só os últimos 150 (antes cresciam sem limite).
    while (infos.size > MAX_INFOS) infos.delete(infos.keys().next().value as string);
  }
  return p;
}
