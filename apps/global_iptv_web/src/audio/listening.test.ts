import { beforeEach, describe, expect, it } from 'vitest';
import { loadListening, MAX_LISTENED, recordListening, removeListening } from './listening';

const mem = new Map<string, string>();
(globalThis as unknown as { localStorage: Storage }).localStorage = {
  getItem: (k: string) => mem.get(k) ?? null,
  setItem: (k: string, v: string) => void mem.set(k, v),
  removeItem: (k: string) => void mem.delete(k),
} as Storage;

const radio = (n: number) => ({ kind: 'radio' as const, url: `http://r/${n}`, title: `R${n}`, subtitle: 'CV', image: '', ref: String(n) });

describe('continuar a ouvir', () => {
  beforeEach(() => mem.clear());
  it('o último ouvido fica primeiro, sem repetidos e com limite', () => {
    for (let i = 0; i < MAX_LISTENED + 3; i++) recordListening('p1', radio(i));
    recordListening('p1', radio(5));
    const list = loadListening('p1');
    expect(list).toHaveLength(MAX_LISTENED);
    expect(list[0].title).toBe('R5');
    expect(list.filter((x) => x.title === 'R5')).toHaveLength(1);
  });
  it('a posição atualiza sem mudar a ordem e o episódio acabado sai', () => {
    recordListening('p1', { kind: 'podcast', url: 'https://e/1', title: 'Ep 1', subtitle: 'Show', image: '', ref: 'https://f', position: 10 });
    recordListening('p1', radio(1));
    recordListening('p1', { kind: 'podcast', url: 'https://e/1', title: 'Ep 1', subtitle: 'Show', image: '', ref: 'https://f', position: 300, duration: 900 }, true);
    let list = loadListening('p1');
    expect(list[1].position).toBe(300);
    list = removeListening('p1', 'https://e/1');
    expect(list.map((x) => x.title)).toEqual(['R1']);
  });
  it('perfis separados', () => {
    recordListening('p1', radio(1));
    expect(loadListening('p2')).toEqual([]);
  });
});
