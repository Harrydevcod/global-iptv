// Carregador da app na TV (loader.js). Fica no pacote instalado e quase nunca muda.
//
// 1. Ao abrir: se houver uma versão descarregada, assinada e mais nova do que
//    a do pacote, corre essa; senão corre o app.js do pacote.
// 2. Se essa versão não chegar a arrancar, volta ao app.js do pacote na vez seguinte.
// 3. Depois de abrir (e a cada 6 h) procura versão nova, confirma a assinatura
//    Ed25519 com a chave pública embutida e guarda-a para a próxima abertura.
//
// O código descarregado corre dentro do pacote (file://), por isso o AVPlay
// e o webapis.js continuam a funcionar.
import * as ed from '@noble/ed25519';
import { sha512 } from '@noble/hashes/sha2.js';
import { SHELL_VERSION, b64ToBytes, parseManifest, signedMessage, wanted, type UpdateManifest } from './shared';

declare const __UPDATE_URL__: string;
declare const __UPDATE_CHANNEL__: string;
declare const __UPDATE_KEY__: string;
declare const __BUILD__: number;
declare const __APP_VERSION__: string;
declare const __COMMIT__: string;

ed.hashes.sha512 = sha512;

const META = 'giptv.update.meta';
const CODE = 'giptv.update.code';
const BAD = 'giptv.update.bad';
const TRYING = 'giptv.update.trying';

export type UpdateChannel = 'stable' | 'beta';
export type UpdateStatus = 'idle' | 'checking' | 'latest' | 'downloading' | 'ready' | 'error' | 'disabled' | 'reinstall';

export interface RunningInfo {
  build: number;
  version: string;
  commit: string;
  /** 'pacote' = app.js instalado pelo PC; 'atualização' = versão descarregada. */
  source: 'package' | 'update';
}

export interface GiptvUpdate {
  running: RunningInfo;
  status: UpdateStatus;
  /** Versão descarregada à espera da próxima abertura. */
  pending: { build: number; version: string; commit: string } | null;
  check(): Promise<UpdateStatus>;
  /** Abre já a versão nova (recarrega a página). */
  restart(): void;
  /** Canal de atualizações: 'stable' (só versões aprovadas) ou 'beta' (todas). */
  channel?: UpdateChannel;
  setChannel?(c: UpdateChannel): void;
  /** O app chama isto quando o 1.º ecrã aparece. */
  booted(): void;
  onChange(fn: () => void): () => void;
}

declare global {
  interface Window {
    giptvUpdate?: GiptvUpdate;
  }
}

function get(k: string): string | null {
  try {
    return localStorage.getItem(k);
  } catch {
    return null;
  }
}
function set(k: string, v: string): boolean {
  try {
    localStorage.setItem(k, v);
    return true;
  } catch {
    return false;
  }
}
function del(k: string) {
  try {
    localStorage.removeItem(k);
  } catch {
    /* nada */
  }
}

type Meta = { build: number; version: string; commit: string };
function readMeta(): Meta | null {
  try {
    const m = JSON.parse(get(META) ?? 'null') as Meta | null;
    return m && typeof m.build === 'number' ? m : null;
  } catch {
    return null;
  }
}

const enabled = !!__UPDATE_URL__ && !!__UPDATE_KEY__;
// Canais: beta = tizen/manifest.json (cada publicação); estável = tizen/stable/
// (só versões aprovadas pelo operador). Por defeito o do pacote; muda-se em
// Definições > Sobre.
const CHANNEL = 'giptv.update.channel';
let channel: UpdateChannel = get(CHANNEL) === 'beta' || get(CHANNEL) === 'stable' ? (get(CHANNEL) as UpdateChannel) : __UPDATE_CHANNEL__ === 'beta' ? 'beta' : 'stable';
function manifestUrl(): string {
  const dir = __UPDATE_URL__.slice(0, __UPDATE_URL__.lastIndexOf('/') + 1);
  return channel === 'beta' ? __UPDATE_URL__ : `${dir}stable/manifest.json`;
}
// TRYING = "número:tentativas" das aberturas com a versão descarregada que ainda
// não chegaram ao 1.º ecrã. Duas seguidas (não só uma, porque a TV pode ter
// sido desligada a meio) = versão má: volta ao app.js do pacote.
const [triedBuild, triedCount] = (get(TRYING) ?? '0:0').split(':').map(Number);
if (triedBuild && triedCount >= 2) {
  set(BAD, String(triedBuild));
  del(TRYING);
  del(CODE);
  del(META);
}

const stored = readMeta();
const useStored = enabled && !!stored && stored.build > __BUILD__ && stored.build !== Number(get(BAD) ?? 0);
const storedCode = useStored ? get(CODE) : null;

const running: RunningInfo =
  stored && storedCode
    ? { build: stored.build, version: stored.version, commit: stored.commit, source: 'update' }
    : { build: __BUILD__, version: __APP_VERSION__, commit: __COMMIT__, source: 'package' };

const listeners = new Set<() => void>();
const api: GiptvUpdate = {
  running,
  status: enabled ? 'idle' : 'disabled',
  pending: null,
  check,
  restart: () => location.reload(),
  channel,
  setChannel(c) {
    channel = c;
    api.channel = c;
    set(CHANNEL, c);
    api.pending = null;
    void check();
  },
  booted: () => del(TRYING),
  onChange(fn) {
    listeners.add(fn);
    return () => listeners.delete(fn);
  },
};
window.giptvUpdate = api;

function setStatus(s: UpdateStatus) {
  api.status = s;
  listeners.forEach((fn) => fn());
}

function start() {
  const s = document.createElement('script');
  if (storedCode) {
    const n = triedBuild === running.build ? triedCount : 0;
    set(TRYING, `${running.build}:${n + 1}`);
    s.text = storedCode;
  } else {
    s.src = './app.js';
  }
  document.head.appendChild(s);
}

async function fetchOk(url: string): Promise<Response> {
  const r = await fetch(url, { cache: 'no-store' });
  if (!r.ok) throw new Error(`HTTP ${r.status}`);
  return r;
}

// Descarregar, verificar (sha512 em JS) e gravar ~1,5 MB prende a TV de 2020
// 1–2 s: só com o comando parado há 15 s (registo da TV, 0.28.x).
let lastKey = 0;
document.addEventListener('keydown', () => (lastKey = Date.now()), true);
const sleep = (ms: number) => new Promise<void>((r) => setTimeout(r, ms));
async function whenIdle(): Promise<void> {
  while (Date.now() - lastKey < 15_000) await sleep(5_000);
  await sleep(0);
}
type Tracer = (step: string, ms: number) => void;
function timedStep<T>(step: string, fn: () => T): T {
  const t0 = performance.now();
  try {
    return fn();
  } finally {
    (window as unknown as { __giptvTrace?: Tracer }).__giptvTrace?.(step, Math.round(performance.now() - t0));
  }
}

let busy: Promise<UpdateStatus> | null = null;
function check(): Promise<UpdateStatus> {
  if (!enabled) return Promise.resolve<UpdateStatus>('disabled');
  if (!busy) busy = doCheck().finally(() => (busy = null));
  return busy;
}

async function doCheck(): Promise<UpdateStatus> {
  setStatus('checking');
  try {
    const url = manifestUrl();
    const sep = url.includes('?') ? '&' : '?';
    const m: UpdateManifest | null = parseManifest(await (await fetchOk(`${url}${sep}t=${Date.now()}`)).json());
    if (!m) throw new Error('manifesto inválido');
    const have = api.pending?.build ?? readMeta()?.build ?? 0;
    if (m.build > running.build && m.shell > SHELL_VERSION) {
      setStatus('reinstall');
      return api.status;
    }
    if (!wanted(m, Math.max(running.build, __BUILD__), have, Number(get(BAD) ?? 0))) {
      setStatus(api.pending ? 'ready' : 'latest');
      return api.status;
    }
    setStatus('downloading');
    await whenIdle();
    const base = url.slice(0, url.lastIndexOf('/') + 1);
    const bytes = new Uint8Array(await (await fetchOk(`${base}${m.file}`)).arrayBuffer());
    if (bytes.length !== m.size) throw new Error('tamanho errado');
    await whenIdle();
    const okSig = timedStep('update.verify', () => ed.verify(b64ToBytes(m.sig), signedMessage(m.build, m.version, bytes), b64ToBytes(__UPDATE_KEY__)));
    if (!okSig) throw new Error('assinatura inválida');
    await whenIdle();
    const code = timedStep('update.decode', () => new TextDecoder().decode(bytes));
    // Apaga a anterior primeiro: o espaço do localStorage é limitado.
    del(CODE);
    del(META);
    if (!timedStep('update.store', () => set(CODE, code))) throw new Error('sem espaço para guardar');
    set(META, JSON.stringify({ build: m.build, version: m.version, commit: m.commit }));
    api.pending = { build: m.build, version: m.version, commit: m.commit };
    setStatus('ready');
  } catch (e) {
    console.warn('[atualização]', e);
    setStatus('error');
  }
  return api.status;
}

start();
if (enabled) {
  // Espera que a app arranque e o 1.º canal abra antes de usar a rede.
  setTimeout(() => void check(), 20_000);
  setInterval(() => void check(), 6 * 3600_000);
}
