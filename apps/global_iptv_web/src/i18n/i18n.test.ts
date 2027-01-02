import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { hasTranslation, setLang, tr } from './index';

// Todas as frases tr('…') do código têm tradução inglesa (en.flutter.json ou en.web.ts).
function files(dir: string): string[] {
  return readdirSync(dir).flatMap((f) => {
    const p = join(dir, f);
    if (statSync(p).isDirectory()) return files(p);
    return /\.tsx?$/.test(f) && !/\.test\.ts$/.test(f) ? [p] : [];
  });
}

export function usedKeys(): string[] {
  const keys = new Set<string>();
  for (const f of files(join(__dirname, '..'))) {
    const src = readFileSync(f, 'utf8');
    for (const m of src.matchAll(/\btr\('((?:[^'\\]|\\.)*)'/g)) keys.add(m[1].replace(/\\'/g, "'"));
  }
  return [...keys].sort();
}

describe('idioma', () => {
  it('todas as frases têm inglês', () => {
    expect(usedKeys().filter((k) => !hasTranslation(k))).toEqual([]);
  });

  it('troca {0} e volta ao português', () => {
    setLang('en');
    expect(tr('Temporada {0}', 2)).toBe('Season 2');
    setLang('pt');
    expect(tr('Temporada {0}', 2)).toBe('Temporada 2');
  });
});
