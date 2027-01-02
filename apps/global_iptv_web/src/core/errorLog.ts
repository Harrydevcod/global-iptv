// Registo de erros local (como lib/core/error_log.dart): só nesta TV, para o
// cliente mostrar ao suporte. Nunca guarda endereços (podem levar a conta).
const KEY = 'giptv.errors';
const MAX = 100;

export interface ErrorEntry {
  t: number;
  where: string;
  msg: string;
}

const clean = (s: string): string =>
  s
    .replace(/[a-z][a-z0-9+.-]*:\/\/\S+/gi, '[endereço]')
    .replace(/(password|username|token)=\S+/gi, '$1=…')
    .slice(0, 300);

export function logError(where: string, msg: unknown): void {
  try {
    const list = readErrors();
    const text = clean(msg instanceof Error ? msg.message : String(msg));
    if (list[0] && list[0].msg === text && list[0].where === where && Date.now() - list[0].t < 5000) return;
    list.unshift({ t: Date.now(), where, msg: text });
    localStorage.setItem(KEY, JSON.stringify(list.slice(0, MAX)));
  } catch {
    // Sem espaço: ignora.
  }
}

export function readErrors(): ErrorEntry[] {
  try {
    const v = JSON.parse(localStorage.getItem(KEY) ?? '[]');
    return Array.isArray(v) ? v : [];
  } catch {
    return [];
  }
}

export function clearErrors(): void {
  localStorage.removeItem(KEY);
}

/** Apanha erros de JavaScript que escapem. */
export function installErrorLog(): void {
  window.addEventListener('error', (e) => logError('app', e.message));
  window.addEventListener('unhandledrejection', (e) => logError('app', (e as PromiseRejectionEvent).reason ?? 'promessa rejeitada'));
}
