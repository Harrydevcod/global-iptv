import { describe, expect, it } from 'vitest';
import { fetchPcKeys, parsePcKeys, pcBase } from './pcKeys';

describe('chaves do PC pela rede local', () => {
  it('endereço', () => {
    expect(pcBase('192.168.2.250')).toBe('http://192.168.2.250:9124');
    expect(pcBase(' http://192.168.2.250:9200/x ')).toBe('http://192.168.2.250:9200');
    expect(pcBase('a b')).toBeNull();
  });
  it('lê só as chaves que a TV usa', () => {
    expect(parsePcKeys({ kind: 'keys', version: 1, keys: { gemini: 'AIza', deepl: 'x:fx', youtube: 'y', subdl: ' s ' }, translate: 'deepl' })).toEqual({ vault: { gemini: 'AIza', subdl: 's' } });
    expect(parsePcKeys({ kind: 'keys', keys: { groq: 'gsk' }, translate: 'groq' })).toEqual({ vault: { groq: 'gsk' }, aiEngine: 'groq' });
    expect(parsePcKeys({ kind: 'keys', keys: { deepl: 'x' } })).toBeNull();
  });
  it('código errado e PC sem resposta', async () => {
    const urls: string[] = [];
    const ok = await fetchPcKeys('10.0.0.2', '123456', async (u) => {
      urls.push(u);
      return new Response(JSON.stringify({ kind: 'keys', keys: { tmdb: 't' } }), { status: 200 });
    });
    expect(urls[0]).toBe('http://10.0.0.2:9124/global-iptv/chaves?pin=123456');
    expect(ok).toEqual({ vault: { tmdb: 't' } });
    expect(await fetchPcKeys('10.0.0.2', '1', async () => new Response('', { status: 403 }))).toBe('pin');
    expect(await fetchPcKeys('10.0.0.2', '1', async () => { throw new Error('x'); })).toBe('offline');
  });
});
