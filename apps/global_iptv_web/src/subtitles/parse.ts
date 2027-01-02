// Legendas em ficheiro (.srt / .vtt), como lib/subtitles/subtitle_file.dart da app Flutter.

export interface Cue {
  /** ms */
  start: number;
  end: number;
  text: string;
}

const time = /(?:(\d+):)?(\d{1,2}):(\d{2})[,.](\d{1,3})/;

function ms(s: string): number | null {
  const m = time.exec(s);
  if (!m) return null;
  const frac = Number(m[4].padEnd(3, '0'));
  return ((Number(m[1] ?? 0) * 60 + Number(m[2])) * 60 + Number(m[3])) * 1000 + frac;
}

/** Lê SRT ou WebVTT. Ignora blocos estragados em vez de falhar o ficheiro todo. */
export function parseSubtitles(raw: string): Cue[] {
  const text = raw.replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n');
  const cues: Cue[] = [];
  for (const block of text.split(/\n{2,}/)) {
    const lines = block.split('\n').filter((l, i) => i > 0 || l.trim() !== '');
    const at = lines.findIndex((l) => l.includes('-->'));
    if (at < 0) continue;
    const [a, b] = lines[at].split('-->');
    const start = ms(a);
    const end = ms(b ?? '');
    if (start === null || end === null || end <= start) continue;
    const body = lines
      .slice(at + 1)
      .join('\n')
      .replace(/<[^>]+>/g, '')
      .replace(/\{\\[^}]*\}/g, '')
      .trim();
    if (body) cues.push({ start, end, text: body });
  }
  return cues.sort((x, y) => x.start - y.start);
}

/** Texto em [t] ms (vários cues ao mesmo tempo ficam em linhas). */
export function cueAt(cues: Cue[], t: number): string | null {
  // Busca binária pelo último cue que começa antes de t.
  let lo = 0;
  let hi = cues.length - 1;
  let last = -1;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    if (cues[mid].start <= t) {
      last = mid;
      lo = mid + 1;
    } else hi = mid - 1;
  }
  const out: string[] = [];
  for (let i = last; i >= 0 && i > last - 5; i--) if (cues[i].end >= t) out.unshift(cues[i].text);
  return out.length ? out.join('\n') : null;
}

/** UTF-8 se for válido; senão Windows-1252 (muitas legendas PT/BR antigas). */
export function decodeSubtitle(bytes: Uint8Array): string {
  try {
    return new TextDecoder('utf-8', { fatal: true }).decode(bytes);
  } catch {
    return new TextDecoder('windows-1252').decode(bytes);
  }
}

export const subtitleExt = /\.(srt|vtt)$/i;

function words(s: string): string[] {
  return s
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/\.(srt|vtt)$/, '')
    .split(/[^a-z0-9]+/)
    .filter((w) => w.length > 1 && !/^(19|20)\d\d$/.test(w));
}

/** Quanto o nome do ficheiro (com a pasta) se parece com o título. 0 = nada. */
export function matchScore(path: string, title: string): number {
  const want = words(title);
  if (!want.length) return 0;
  const have = new Set(words(path));
  const hit = want.filter((w) => have.has(w)).length;
  return hit / want.length;
}
