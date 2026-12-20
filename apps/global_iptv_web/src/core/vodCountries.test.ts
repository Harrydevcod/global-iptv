import { describe, expect, it } from 'vitest';
import { applyVodCountries } from './vodCountries';

const cats = [{ id: '1', name: 'PT | Filmes' }, { id: '2', name: 'BR - Ação' }, { id: '3', name: 'EN Movies' }];
const items = [{ id: 'a', categoryId: '1' }, { id: 'b', categoryId: '2' }, { id: 'c', categoryId: '3' }];

describe('países em filmes e séries', () => {
  it('sem países mostra tudo', () => {
    expect(applyVodCountries(items, cats, { codes: [], limit: true }).items).toHaveLength(3);
  });
  it('limita tudo ou só os destaques', () => {
    const all = applyVodCountries(items, cats, { codes: ['PT'], limit: true });
    expect(all.items.map((i) => i.id)).toEqual(['a']);
    expect(all.categories.map((c) => c.id)).toEqual(['1']);
    const feat = applyVodCountries(items, cats, { codes: ['PT', 'BR'], limit: false });
    expect(feat.items).toHaveLength(3);
    expect(feat.featuredPool.map((i) => i.id)).toEqual(['a', 'b']);
  });
  it('país que não existe no catálogo não esconde nada', () => {
    expect(applyVodCountries(items, cats, { codes: ['IN'], limit: true }).items).toHaveLength(3);
  });
});
