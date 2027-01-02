import { describe, expect, it } from 'vitest';
import { pickFeatured } from './featured';
import { WatchProgress } from './progress';
import { parseEpisodes, parseVodInfo, releaseYearOf, XtreamClient, type VodItem } from './xtream';

const mem = () => {
  const m = new Map<string, string>();
  return { getItem: (k: string) => m.get(k) ?? null, setItem: (k: string, v: string) => void m.set(k, v) };
};

const movie = (id: string, extra: Partial<VodItem> = {}): VodItem => ({
  id, name: 'Filme ' + id, kind: 'movie', ext: 'mp4', categoryId: '1', cover: 'http://x/c.jpg', rating: '7', added: 0, year: 0, ...extra,
});

describe('filmes e séries', () => {
  it('lê o ano dos campos ou do nome', () => {
    expect(releaseYearOf({ releaseDate: '2019-03-01' }, 'X')).toBe(2019);
    expect(releaseYearOf({}, 'Mar Alto (2012)')).toBe(2012);
    expect(releaseYearOf({}, 'Sem ano')).toBe(0);
  });

  it('lê detalhes com duração em segundos e primeira imagem', () => {
    const i = parseVodInfo({ info: { plot: 'P', duration_secs: 5880, backdrop_path: ['', 'https://img/b.jpg'], releasedate: '2021-05-01', cast: ['A', 'B'] } });
    expect(i.duration).toBe('1 h 38 min');
    expect(i.backdrop).toBe('https://img/b.jpg');
    expect(i.year).toBe('2021');
    expect(i.cast).toBe('A, B');
    expect(parseVodInfo(null).plot).toBe('');
  });

  it('lê episódios por temporada e ignora os inválidos', () => {
    const g = parseEpisodes({ episodes: { 1: [{ id: '10', title: 'E1', episode_num: 1, container_extension: 'mkv' }, { id: 'x', title: 'mau' }] } });
    expect(g.get('1')).toHaveLength(1);
    expect(g.get('1')![0].ext).toBe('mkv');
    expect(() => parseEpisodes({})).toThrow();
  });

  it('monta o endereço do filme e recusa formatos estranhos', () => {
    const c = new XtreamClient({ server: 'http://s:8080', username: 'u', password: 'p' });
    expect(c.vodUrl(movie('5'))).toBe('http://s:8080/movie/u/p/5.mp4');
    expect(c.vodUrl({ id: '9', kind: 'series', ext: 'mkv' })).toBe('http://s:8080/series/u/p/9.mkv');
    expect(() => c.vodUrl(movie('5', { ext: '../x' }))).toThrow();
  });

  it('destaques: com capa, categorias diferentes, sem notas fracas', () => {
    const items = [movie('1', { categoryId: 'a', rating: '9' }), movie('2', { categoryId: 'a', rating: '8' }), movie('3', { categoryId: 'b', rating: '3' }), movie('4', { categoryId: 'c', cover: '' })];
    const out = pickFeatured(items, { count: 2 });
    expect(out).toHaveLength(2);
    expect(out.map((i) => i.id)).not.toContain('3');
    expect(out.map((i) => i.id)).not.toContain('4');
  });

  it('continuar a ver: retoma, episódios separados das séries', () => {
    const p = new WatchProgress('conta', mem());
    const m = movie('5');
    p.record(m, 60000, 600000);
    expect(p.resumeAt(m)).toBe(60000);
    expect(p.fraction(m)).toBeCloseTo(0.1);
    const series: VodItem = { ...movie('5'), kind: 'series', ext: '' };
    const ep: VodItem = { ...movie('5'), kind: 'series' };
    p.record(ep, 120000, 600000, series);
    expect(p.resumeAt(ep, true)).toBe(120000);
    expect(p.resumeAt(ep)).toBe(0);
    expect(p.lastEpisode('5')?.item.id).toBe('5');
    p.record(m, 590000, 600000);
    expect(p.resumeAt(m)).toBe(0);
    p.record(movie('6'), 60000, 600000, undefined, true);
    expect(p.resumeAt(movie('6'))).toBe(0);
  });
});
