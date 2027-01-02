import { describe, expect, it } from 'vitest';
import { b64u, openPayload, PhoneLoginSession } from './phoneLogin';

// Cifra como a página do telemóvel (WebCrypto AES-GCM) para provar que a TV decifra.
async function seal(key: Uint8Array, data: unknown) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const k = await crypto.subtle.importKey('raw', key as BufferSource, { name: 'AES-GCM' }, false, ['encrypt']);
  const ct = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, k, new TextEncoder().encode(JSON.stringify(data))));
  return { iv: b64u(iv), ct: b64u(ct) };
}

describe('entrar com o telemóvel', () => {
  const acc = { server: 'http://tv.exemplo:8080', username: 'ana', password: 'p@ss "ç"', name: '' };

  it('decifra o que o telemóvel cifrou e recusa outra chave', async () => {
    const key = crypto.getRandomValues(new Uint8Array(32));
    const payload = await seal(key, acc);
    expect(openPayload(key, payload)).toEqual(acc);
    expect(openPayload(crypto.getRandomValues(new Uint8Array(32)), payload)).toBeNull();
  });

  it('o QR leva a chave só depois de # e a TV recebe a conta', async () => {
    let sent: { iv: string; ct: string } | null = null;
    let polls = 0;
    const fetcher = async (url: string, init?: RequestInit) => {
      if (url.endsWith('/api/pair')) return new Response(JSON.stringify({ id: 'abcdefghijklmnopqrstuvwx', token: 'tok', ttl: 600 }));
      expect((init?.headers as Record<string, string>)['x-token']).toBe('tok');
      polls++;
      return sent ? new Response(JSON.stringify(sent)) : new Response(null, { status: 204 });
    };
    const s = await PhoneLoginSession.start({ server: 'http://tv.exemplo:8080', lang: 'pt' }, 'https://relay.exemplo', fetcher);
    const [before, frag] = s.url.split('#');
    expect(before).toBe('https://relay.exemplo/l');
    const k = new URLSearchParams(frag).get('k')!;
    expect(k).toHaveLength(43);
    const waiting = s.wait(5);
    const key = Uint8Array.from(atob(k.replace(/-/g, '+').replace(/_/g, '/') + '='), (c) => c.charCodeAt(0));
    sent = await seal(key, acc);
    expect(await waiting).toEqual(acc);
    expect(polls).toBeGreaterThan(0);
  });

  it('código expirado', async () => {
    const fetcher = async (url: string) =>
      url.endsWith('/api/pair') ? new Response(JSON.stringify({ id: 'abcdefghijklmnopqrstuvwx', token: 't', ttl: 600 })) : new Response(null, { status: 404 });
    const s = await PhoneLoginSession.start({}, 'https://r', fetcher);
    expect(await s.wait(1)).toBe('expired');
  });
});
