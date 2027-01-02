import { describe, expect, it } from 'vitest';
import { parseStation, searchStations, toggleFavorite } from './radio';
import { parseResult, recordProgress, searchPodcasts } from './podcasts';

const json = (body: unknown, ok = true) => (async () => ({ ok, status: ok ? 200 : 500, json: async () => body })) as unknown as typeof fetch;

describe('rádio', () => {
  it('aceita só endereços http(s) sem credenciais', () => {
    expect(parseStation({ stationuuid: '1', name: 'RCV', url_resolved: 'https://r.cv/live' })?.url).toBe('https://r.cv/live');
    expect(parseStation({ stationuuid: '1', name: 'X', url: 'http://u:p@r.cv/live' })).toBeNull();
    expect(parseStation({ stationuuid: '1', name: 'X', url: 'rtsp://r.cv' })).toBeNull();
    expect(parseStation({ stationuuid: '1', name: 'X', url: 'http://r.cv', favicon: 'javascript:1' })?.image).toBe('');
  });

  it('tira repetidas pelo nome', async () => {
    const r = await searchStations({ country: 'CV' }, json([
      { stationuuid: '1', name: 'RCV', url: 'http://a' },
      { stationuuid: '2', name: 'rcv', url: 'http://b' },
      { stationuuid: '3', name: 'Praia FM', url: 'http://c' },
    ]));
    expect(r.map((s) => s.name)).toEqual(['RCV', 'Praia FM']);
  });

  it('favoritos ligam e desligam', () => {
    const s = parseStation({ stationuuid: '1', name: 'RCV', url: 'http://a' })!;
    let p = toggleFavorite({ favorites: [], country: 'CV' }, s);
    expect(p.favorites).toHaveLength(1);
    p = toggleFavorite(p, s);
    expect(p.favorites).toHaveLength(0);
  });
});

describe('podcasts', () => {
  it('lê resultados do catálogo', () => {
    expect(parseResult({ kind: 'podcast', collectionName: 'A', feedUrl: 'https://f/rss', artistName: 'B' })?.author).toBe('B');
    expect(parseResult({ kind: 'song', collectionName: 'A', feedUrl: 'https://f/rss' })).toBeNull();
  });

  it('sem resultados no país, procura em Portugal', async () => {
    const asked: string[] = [];
    const f = (async (u: string) => {
      asked.push(new URL(u).searchParams.get('country')!);
      const results = u.includes('country=PT') ? [{ kind: 'podcast', collectionName: 'P', feedUrl: 'https://f' }] : [];
      return { ok: true, status: 200, json: async () => ({ results }) };
    }) as unknown as typeof fetch;
    const r = await searchPodcasts('noticias', 'CV', f);
    expect(asked).toEqual(['CV', 'PT']);
    expect(r).toHaveLength(1);
  });

  it('guarda a posição só a meio do episódio', () => {
    const p = { subs: [], progress: {} as Record<string, number> };
    recordProgress(p, 'e1', 300, 1800, false);
    expect(p.progress.e1).toBe(300);
    recordProgress(p, 'e1', 1790, 1800, false);
    expect(p.progress.e1).toBeUndefined();
    recordProgress(p, 'e2', 5, 1800, false);
    expect(p.progress.e2).toBeUndefined();
  });
});
