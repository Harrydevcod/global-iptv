// Contas e palavras-passe cifradas no localStorage da TV (AES-GCM). A chave
// junta o identificador do aparelho (DUID da Samsung) com um sal aleatório
// guardado à parte: uma cópia do localStorage noutra TV não abre, e quem o ler
// não vê as palavras-passe em claro. Não substitui um cofre do sistema (a TV
// não tem), mas tira as credenciais de texto simples.
import { gcm } from '@noble/ciphers/aes';
import { sha256 } from '@noble/hashes/sha2.js';

const SALT = 'giptv.salt';
const PREFIX = 'enc1:';

function deviceId(): string {
  try {
    const p = (window as unknown as { webapis?: { productinfo?: { getDuid?(): string } } }).webapis?.productinfo;
    return p?.getDuid?.() ?? '';
  } catch {
    return '';
  }
}

function randomBytes(n: number): Uint8Array {
  const b = new Uint8Array(n);
  crypto.getRandomValues(b);
  return b;
}

const toB64 = (b: Uint8Array): string => {
  let s = '';
  for (let i = 0; i < b.length; i++) s += String.fromCharCode(b[i]);
  return btoa(s);
};
const fromB64 = (s: string): Uint8Array => {
  const bin = atob(s);
  const b = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) b[i] = bin.charCodeAt(i);
  return b;
};

let cachedKey: Uint8Array | null = null;
function salt(): string {
  let v = localStorage.getItem(SALT);
  if (!v) {
    v = toB64(randomBytes(16));
    localStorage.setItem(SALT, v);
  }
  return v;
}
const derive = (id: string): Uint8Array => sha256(new TextEncoder().encode(`giptv|${id}|${salt()}`));

function key(): Uint8Array {
  if (!cachedKey) cachedKey = derive(deviceId());
  return cachedKey;
}

/** Chaves para abrir: a do aparelho e, se o webapis ainda não estava pronto quando se cifrou, a sem DUID. */
function openKeys(): Uint8Array[] {
  const k = key();
  return deviceId() ? [k, derive('')] : [k];
}

export function sealText(text: string): string {
  const nonce = randomBytes(12);
  const ct = gcm(key(), nonce).encrypt(new TextEncoder().encode(text));
  const out = new Uint8Array(nonce.length + ct.length);
  out.set(nonce);
  out.set(ct, nonce.length);
  return PREFIX + toB64(out);
}

/** Texto guardado → texto em claro. Valores antigos (sem cifra) passam tal e qual. null se não abrir. */
export function openText(stored: string): string | null {
  if (!stored.startsWith(PREFIX)) return stored;
  try {
    const all = fromB64(stored.slice(PREFIX.length));
    for (const k of openKeys()) {
      try {
        return new TextDecoder().decode(gcm(k, all.slice(0, 12)).decrypt(all.slice(12)));
      } catch {
        // tenta a seguinte
      }
    }
    return null;
  } catch {
    return null;
  }
}

export const isSealed = (stored: string): boolean => stored.startsWith(PREFIX);

/** Lê um JSON guardado cifrado; se ainda estiver em claro, cifra-o já. */
export function readSealed<T>(k: string): T | null {
  const raw = localStorage.getItem(k);
  if (raw === null) return null;
  const text = openText(raw);
  if (text === null) return null;
  try {
    const v = JSON.parse(text) as T;
    if (!isSealed(raw)) localStorage.setItem(k, sealText(text));
    return v;
  } catch {
    return null;
  }
}

export function writeSealed(k: string, value: unknown): void {
  localStorage.setItem(k, sealText(JSON.stringify(value)));
}

/** Só para testes. */
export const resetKeyCache = (): void => {
  cachedKey = null;
};
