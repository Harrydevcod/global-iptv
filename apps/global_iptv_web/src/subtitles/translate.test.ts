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
      if (b.model === 'gemini-3.5-flash-lite') return bad('model not found', 404);
      return ok('["PT"]');
    };
    const t = new SubtitleTranslator(engines.gemini, 'k', http, 25, 0);
    const out = await t.translate([{ start: 0, end: 1, text: 'x' }]);
    expect(out[0].text).toBe('PT');
    expect(bodies).toEqual([
      { model: 'gemini-3.5-flash-lite', effort: 'low' },
      { model: 'gemini-3.5-flash-lite', effort: undefined },
      { model: 'gemini-3.1-flash-lite', effort: undefined },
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

  it('segue o modelo que o serviço sugere e só avança uma vez com lotes em paralelo', async () => {
    const used: string[] = [];
    const http: Fetcher = async (_u, init) => {
      const b = JSON.parse(init!.body!);
      used.push(b.model);
      if (b.model === 'gemini-3.5-flash-lite') {
        await new Promise((r) => setTimeout(r, 5));
        return { status: 404, bytes: async () => new TextEncoder().encode(JSON.stringify({ error: { message: 'This model models/gemini-3.5-flash-lite is no longer available. Please use models/gemini-9-lite.' } })) };
      }
      const lines = JSON.parse(b.messages[1].content) as string[];
      return ok(JSON.stringify(lines.map((l) => `PT:${l}`)));
    };
    const t = new SubtitleTranslator(engines.gemini, 'k', http, 1, 0, 3);
    const out = await t.translate(['a', 'b', 'c'].map((text, i) => ({ start: i, end: i + 1, text })));
    expect(out.map((c) => c.text)).toEqual(['PT:a', 'PT:b', 'PT:c']);
    expect(t.model).toBe('gemini-9-lite');
    expect(used.filter((m) => m !== 'gemini-3.5-flash-lite').every((m) => m === 'gemini-9-lite')).toBe(true);
  });

  it('ao primeiro limite (429) passa a um lote de cada vez', async () => {
    let active = 0;
    const atStart: number[] = [];
    let limited = false;
    const http: Fetcher = async (_u, init) => {
      active++;
      atStart.push(active);
      await new Promise((r) => setTimeout(r, 5));
      active--;
      if (!limited) {
        limited = true;
        return { status: 429, bytes: async () => new Uint8Array() };
      }
      const lines = JSON.parse(JSON.parse(init!.body!).messages[1].content) as string[];
      return ok(JSON.stringify(lines.map((l) => `PT:${l}`)));
    };
    const t = new SubtitleTranslator(engines.groq, 'k', http, 1, 0, 3);
    const out = await t.translate(Array.from({ length: 9 }, (_, i) => ({ start: i, end: i + 1, text: 'x' + i })));
    expect(out.every((c) => c.text.startsWith('PT:'))).toBe(true);
    // Os 3 primeiros iam juntos; depois do 429 só vai um de cada vez.
    expect(atStart.slice(0, 3)).toEqual([1, 2, 3]);
    expect(atStart.slice(5).every((n) => n === 1)).toBe(true);
  });
});
