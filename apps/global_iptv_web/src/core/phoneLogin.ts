// "Entrar com o telemóvel": a TV pede um código ao intermediário (Cloudflare
// Worker em services/login-relay), mostra um QR com o endereço da página e uma
// chave AES-256 gerada aqui. A chave vai só no #fragmento (nunca sai para a
// rede a partir da TV nem chega ao intermediário). O telemóvel cifra os dados
// e a TV vai buscá-los a cada 2 s e decifra-os.
import { gcm } from '@noble/ciphers/aes';

export const loginRelay: string = ((import.meta.env.VITE_LOGIN_RELAY as string | undefined) ?? '').trim().replace(/\/+$/, '');

export interface PhoneAccount {
  server: string;
  username: string;
  password: string;
  name: string;
}

type Fetcher = (url: string, init?: RequestInit) => Promise<Response>;

export function b64u(bytes: Uint8Array): string {
  let s = '';
  for (let i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i]);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function unb64u(s: string): Uint8Array {
  let t = s.replace(/-/g, '+').replace(/_/g, '/');
  while (t.length % 4) t += '=';
  const bin = atob(t);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

/** Decifra o que o telemóvel enviou; null se a chave não bater ou os dados forem estranhos. */
export function openPayload(key: Uint8Array, payload: { iv: string; ct: string }): PhoneAccount | null {
  try {
    const plain = gcm(key, unb64u(payload.iv)).decrypt(unb64u(payload.ct));
    const d = JSON.parse(new TextDecoder().decode(plain));
    const str = (v: unknown, max: number) => (typeof v === 'string' && v.length <= max ? v : null);
    const server = str(d.server, 300);
    const username = str(d.username, 200);
    const password = str(d.password, 200);
    const name = str(d.name ?? '', 80);
    if (!server || !username || !password || name === null) return null;
    return { server, username, password, name };
  } catch {
    return null;
  }
}

/** Decifra e lê o JSON enviado pelo telemóvel (sem validar o conteúdo). */
export function openJson(key: Uint8Array, payload: { iv: string; ct: string }): unknown {
  try {
    return JSON.parse(new TextDecoder().decode(gcm(key, unb64u(payload.iv)).decrypt(unb64u(payload.ct))));
  } catch {
    return null;
  }
}

/** O que o telemóvel pode enviar: conta (login), legenda ou chaves das legendas/IA. */
export type PhoneMode = 'login' | 'sub' | 'keys';

export class PhoneLoginSession<T = PhoneAccount> {
  readonly url: string;
  readonly expiresAt: number;
  private stopped = false;

  private constructor(
    private readonly base: string,
    private readonly id: string,
    private readonly token: string,
    private readonly key: Uint8Array,
    ttl: number,
    hints: { server?: string; lang?: string; mode?: PhoneMode },
    private readonly fetcher: Fetcher,
    private readonly parse: (key: Uint8Array, payload: { iv: string; ct: string }) => T | null,
  ) {
    const parts = [`p=${id}`, `k=${b64u(key)}`];
    if (hints.mode && hints.mode !== 'login') parts.push(`m=${hints.mode}`);
    if (hints.server) parts.push(`s=${encodeURIComponent(hints.server)}`);
    if (hints.lang) parts.push(`l=${hints.lang}`);
    this.url = `${base}/l#${parts.join('&')}`;
    this.expiresAt = Date.now() + ttl * 1000;
  }

  static async start<T = PhoneAccount>(
    hints: { server?: string; lang?: string; mode?: PhoneMode } = {},
    base = loginRelay,
    fetcher: Fetcher = (u, i) => fetch(u, i),
    parse: (key: Uint8Array, payload: { iv: string; ct: string }) => T | null = openPayload as unknown as (key: Uint8Array, payload: { iv: string; ct: string }) => T | null,
  ): Promise<PhoneLoginSession<T>> {
    if (!base) throw new Error('relay');
    const res = await fetcher(`${base}/api/pair`, { method: 'POST' });
    if (!res.ok) throw new Error(String(res.status));
    const d = (await res.json()) as { id: string; token: string; ttl: number };
    const key = new Uint8Array(32);
    crypto.getRandomValues(key);
    return new PhoneLoginSession<T>(base, d.id, d.token, key, d.ttl || 600, hints, fetcher, parse);
  }

  stop(): void {
    this.stopped = true;
  }

  /**
   * Espera pelos dados do telemóvel. Devolve a conta, 'expired' quando o
   * código acaba, 'bad' se chegaram dados que não se decifram, ou null se
   * foi parado.
   */
  async wait(intervalMs = 2000): Promise<T | 'expired' | 'bad' | null> {
    while (!this.stopped) {
      if (Date.now() > this.expiresAt) return 'expired';
      try {
        const res = await this.fetcher(`${this.base}/api/pair/${this.id}`, { headers: { 'x-token': this.token }, cache: 'no-store' });
        if (res.status === 200) return this.parse(this.key, await res.json()) ?? 'bad';
        if (res.status === 404) return 'expired';
      } catch {
        // sem rede por um instante: tenta de novo
      }
      await new Promise((r) => setTimeout(r, intervalMs));
    }
    return null;
  }
}
