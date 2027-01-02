// Novidades por versão (CHANGELOG.md da app, incluído no código).
import raw from '../../CHANGELOG.md?raw';

export interface Release {
  version: string;
  notes: string[];
}

export function parseChangelog(text: string): Release[] {
  const out: Release[] = [];
  for (const line of text.split(/\r?\n/)) {
    const h = line.match(/^##\s+(\d+\.\d+\.\d+)/);
    if (h) out.push({ version: h[1], notes: [] });
    else if (out.length && /^\s*-\s+/.test(line)) out[out.length - 1].notes.push(line.replace(/^\s*-\s+/, '').trim());
  }
  return out;
}

export const releases: Release[] = parseChangelog(raw);

const num = (v: string) => v.split('.').map(Number);
/** a > b em versões x.y.z. */
export function newer(a: string, b: string): boolean {
  const x = num(a);
  const y = num(b);
  for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) > (y[i] || 0);
  return false;
}

/** Versões depois de [seen] até [current] (inclusive), mais nova primeiro. */
export function releasesSince(seen: string, current: string, list = releases): Release[] {
  return list.filter((r) => newer(r.version, seen) && !newer(r.version, current));
}
