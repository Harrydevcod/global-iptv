// Tradução de legendas por IA (lib/subtitles/subtitle_translate.dart): Gemini ou Groq,
// API compatível com OpenAI, chave grátis do próprio cliente.
import { tr } from '../i18n';
import { defaultFetcher, SubtitleError, type Fetcher } from './online';
import type { Cue } from './parse';

export interface AiEngine {
  id: 'gemini' | 'groq';
  name: string;
  endpoint: string;
  model: string;
}

export const engines: Record<AiEngine['id'], AiEngine> = {
  gemini: { id: 'gemini', name: 'Google Gemini', endpoint: 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions', model: 'gemini-2.5-flash' },
  groq: { id: 'groq', name: 'Groq', endpoint: 'https://api.groq.com/openai/v1/chat/completions', model: 'openai/gpt-oss-20b' },
};

/** Lê o array JSON da resposta (aceita ```json … ``` à volta). */
export function parseTranslatedBatch(content: string, expected: number): string[] | null {
  const start = content.indexOf('[');
  const end = content.lastIndexOf(']');
  if (start < 0 || end <= start) return null;
  try {
    const data = JSON.parse(content.slice(start, end + 1)) as unknown;
    if (!Array.isArray(data) || data.length !== expected) return null;
    return data.map((x) => String(x));
  } catch {
    return null;
  }
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

/**
 * Traduz em lotes, mantendo os tempos. Lotes que a IA devolva mal são
 * divididos ao meio; se mesmo assim falharem, ficam no original.
 */
export class SubtitleTranslator {
  private cancelled = false;
  constructor(
    private readonly engine: AiEngine,
    private readonly key: string,
    private readonly http: Fetcher = defaultFetcher,
    private readonly batchSize = 40,
    private readonly retryWait = 20_000,
  ) {}

  cancel(): void {
    this.cancelled = true;
  }

  async translate(cues: Cue[], target = 'português de Portugal', onProgress?: (done: number, total: number) => void): Promise<Cue[]> {
    const out: string[] = [];
    for (let i = 0; i < cues.length && !this.cancelled; i += this.batchSize) {
      out.push(...(await this.batch(cues.slice(i, i + this.batchSize).map((c) => c.text), target)));
      onProgress?.(out.length, cues.length);
    }
    if (this.cancelled) throw new SubtitleError(tr('Tradução cancelada.'));
    return cues.map((c, i) => ({ ...c, text: out[i] ?? c.text }));
  }

  private async batch(lines: string[], target: string): Promise<string[]> {
    const r = await this.ask(lines, target);
    if (r) return r;
    if (lines.length === 1) return lines;
    const half = lines.length >> 1;
    return [...(await this.batch(lines.slice(0, half), target)), ...(await this.batch(lines.slice(half), target))];
  }

  private async ask(lines: string[], target: string): Promise<string[] | null> {
    const body = JSON.stringify({
      model: this.engine.model,
      temperature: 0.2,
      messages: [
        {
          role: 'system',
          content:
            `És um tradutor profissional de legendas. Traduz cada elemento do array JSON para ${target}, natural e curto como uma legenda. ` +
            `Mantém quebras de linha (\\n) e etiquetas como <i>. Não juntes nem separes elementos. ` +
            `Responde só com um array JSON com ${lines.length} textos, pela mesma ordem.`,
        },
        { role: 'user', content: JSON.stringify(lines) },
      ],
    });
    for (let attempt = 0; attempt < 3; attempt++) {
      if (this.cancelled) return lines;
      const r = await this.http(this.engine.endpoint, {
        method: 'POST',
        headers: { Authorization: `Bearer ${this.key.trim()}`, 'Content-Type': 'application/json' },
        body,
      });
      if (r.status === 401 || r.status === 403) throw new SubtitleError(tr('{0} recusou a chave. Confirme-a em Definições.', this.engine.name));
      if (r.status === 429 || r.status >= 500) {
        await sleep(this.retryWait * (attempt + 1));
        continue;
      }
      if (r.status !== 200) throw new SubtitleError(tr('{0} respondeu {1}.', this.engine.name, r.status));
      let content = '';
      try {
        const data = JSON.parse(new TextDecoder().decode(await r.bytes())) as { choices?: { message?: { content?: string } }[] };
        content = data.choices?.[0]?.message?.content ?? '';
      } catch {
        return null;
      }
      return parseTranslatedBatch(content, lines.length);
    }
    throw new SubtitleError(tr('{0} está ocupado (limite grátis). Tente daqui a pouco.', this.engine.name));
  }
}
