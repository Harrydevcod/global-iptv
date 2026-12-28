import { describe, expect, it } from 'vitest';
import { applySmart, looksLikeSentence, parseSmart, smartMessages, type SmartQuery } from './smartSearch';
import type { Channel, VodItem } from './xtream';

const vod = (id: string, name: string, categoryId: string, year: number, rating = '7', added = 0): VodItem => ({ id, name, kind: 'movie', ext: 'mp4', categoryId, cover: '', rating, added, year });
const ch = (id: string, name: string, categoryId: string): Channel => ({ id, num: 1, name, logo: '', categoryId, epgId: '', catchup: false });

const movies = {
  categories: [
    { id: '1', name: '|PT| Comédia' },
    { id: '2', name: '|BR| Ação' },
    { id: '3', name: '|US| Comedy' },
  ],
  items: [
    vod('a', 'O Pátio das Cantigas', '1', 2015, '6.5', 10),
    vod('b', 'Tropa de Elite', '2', 2007, '8.0', 20),
    vod('c', 'Superbad', '3', 2007, '7.6', 30),
    vod('d', 'Morabeza', '1', 2024, '8.2', 40),
  ],
};
const q = (o: Partial<SmartQuery>): SmartQuery => ({ kinds: [], channelGenres: [], countries: [], keywords: [], titles: [], programs: [], sort: 'relevance', ...o });

describe('pesquisa inteligente', () => {
  it('reconhece frases e nomes curtos', () => {
    expect(looksLikeSentence('RTP 1')).toBe(false);
    expect(looksLikeSentence('comédias portuguesas recentes')).toBe(true);
  });

  it('lê JSON com texto e blocos à volta e ignora valores inválidos', () => {
    const r = parseSmart('Aqui vai:\n```json\n{"kinds":["movie","x"],"countries":["pt","Portugal"],"yearFrom":2025,"yearTo":2022,"keywords":["Comédia","ab"],"sort":"recent","minRating":42}\n```');
    expect(r).toMatchObject({ kinds: ['movie'], countries: ['PT'], yearFrom: 2022, yearTo: 2025, keywords: ['comedia'], sort: 'recent', minRating: undefined });
    expect(parseSmart('sem json')).toBeNull();
  });

  it('filtra filmes por país, palavra e ano', () => {
    const r = applySmart(q({ kinds: ['movie'], countries: ['PT'], keywords: ['comedia', 'comedy'] }), { movies });
    expect(r.movie.map((m) => m.id).sort()).toEqual(['a', 'd']);
    const recent = applySmart(q({ kinds: ['movie'], keywords: ['comedia', 'comedy'], yearFrom: 2020 }), { movies });
    expect(recent.movie.map((m) => m.id)).toEqual(['d']);
    expect(r.series).toEqual([]);
  });

  it('títulos sugeridos pela IA vêm primeiro', () => {
    const r = applySmart(q({ titles: ['Superbad'], keywords: ['comedy', 'comedia'] }), { movies });
    expect(r.movie[0].id).toBe('c');
  });

  it('ordena pela nota quando pedido', () => {
    const r = applySmart(q({ sort: 'rating' }), { movies });
    expect(r.movie.map((m) => m.id)).toEqual(['d', 'b', 'c', 'a']);
  });

  it('canais por tipo e país', () => {
    const channels = { categories: [{ id: 's', name: 'PT | Desporto' }, { id: 'n', name: 'PT | Notícias' }, { id: 'b', name: 'BR | Esportes' }], items: [ch('1', 'Sport TV 1', 's'), ch('2', 'RTP 3', 'n'), ch('3', 'SporTV', 'b')] };
    const r = applySmart(q({ kinds: ['live'], channelGenres: ['sports'], countries: ['PT'] }), { channels });
    expect(r.live.map((c) => c.id)).toEqual(['1']);
  });

  it('a mensagem à IA leva a data e só a frase da pessoa', () => {
    const m = smartMessages('  jogo do Benfica hoje ', new Date('2026-12-28T12:00:00Z'));
    expect(m[0].content).toContain('2026-12-28');
    expect(m[1].content).toBe('jogo do Benfica hoje');
  });
});
