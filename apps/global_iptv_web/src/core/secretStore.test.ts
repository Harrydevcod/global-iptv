import { beforeEach, describe, expect, it } from 'vitest';
import { openText, readSealed, resetKeyCache, sealText, writeSealed } from './secretStore';

const mem = new Map<string, string>();
beforeEach(() => {
  mem.clear();
  resetKeyCache();
  (globalThis as unknown as { localStorage: Storage }).localStorage = {
    getItem: (k: string) => mem.get(k) ?? null,
    setItem: (k: string, v: string) => void mem.set(k, v),
    removeItem: (k: string) => void mem.delete(k),
  } as Storage;
});

describe('secretStore', () => {
  it('cifra e decifra', () => {
    const s = sealText('{"password":"segredo"}');
    expect(s).not.toContain('segredo');
    expect(openText(s)).toBe('{"password":"segredo"}');
  });
  it('migra valores antigos em claro', () => {
    mem.set('giptv.account', JSON.stringify({ server: 'http://x', username: 'u', password: 'p' }));
    expect(readSealed<{ password: string }>('giptv.account')?.password).toBe('p');
    expect(mem.get('giptv.account')).toMatch(/^enc1:/);
    expect(readSealed<{ password: string }>('giptv.account')?.password).toBe('p');
  });
  it('não abre com outro sal (outra TV)', () => {
    writeSealed('k', { a: 1 });
    mem.set('giptv.salt', 'outro');
    resetKeyCache();
    expect(readSealed('k')).toBeNull();
  });
});
