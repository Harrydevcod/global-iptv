// O que se guarda por conta sem expor credenciais (plano global 1.6):
// - storeId: nome opaco da conta para chaves de armazenamento (antes ia o
//   servidor + utilizador, ou o endereço inteiro da lista M3U, em claro).
// - redact/restore: nos catálogos guardados, as credenciais dentro dos
//   endereços dos canais M3U passam a marcadores e voltam ao ler. É uma troca
//   de texto (barata), em vez de cifrar listas de milhares de canais na TV.
import { sha256 } from '@noble/hashes/sha2.js';
import type { XtreamAccount } from './xtream';

const hex = (b: Uint8Array): string => Array.from(b, (x) => x.toString(16).padStart(2, '0')).join('');

const ids = new Map<string, string>();
/** Identificador estável e opaco da conta (ou de conta + perfil). */
export function storeId(accountKey: string): string {
  let v = ids.get(accountKey);
  if (!v) {
    v = 'a' + hex(sha256(new TextEncoder().encode(`giptv|${accountKey}`))).slice(0, 24);
    ids.set(accountKey, v);
  }
  return v;
}

const SECRET_PARAM = /^(user(name)?|pass(word)?|pwd|u|p|token|key|auth|login)$/i;

/** Textos a esconder nos endereços desta conta: utilizador, palavra-passe e os do endereço da lista. */
export function accountSecrets(a: Pick<XtreamAccount, 'server' | 'username' | 'password' | 'm3u'>): string[] {
  const out = new Set<string>();
  const add = (s: string | null | undefined) => {
    if (s && s.length >= 3) out.add(s);
  };
  add(a.username);
  add(a.password);
  try {
    const u = new URL(a.server.trim());
    add(decodeURIComponent(u.username));
    add(decodeURIComponent(u.password));
    u.searchParams.forEach((v, k) => {
      if (SECRET_PARAM.test(k)) add(v);
    });
  } catch {
    // não é endereço
  }
  // As mais compridas primeiro, para uma não partir outra que a contenha.
  return [...out].sort((x, y) => y.length - x.length);
}

// \u0001n\u0001 = credencial n tal e qual; \u0002n\u0002 = a mesma codificada para URL.
const raw = (i: number) => `\u0001${i}\u0001`;
const coded = (i: number) => `\u0002${i}\u0002`;

/** Troca cada credencial (tal e qual, ou codificada para URL) por um marcador. */
export function redact(url: string, secrets: string[]): string {
  let s = url;
  secrets.forEach((sec, i) => {
    const enc = encodeURIComponent(sec);
    if (enc !== sec) s = s.split(enc).join(coded(i));
    s = s.split(sec).join(raw(i));
  });
  return s;
}

export function restore(url: string, secrets: string[]): string {
  if (!/[\u0001\u0002]/.test(url)) return url;
  return url.replace(/([\u0001\u0002])(\d+)\1/g, (m, kind: string, i: string) => {
    const sec = secrets[Number(i)];
    if (sec === undefined) return m;
    return kind === '\u0001' ? sec : encodeURIComponent(sec);
  });
}

/** Aplica [f] ao campo url de cada elemento (só onde existe). */
export function mapUrls<T extends { url?: string }>(list: T[], f: (u: string) => string): T[] {
  let changed = false;
  const out = list.map((x) => {
    if (!x.url) return x;
    const u = f(x.url);
    if (u === x.url) return x;
    changed = true;
    return { ...x, url: u };
  });
  return changed ? out : list;
}
