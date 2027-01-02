import { describe, expect, it } from 'vitest';
import { fromTmdb } from './contentLang';
import type { Fetcher } from '../subtitles/online';

const res = (o: unknown) => ({ status: 200, bytes: async () => new TextEncoder().encode(JSON.stringify(o)) });

describe('títulos e descrições (TMDB)', () => {
  it('procura pelo nome limpo e ano e devolve na língua pedida', async () => {
    const urls: string[] = [];
    const http: Fetcher = async (u) => {
      urls.push(u);
      return u.includes('/search/') ? res({ results: [{ id: 42 }] }) : res({ title: 'O Fogo Lento', overview: 'Sinopse PT', genres: [{ name: 'Drama' }, { name: 'Crime' }] });
    };
    const info = { title: 'Slow Burn', plot: 'EN plot', cast: '', director: '', genre: '', year: '', duration: '', rating: '', backdrop: '', poster: '' };
    const r = await fromTmdb({ kind: 'movie', name: 'PT - Fogo Lento (2010)', year: 0 }, info, 'k', 'pt-PT', http);
    expect(r).toEqual({ title: 'O Fogo Lento', plot: 'Sinopse PT', genre: 'Drama, Crime' });
    expect(urls[0]).toContain('query=Fogo+Lento');
    expect(urls[0]).toContain('year=2010');
    expect(urls[1]).toContain('/movie/42?');
  });
});
