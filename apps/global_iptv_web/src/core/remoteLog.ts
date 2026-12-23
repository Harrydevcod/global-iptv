// Registo para o PC (Definições > Leitor > Enviar registo para o PC): só para
// depurar na TV real quando o modo de depuração do Tizen não abre. Envia pela
// rede de casa, para um recetor no PC (tools/log-receiver.mjs): erros com
// stack, tempo entre tecla e reação do ecrã, memória e versão. Nunca envia
// endereços (levam utilizador e palavra-passe). Desliga-se sozinho em 2 h.
import { video } from '../player';
import { cleanText, normalizeHost } from './remoteLogText';
import { setTraceSink } from './trace';

export { cleanText, normalizeHost };

const KEY = 'giptv.remoteLog';
const LIMIT = 2 * 60 * 60 * 1000;

interface Saved {
  host: string;
  until: number;
}

type Entry = Record<string, unknown> & { t: number; k: string };

export function loadRemoteLog(): Saved | null {
  try {
    const v = JSON.parse(localStorage.getItem(KEY) ?? 'null') as Saved | null;
    return v && v.host && v.until > Date.now() ? v : null;
  } catch {
    return null;
  }
}

let queue: Entry[] = [];
let flushTimer: ReturnType<typeof setInterval> | undefined;
let stopTimer: ReturnType<typeof setTimeout> | undefined;
let host = '';
let installed = false;
let sent = 0;
let failed = 0;

const push = (k: string, data: Record<string, unknown> = {}): void => {
  if (!host) return;
  queue.push({ t: Date.now(), k, ...data });
  if (queue.length > 500) queue = queue.slice(-500);
};

function memory(): Record<string, unknown> {
  const m = (performance as unknown as { memory?: { usedJSHeapSize: number; totalJSHeapSize: number; jsHeapSizeLimit: number } }).memory;
  const mb = (n: number | undefined) => (n ? Math.round(n / 1048576) : null);
  // Memória do aparelho (Tizen): performance.memory vem a 0 na TV.
  let freeMB: number | null = null;
  let deviceMB: number | null = null;
  try {
    const si = (window as unknown as { tizen?: { systeminfo?: { getAvailableMemory(): number; getTotalMemory(): number } } }).tizen?.systeminfo;
    if (si) {
      freeMB = mb(si.getAvailableMemory());
      deviceMB = mb(si.getTotalMemory());
    }
  } catch {
    // sem systeminfo
  }
  const st = video.state;
  return {
    heapMB: mb(m?.usedJSHeapSize),
    limitMB: mb(m?.jsHeapSizeLimit),
    freeMB,
    deviceMB,
    nodes: document.getElementsByTagName('*').length,
    playing: st.active,
    engine: video.engineName(),
  };
}

function flush(): void {
  if (!host || !queue.length) return;
  const batch = queue;
  queue = [];
  try {
    const x = new XMLHttpRequest();
    x.open('POST', `http://${host}/log`);
    x.setRequestHeader('Content-Type', 'text/plain');
    x.timeout = 4000;
    x.onload = () => {
      sent += batch.length;
    };
    x.onerror = x.ontimeout = () => {
      failed++;
      // Volta à fila (até 500) para tentar no próximo envio.
      queue = batch.concat(queue).slice(-500);
    };
    x.send(JSON.stringify({ v: __APP_VERSION__, ua: navigator.userAgent, entries: batch }));
  } catch {
    failed++;
  }
}

function install(): void {
  if (installed) return;
  installed = true;
  setTraceSink((step, ms, extra) => push('step', { step, ms, ...extra }));
  // Passos do carregador (loader.js, fora do app.js).
  (window as unknown as { __giptvTrace?: (s: string, ms: number) => void }).__giptvTrace = (step, ms) => push('step', { step, ms });
  // Tecla → próximo desenho do ecrã (o que o utilizador sente como atraso).
  document.addEventListener(
    'keydown',
    (e) => {
      if (!host) return;
      const t0 = performance.now();
      const lag0 = e.timeStamp && e.timeStamp > 1e12 ? 0 : Math.max(0, Math.round(t0 - (e.timeStamp || t0)));
      requestAnimationFrame(() =>
        setTimeout(() => push('key', { code: e.keyCode, ms: Math.round(performance.now() - t0), queued: lag0 }), 0),
      );
    },
    true,
  );
  window.addEventListener('error', (e) => {
    const err = (e as ErrorEvent).error as Error | undefined;
    push('error', { msg: cleanText(String((e as ErrorEvent).message)), stack: cleanText(err?.stack ?? ''), at: cleanText(`${(e as ErrorEvent).filename ?? ''}:${(e as ErrorEvent).lineno ?? ''}`) });
  });
  window.addEventListener('unhandledrejection', (e) => {
    const r = (e as PromiseRejectionEvent).reason as Error | undefined;
    push('rejection', { msg: cleanText(String(r?.message ?? r)), stack: cleanText(r?.stack ?? '') });
  });
  for (const level of ['error', 'warn'] as const) {
    const orig = console[level].bind(console);
    console[level] = (...a: unknown[]) => {
      orig(...a);
      if (host) push(level, { msg: cleanText(a.map((x) => (x instanceof Error ? `${x.message}\n${x.stack ?? ''}` : typeof x === 'string' ? x : safeJson(x))).join(' ')) });
    };
  }
  // Tarefas longas (o comando fica preso enquanto correm).
  let last = performance.now();
  setInterval(() => {
    const now = performance.now();
    const late = now - last - 250;
    last = now;
    if (host && late > 150) push('block', { ms: Math.round(late) });
  }, 250);
}

function safeJson(x: unknown): string {
  try {
    return JSON.stringify(x);
  } catch {
    return String(x);
  }
}

/** Liga (host) ou desliga (''). Devolve o estado guardado. */
export function setRemoteLog(value: string): Saved | null {
  clearInterval(flushTimer);
  clearTimeout(stopTimer);
  const h = normalizeHost(value);
  if (!h) {
    if (host) {
      push('stop');
      flush();
    }
    host = '';
    localStorage.removeItem(KEY);
    return null;
  }
  const saved = loadRemoteLog();
  const s: Saved = { host: h, until: saved && saved.host === h ? saved.until : Date.now() + LIMIT };
  localStorage.setItem(KEY, JSON.stringify(s));
  start(s);
  return s;
}

function start(s: Saved): void {
  host = s.host;
  install();
  push('start', memory());
  flush();
  let n = 0;
  flushTimer = setInterval(() => {
    if (++n % 5 === 0) push('mem', memory());
    flush();
  }, 2000);
  stopTimer = setTimeout(() => setRemoteLog(''), Math.max(0, s.until - Date.now()));
}

/** Ao abrir a app: retoma se ainda estiver dentro dos 30 min. */
export function resumeRemoteLog(): void {
  const s = loadRemoteLog();
  if (s) start(s);
}

export const remoteLogStats = (): { sent: number; failed: number; host: string } => ({ sent, failed, host });

/** Para outros módulos marcarem acontecimentos (ex. abrir vídeo). */
export const remoteMark = (k: string, data: Record<string, unknown> = {}): void => push(k, data);
