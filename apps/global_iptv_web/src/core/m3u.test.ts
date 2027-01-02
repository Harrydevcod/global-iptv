import { describe, expect, it } from 'vitest';
import { parseM3u } from './m3u';

const text = `#EXTM3U
#EXTINF:-1 tvg-id="rtp1.pt" tvg-logo="http://x/rtp1.png" group-title="Portugal",RTP 1
http://srv/live/1.ts
#EXTINF:-1 group-title="Portugal",SIC
http://srv/live/2.m3u8
#EXTINF:-1 tvg-logo="http://x/f.jpg" group-title="Filmes PT",Vento Leste (2019)
http://srv/movie/u/p/77.mp4
#EXTINF:-1 group-title="Séries",Morabeza S01E02
http://srv/series/u/p/90.mkv
#EXTINF:-1 group-title="Séries",Morabeza S01 E01
http://srv/series/u/p/89.mkv
#EXTINF:-1 group-title="Séries",Morabeza S02E01
http://srv/series/u/p/91.mkv
`;

describe('listas M3U', () => {
  const p = parseM3u(text);
  it('separa canais, filmes e séries', () => {
    expect(p.live.map((c) => c.name)).toEqual(['RTP 1', 'SIC']);
    expect(p.live[0]).toMatchObject({ logo: 'http://x/rtp1.png', epgId: 'rtp1.pt', url: 'http://srv/live/1.ts' });
    expect(p.movies).toHaveLength(1);
    expect(p.movies[0]).toMatchObject({ name: 'Vento Leste (2019)', year: 2019, url: 'http://srv/movie/u/p/77.mp4' });
    expect(p.series.map((s) => s.name)).toEqual(['Morabeza']);
  });
  it('junta episódios por temporada e ordena', () => {
    const seasons = p.episodes.get(p.series[0].id)!;
    expect([...seasons.keys()]).toEqual(['1', '2']);
    expect(seasons.get('1')!.map((e) => e.episode)).toEqual([1, 2]);
  });
  it('grupos viram categorias com ids', () => {
    expect(p.liveCats).toEqual([{ id: '1', name: 'Portugal' }]);
    expect(p.live.every((c) => /^\d+$/.test(c.id))).toBe(true);
  });
});
