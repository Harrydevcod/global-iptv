import { describe, expect, it } from 'vitest';
import { becauseYouWatched, categoryAffinity, pickedForYou, sortByAffinity } from './recommend';
import type { VodItem } from './xtream';

const v = (id: string, categoryId: string, rating = '0') => ({ id, categoryId, rating, added: 0, name: id, kind: 'movie' }) as unknown as VodItem;
const all = [v('a', '1', '8'), v('b', '1', '6'), v('c', '1', '9'), v('d', '2', '7'), v('e', '3', '5')];

describe('recomendações', () => {
  it('porque viu: mesma categoria, por ver, melhor primeiro', () => {
    expect(becauseYouWatched(all[0], all, new Set(['b'])).map((i) => i.id)).toEqual(['c']);
  });
  it('gosto pesa mais o recente e ordena categorias', () => {
    const aff = categoryAffinity([{ id: 'd', categoryId: '2', at: 2 }, { id: 'a', categoryId: '1', at: 1 }]);
    expect(aff.get('2')!).toBeGreaterThan(aff.get('1')!);
    expect(sortByAffinity([{ id: '1' }, { id: '2' }, { id: '3' }], aff).map((c) => c.id)).toEqual(['2', '1', '3']);
  });
  it('escolhidos para si mistura as preferidas', () => {
    const aff = categoryAffinity([{ id: 'a', categoryId: '1', at: 2 }, { id: 'd', categoryId: '2', at: 1 }]);
    expect(pickedForYou(all, aff, new Set(['a', 'd'])).map((i) => i.id)).toEqual(['c', 'b']);
  });
});
