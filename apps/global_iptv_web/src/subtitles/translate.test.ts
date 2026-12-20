import { describe, expect, it } from 'vitest';
import { SubtitleTranslator, engines, parseTranslatedBatch } from './translate';
import type { Fetcher } from './online';

const ok = (content: string) => ({ status: 200, bytes: async () => new TextEncoder().encode(JSON.stringify({ choices: [{ message: { content } }] })) });

describe('tradução de legendas', () => {
  it('lê o array mesmo com ```json à volta', () => {
    expect(parseTranslatedBatch('```json\n["a","b"]\n```', 2)).toEqual(['a', 'b']);
    expect(parseTranslatedBatch('["a"]', 2)).toBeNull();
  });

  it('mantém os tempos e divide lotes que a IA estraga', async () => {
    let calls = 0;
    const http: Fetcher = async (_u, init) => {
      calls++;
      const lines = JSON.parse(JSON.parse(init!.body!).messages[1].content) as string[];
      // Primeiro pedido com 2 linhas vem estragado; depois traduz uma a uma.
      if (lines.length === 2) return ok('não sei');
      return ok(JSON.stringify(lines.map((l) => `PT:${l}`)));
    };
    const t = new SubtitleTranslator(engines.groq, 'k', http, 2, 0);
    const out = await t.translate([
      { start: 1, end: 2, text: 'Hello' },
      { start: 3, end: 4, text: 'World' },
    ]);
    expect(out).toEqual([
      { start: 1, end: 2, text: 'PT:Hello' },
      { start: 3, end: 4, text: 'PT:World' },
    ]);
    expect(calls).toBe(3);
  });

  it('chave recusada dá mensagem clara', async () => {
    const t = new SubtitleTranslator(engines.gemini, 'k', async () => ({ status: 401, bytes: async () => new Uint8Array() }), 40, 0);
    await expect(t.translate([{ start: 0, end: 1, text: 'x' }])).rejects.toThrow('recusou a chave');
  });
});
