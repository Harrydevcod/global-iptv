// Porte de lib/core/epg.dart (guia curto do Xtream) e de lib/tv/mini_guide.dart.
export interface EpgProgram {
  title: string;
  description: string;
  start: Date;
  end: Date;
}

function epoch(v: unknown): Date | null {
  const n = Number(v);
  return Number.isFinite(n) && n > 0 ? new Date(n * 1000) : null;
}

/** Títulos e descrições do Xtream vêm em base64 (UTF-8). */
export function decodeEpgText(v: unknown): string {
  const raw = typeof v === 'string' ? v.trim() : '';
  if (!raw) return '';
  try {
    const bin = atob(raw);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    return new TextDecoder('utf-8').decode(bytes).trim();
  } catch {
    return raw;
  }
}

export function parseShortEpg(data: unknown): EpgProgram[] {
  const rows = data && typeof data === 'object' ? (data as { epg_listings?: unknown }).epg_listings : null;
  if (!Array.isArray(rows)) return [];
  const out: EpgProgram[] = [];
  for (const r of rows) {
    if (!r || typeof r !== 'object') continue;
    const row = r as Record<string, unknown>;
    const start = epoch(row.start_timestamp);
    const end = epoch(row.stop_timestamp ?? row.end_timestamp);
    const title = decodeEpgText(row.title);
    if (!start || !end || end <= start || !title) continue;
    out.push({ title, description: decodeEpgText(row.description), start, end });
  }
  return out.sort((a, b) => a.start.getTime() - b.start.getTime());
}

export function nowAndNext(programs: EpgProgram[], now: Date): [EpgProgram | null, EpgProgram | null] {
  let current: EpgProgram | null = null;
  let next: EpgProgram | null = null;
  for (const p of programs) {
    if (p.start <= now && now < p.end) current = p;
    else if (p.start >= now && !next) next = p;
  }
  if (current) {
    const c = current;
    next = programs.find((p) => p.start >= c.end) ?? null;
  }
  return [current, next];
}

export const progressOf = (p: EpgProgram, now: Date): number =>
  Math.max(0, Math.min(1, (now.getTime() - p.start.getTime()) / (p.end.getTime() - p.start.getTime())));

export const formatTime = (d: Date): string => `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;

/** Guia em memória por canal (15 min), para não pedir a cada zapping. */
const cache = new Map<string, { at: number; programs: EpgProgram[] }>();

const inflight = new Map<string, Promise<EpgProgram[]>>();

/** Guia já guardado e ainda válido (sem pedir nada). */
export function peekEpg(key: string): EpgProgram[] | null {
  const hit = cache.get(key);
  const now = Date.now();
  if (hit && now - hit.at < 15 * 60000 && (!hit.programs.length || hit.programs[hit.programs.length - 1].end.getTime() > now)) {
    return hit.programs;
  }
  return null;
}

export async function cachedEpg(key: string, load: () => Promise<EpgProgram[]>): Promise<EpgProgram[]> {
  const hit = peekEpg(key);
  if (hit) return hit;
  const running = inflight.get(key);
  if (running) return running;
  const p = load()
    .then((programs) => {
      cache.set(key, { at: Date.now(), programs });
      return programs;
    })
    .finally(() => inflight.delete(key));
  inflight.set(key, p);
  return p;
}

/** Esquece os guias guardados (ex.: chegou um guia XMLTV novo). */
export function clearEpgCache(): void {
  cache.clear();
}
