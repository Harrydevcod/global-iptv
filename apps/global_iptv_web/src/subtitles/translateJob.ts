// Tradução de legendas em segundo plano: cada lote traduzido entra logo no
// vídeo, o progresso fica à vista no leitor e o resultado fica guardado na TV
// (por legenda e língua) para não voltar a traduzir.
import { sha256 } from '@noble/hashes/sha2.js';
import { deleteList, readList, writeList } from '../core/catalogStore';
import { video } from '../player';
import { tr } from '../i18n';
import { describeError } from './online';
import type { Cue } from './parse';
import { SubtitleTranslator, enginePace, type AiEngine } from './translate';

export interface JobState {
  running: boolean;
  done: number;
  total: number;
  /** Texto curto para o ecrã (a esperar pelo limite grátis, erro, pronto…). */
  note: string;
  error: string;
}

const INDEX = 'giptv.subtr';
const MAX_SAVED = 40;

let state: JobState = { running: false, done: 0, total: 0, note: '', error: '' };
let worker: SubtitleTranslator | null = null;
const listeners = new Set<(s: JobState) => void>();

function set(p: Partial<JobState>): void {
  state = { ...state, ...p };
  listeners.forEach((f) => f(state));
}

export const translateJob = {
  get: (): JobState => state,
  subscribe(f: (s: JobState) => void): () => void {
    listeners.add(f);
    return () => listeners.delete(f);
  },
  cancel(): void {
    worker?.cancel();
    worker = null;
    set({ running: false, note: '' });
  },
  clear(): void {
    if (!state.running) set({ done: 0, total: 0, note: '', error: '' });
  },
};

/** Chave da tradução: o texto original da legenda + a língua de destino. */
export function cacheKey(cues: Cue[], target: string): string {
  const h = sha256(new TextEncoder().encode(target + '\u0001' + cues.map((c) => `${c.start}|${c.text}`).join('\u0002')));
  return 'subtr|' + Array.from(h.slice(0, 12), (b) => b.toString(16).padStart(2, '0')).join('');
}

function remember(key: string): void {
  let list: string[] = [];
  try {
    list = JSON.parse(localStorage.getItem(INDEX) ?? '[]') as string[];
  } catch {
    list = [];
  }
  list = [key, ...list.filter((k) => k !== key)];
  for (const old of list.slice(MAX_SAVED)) void deleteList(old);
  try {
    localStorage.setItem(INDEX, JSON.stringify(list.slice(0, MAX_SAVED)));
  } catch {
    /* sem espaço */
  }
}

/**
 * Traduz a legenda de ficheiro que está no vídeo. Se já foi traduzida antes,
 * usa a cópia guardada na hora. Cada lote substitui logo as falas no vídeo.
 */
export async function startTranslation(engine: AiEngine, key: string, target: string, suffix: string): Promise<void> {
  const original = video.externalCues();
  const label = video.state.external ?? '';
  if (!original || state.running) return;
  const base = label.replace(/ \((PT|EN)\)$/, '');
  const ck = cacheKey(original, target);
  const saved = await readList<string[]>(ck);
  if (saved && saved.length === original.length) {
    video.setExternal(original.map((c, i) => ({ ...c, text: saved[i] })), `${base} (${suffix})`);
    remember(ck);
    set({ running: false, done: original.length, total: original.length, note: tr('Legenda traduzida (guardada na TV).'), error: '' });
    return;
  }
  // Cópia que o vídeo passa a usar; cada lote traduzido muda-a no sítio.
  // O que já foi traduzido numa tentativa anterior (falhada ou cancelada)
  // fica guardado e não se volta a pedir.
  const pk = 'part|' + ck;
  const part = await readList<{ texts: string[]; done: number[] }>(pk).catch(() => null);
  const live = original.map((c) => ({ ...c }));
  const done = new Set<number>();
  if (part && part.texts.length === original.length) {
    for (const i of part.done) {
      if (live[i]) {
        live[i].text = part.texts[i];
        done.add(i);
      }
    }
  }
  const todo = original.map((_, i) => i).filter((i) => !done.has(i));
  video.setExternal(live, `${base} (${suffix}…)`);
  const still = () => video.externalCues() === live;
  remember(pk);
  const savePart = () => writeList(pk, { texts: live.map((c) => c.text), done: [...done] }).catch(() => undefined);
  worker = new SubtitleTranslator(engine, key, undefined, enginePace[engine.id].batch, undefined, enginePace[engine.id].parallel);
  const w = worker;
  w.onBatch = (from, texts) => {
    if (!still()) return w.cancel();
    texts.forEach((t, k) => {
      const i = todo[from + k];
      if (i !== undefined && live[i]) {
        live[i].text = t;
        done.add(i);
      }
    });
    void savePart();
  };
  w.onWait = (s) => set({ note: tr('{0} pediu uma pausa (limite grátis). A continuar daqui a {1} s…', engine.name, s) });
  set({ running: true, done: done.size, total: original.length, note: '', error: '' });
  try {
    await w.translate(todo.map((i) => original[i]), target, () => set({ done: done.size, total: original.length, note: '' }));
    if (worker !== w) throw new Error('cancelada');
    await writeList(ck, live.map((c) => c.text));
    void deleteList(pk);
    remember(ck);
    if (still()) video.setExternal(live, `${base} (${suffix})`);
    set({ running: false, done: original.length, note: tr('Legenda traduzida e guardada.') });
  } catch (e) {
    // Falhou ou foi cancelada: volta à legenda original (a parte traduzida
    // fica guardada para a próxima vez).
    await savePart();
    if (still()) video.setExternal(original, label);
    if (worker !== w) return;
    set({ running: false, error: describeError(e), note: done.size ? tr('{0} de {1} falas já traduzidas ficaram guardadas.', done.size, original.length) : '' });
  } finally {
    if (worker === w) worker = null;
  }
}

/** Língua de destino da app (a mesma que o botão "Traduzir" usa). */
export const appTarget = (en: boolean): { target: string; suffix: string } => (en ? { target: 'English', suffix: 'EN' } : { target: 'português de Portugal', suffix: 'PT' });

/**
 * Põe a legenda no vídeo; se esta legenda já foi traduzida antes para a
 * língua da app, usa logo a tradução guardada.
 */
export async function showSubtitle(cues: Cue[], label: string, en: boolean): Promise<void> {
  video.setExternal(cues, label);
  const { target, suffix } = appTarget(en);
  const ck = cacheKey(cues, target);
  const saved = await readList<string[]>(ck).catch(() => null);
  if (!saved || saved.length !== cues.length || video.externalCues() !== cues) return;
  video.setExternal(cues.map((c, i) => ({ ...c, text: saved[i] })), `${label} (${suffix})`);
  remember(ck);
  set({ running: false, done: cues.length, total: cues.length, note: tr('Usada a tradução guardada na TV.'), error: '' });
}
