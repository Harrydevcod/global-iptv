import { describe, expect, it } from 'vitest';
import { AiTimeout, SubtitleTranslator, engines, parseTranslatedBatch } from './translate';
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

  it('lote que demora parte-se em dois e o Gemini pede pouco raciocínio', async () => {
    const seen: { n: number; effort?: string }[] = [];
    const http: Fetcher = async (_u, init) => {
      const b = JSON.parse(init!.body!);
      const lines = JSON.parse(b.messages[1].content) as string[];
      seen.push({ n: lines.length, effort: b.reasoning_effort });
      if (lines.length > 2) throw new AiTimeout('lento');
      return ok(JSON.stringify(lines.map((l) => `PT:${l}`)));
    };
    const t = new SubtitleTranslator(engines.gemini, 'k', http, 4, 0);
    const out = await t.translate(['a', 'b', 'c', 'd'].map((text, i) => ({ start: i, end: i + 1, text })));
    expect(out.map((c) => c.text)).toEqual(['PT:a', 'PT:b', 'PT:c', 'PT:d']);
    expect(seen.map((s) => s.n)).toEqual([4, 2, 2]);
    expect(seen[0].effort).toBe('low');
  });

  it('400 ao reasoning_effort repete sem ele; modelo inexistente passa ao seguinte', async () => {
    const bodies: { model: string; effort?: string }[] = [];
    const bad = (msg: string, status = 400) => ({ status, bytes: async () => new TextEncoder().encode(JSON.stringify({ error: { message: msg } })) });
    const http: Fetcher = async (_u, init) => {
      const b = JSON.parse(init!.body!);
      bodies.push({ model: b.model, effort: b.reasoning_effort });
      if (b.reasoning_effort) return bad('Unknown name "reasoning_effort"');
      if (b.model === 'gemini-2.5-flash-lite') return bad('model not found', 404);
      return ok('["PT"]');
    };
    const t = new SubtitleTranslator(engines.gemini, 'k', http, 25, 0);
    const out = await t.translate([{ start: 0, end: 1, text: 'x' }]);
    expect(out[0].text).toBe('PT');
    expect(bodies).toEqual([
      { model: 'gemini-2.5-flash-lite', effort: 'low' },
      { model: 'gemini-2.5-flash-lite', effort: undefined },
      { model: 'gemini-flash-lite-latest', effort: undefined },
    ]);
  });

  it('Gemini com chave inválida (400) diz que recusou a chave', async () => {
    const http: Fetcher = async () => ({ status: 400, bytes: async () => new TextEncoder().encode(JSON.stringify([{ error: { message: 'API key not valid. Please pass a valid API key.' } }])) });
    const t = new SubtitleTranslator(engines.gemini, 'k', http, 25, 0);
    await expect(t.translate([{ start: 0, end: 1, text: 'x' }])).rejects.toThrow('recusou a chave');
  });

  it('cada lote pronto é entregue logo (para entrar no vídeo)', async () => {
    const http: Fetcher = async (_u, init) => {
      const lines = JSON.parse(JSON.parse(init!.body!).messages[1].content) as string[];
      return ok(JSON.stringify(lines.map((l) => `PT:${l}`)));
    };
    const t = new SubtitleTranslator(engines.groq, 'k', http, 2, 0);
    const got: [number, string[]][] = [];
    t.onBatch = (from, texts) => got.push([from, texts]);
    await t.translate(['a', 'b', 'c'].map((text, i) => ({ start: i, end: i + 1, text })));
    expect(got).toEqual([[0, ['PT:a', 'PT:b']], [2, ['PT:c']]]);
  });
});
