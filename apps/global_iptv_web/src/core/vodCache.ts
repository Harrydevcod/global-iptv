// Catálogos de filmes/séries e detalhes em memória enquanto a app está aberta.
import type { Category, VodInfo, VodItem, VodKind, XtreamClient } from './xtream';

export interface VodData {
  categories: Category[];
  items: VodItem[];
  at: Date;
}

const data = new Map<string, VodData>();
const running = new Map<string, Promise<VodData>>();
const infos = new Map<string, Promise<VodInfo>>();

export function peekVod(client: XtreamClient, kind: VodKind): VodData | undefined {
  return data.get(client.accountKey + kind);
}

export function loadVod(client: XtreamClient, kind: VodKind, force = false): Promise<VodData> {
  const key = client.accountKey + kind;
  const hit = data.get(key);
  if (hit && !force) return Promise.resolve(hit);
  const r = running.get(key);
  if (r) return r;
  const p = Promise.all([client.vodCategories(kind), client.vodItems(kind)])
    .then(([categories, items]) => {
      const d = { categories, items, at: new Date() };
      data.set(key, d);
      return d;
    })
    .finally(() => running.delete(key));
  running.set(key, p);
  return p;
}

export function loadInfo(client: XtreamClient, item: Pick<VodItem, 'kind' | 'id'>): Promise<VodInfo> {
  const key = `${client.accountKey}|${item.kind}:${item.id}`;
  let p = infos.get(key);
  if (!p) {
    p = client.vodInfo(item);
    p.catch(() => infos.delete(key));
    infos.set(key, p);
  }
  return p;
}
