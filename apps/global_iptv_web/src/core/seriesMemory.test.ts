import { describe, expect, it } from 'vitest';
import { learnIntro, offerSkip, sameLang, SeriesMemoryStore } from './seriesMemory';

const mem = () => {
  const m = new Map<string, string>();
  return { getItem: (k: string) => m.get(k) ?? null, setItem: (k: string, v: string) => void m.set(k, v) };
};

describe('memória da série', () => {
  it('aprende o genérico com saltos no início', () => {
    const a = learnIntro(undefined, 30000, 90000);
    expect(a).toEqual({ from: 30000, to: 90000, n: 1 });
    const b = learnIntro(a!, 28000, 94000);
    expect(b!.n).toBe(2);
    expect(b!.to).toBe(92000);
    expect(learnIntro(a!, 600000, 660000)).toBeNull(); // a meio do episódio
    expect(learnIntro(a!, 30000, 35000)).toBeNull(); // salto curto
  });
  it('oferece saltar só dentro do genérico', () => {
    const i = { from: 30000, to: 90000, n: 2 };
    expect(offerSkip(i, 10000)).toBe(true); // abertura cedo: desde o início
    expect(offerSkip({ from: 120000, to: 180000, n: 1 }, 60000)).toBe(false);
    expect(offerSkip(i, 40000)).toBe(true);
    expect(offerSkip(i, 88000)).toBe(false);
    expect(offerSkip(undefined, 40000)).toBe(false);
  });
  it('guarda por perfil e compara línguas', () => {
    const s = new SeriesMemoryStore('conta|p1', mem());
    s.update('9', { audio: 'por' });
    expect(s.get('9').audio).toBe('por');
    expect(sameLang('pt-BR', 'por')).toBe(true);
    expect(sameLang('en', 'por')).toBe(false);
  });
});
