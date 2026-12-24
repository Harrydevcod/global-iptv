// Configuração do operador (igual à app PC/Android, lib/core/operator_config.dart):
// um ficheiro de texto no ramo `operador` do GitHub com mensagens aos clientes,
// versão mínima e contacto de suporte. Só texto: o repositório é público.
import { newer } from './changelog';

export const OPERATOR_URL: string =
  (import.meta.env.VITE_OPERATOR_CONFIG as string | undefined) ||
  'https://raw.githubusercontent.com/Harrydevcod/global-iptv/operador/operador/config.json';

const CACHE = 'giptv.operator';
const SEEN = 'giptv.operator.seen';
/** Nomes de plataforma que esta app aceita em `platforms`. */
const MINE = ['tizen', 'samsung', 'tv', 'webos', 'lg'];

export interface OperatorMessage {
  id: string;
  title: string;
  body: string;
  warning: boolean;
  from?: number;
  until?: number;
  platforms: string[];
}

export interface OperatorConfig {
  minVersion: string;
  support: string;
  messages: OperatorMessage[];
}

const empty: OperatorConfig = { minVersion: '0.0.0', support: '', messages: [] };

const text = (v: unknown, max: number): string => (typeof v === 'string' ? v.trim().slice(0, max) : '');
const when = (v: unknown): number | undefined => {
  const t = typeof v === 'string' ? Date.parse(v) : NaN;
  return Number.isFinite(t) ? t : undefined;
};

/** Lê o JSON com cuidado: campos errados ficam de fora, nunca rebenta. */
export function parseOperator(raw: unknown): OperatorConfig {
  if (!raw || typeof raw !== 'object') return empty;
  const r = raw as Record<string, unknown>;
  const min = text(r.minVersion, 20);
  const messages = (Array.isArray(r.messages) ? r.messages : [])
    .map((m): OperatorMessage | null => {
      if (!m || typeof m !== 'object') return null;
      const o = m as Record<string, unknown>;
      const id = text(o.id, 80);
      const title = text(o.title, 120);
      const body = text(o.body, 600);
      if (!id || (!title && !body)) return null;
      return {
        id,
        title,
        body,
        warning: o.level === 'warning',
        from: when(o.from),
        until: when(o.until),
        platforms: Array.isArray(o.platforms) ? o.platforms.filter((p): p is string => typeof p === 'string').map((p) => p.toLowerCase()) : [],
      };
    })
    .filter((m): m is OperatorMessage => !!m);
  return { minVersion: /^\d+\.\d+\.\d+$/.test(min) ? min : '0.0.0', support: text(r.support, 200), messages };
}

/** Mensagens para mostrar agora nesta TV, ainda não vistas. */
export function pendingMessages(c: OperatorConfig, now: number, seen: string[]): OperatorMessage[] {
  return c.messages.filter(
    (m) =>
      !seen.includes(m.id) &&
      (m.from === undefined || now >= m.from) &&
      (m.until === undefined || now < m.until) &&
      (!m.platforms.length || m.platforms.some((p) => MINE.includes(p))),
  );
}

/** A versão desta app está abaixo da mínima do operador? */
export const belowMinimum = (c: OperatorConfig, version: string): boolean => c.minVersion !== '0.0.0' && newer(c.minVersion, version);

function readJson<T>(key: string, fallback: T): T {
  try {
    const v = localStorage.getItem(key);
    return v ? (JSON.parse(v) as T) : fallback;
  } catch {
    return fallback;
  }
}

/** A última cópia guardada (sem internet continua a valer). */
export const cachedOperator = (): OperatorConfig => parseOperator(readJson<unknown>(CACHE, null));

export async function fetchOperator(timeoutMs = 10000): Promise<OperatorConfig> {
  const ctl = typeof AbortController !== 'undefined' ? new AbortController() : null;
  const timer = setTimeout(() => ctl?.abort(), timeoutMs);
  try {
    const res = await fetch(`${OPERATOR_URL}?t=${Math.floor(Date.now() / 600000)}`, { cache: 'no-store', signal: ctl?.signal });
    if (!res.ok) return cachedOperator();
    const raw: unknown = await res.json();
    const c = parseOperator(raw);
    try {
      localStorage.setItem(CACHE, JSON.stringify(raw));
    } catch {
      /* sem espaço: fica a cópia anterior */
    }
    return c;
  } catch {
    return cachedOperator();
  } finally {
    clearTimeout(timer);
  }
}

export const seenMessages = (): string[] => readJson<string[]>(SEEN, []).filter((x) => typeof x === 'string');

export function markSeen(id: string): void {
  const list = [id, ...seenMessages().filter((x) => x !== id)].slice(0, 100);
  try {
    localStorage.setItem(SEEN, JSON.stringify(list));
  } catch {
    /* ignora */
  }
}
