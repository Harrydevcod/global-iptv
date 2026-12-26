// Partes do carregador de atualizações que também correm no Node (CI e testes).

/** Versão do carregador. Sobe quando o pacote instalado na TV muda de forma incompatível. */
export const SHELL_VERSION = 1;

export interface UpdateManifest {
  /** Número da versão: hora do commit em segundos. Só se aceita um número maior. */
  build: number;
  /** Versão legível (package.json). */
  version: string;
  commit: string;
  /** Ficheiro com o código, relativo ao manifesto. */
  file: string;
  size: number;
  /** Assinatura Ed25519 em base64 de signedMessage(build, version, código). */
  sig: string;
  /** Carregador mínimo necessário. Se for maior que SHELL_VERSION, é preciso reinstalar pelo PC. */
  shell: number;
}

const enc = new TextEncoder();

/**
 * O que é assinado: cabeçalho com número e versão + código. Assim ninguém
 * pode pôr um código antigo (assinado) com um número novo.
 */
export function signedMessage(build: number, version: string, code: Uint8Array): Uint8Array {
  const head = enc.encode(`giptv-tizen:${build}:${version}\n`);
  const out = new Uint8Array(head.length + code.length);
  out.set(head, 0);
  out.set(code, head.length);
  return out;
}

export function parseManifest(raw: unknown): UpdateManifest | null {
  if (!raw || typeof raw !== 'object') return null;
  const m = raw as Record<string, unknown>;
  const ok =
    typeof m.build === 'number' && m.build > 0 &&
    typeof m.version === 'string' && typeof m.commit === 'string' &&
    typeof m.file === 'string' && /^[\w.-]+$/.test(m.file) &&
    typeof m.size === 'number' && typeof m.sig === 'string' && typeof m.shell === 'number';
  return ok ? (m as unknown as UpdateManifest) : null;
}

/** Deve descarregar? Só versões mais novas do que a que corre e que o carregador consegue usar. */
export function wanted(m: UpdateManifest, running: number, stored: number, bad: number): boolean {
  return m.build > running && m.build > stored && m.build !== bad && m.shell <= SHELL_VERSION;
}

export function b64ToBytes(s: string): Uint8Array {
  const bin = atob(s);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}
