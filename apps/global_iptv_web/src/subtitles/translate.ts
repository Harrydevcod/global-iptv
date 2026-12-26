// Tradução de legendas por IA (lib/subtitles/subtitle_translate.dart): Gemini ou Groq,
// API compatível com OpenAI, chave grátis do próprio cliente.
import { tr } from '../i18n';
import { SubtitleError, type Fetcher } from './online';
import type { Cue } from './parse';

export interface AiEngine {
  id: 'gemini' | 'groq';
  name: string;
  endpoint: string;
  model: string;
  /** Modelos de recurso quando o principal desaparece ou não responde (igual à app PC/Android). */
  fallbackModels: string[];
}

/** Falas por pedido e pedidos ao mesmo tempo, por motor (igual à app PC/Android 0.44.3). */
export const enginePace: Record<AiEngine['id'], { batch: number; parallel: number }> = {
  gemini: { batch: 80, parallel: 4 },
  groq: { batch: 25, parallel: 1 },
};

export const engines: Record<AiEngine['id'], AiEngine> = {
  gemini: { id: 'gemini', name: 'Google Gemini', endpoint: 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions', model: 'gemini-3.5-flash-lite', fallbackModels: ['gemini-3.1-flash-lite', 'gemini-flash-lite-latest', 'gemini-2.5-flash-lite'] },
  groq: { id: 'groq', name: 'Groq', endpoint: 'https://api.groq.com/openai/v1/chat/completions', model: 'openai/gpt-oss-20b', fallbackModels: ['openai/gpt-oss-120b', 'qwen/qwen3.8-27b'] },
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

/** A IA não respondeu a tempo: o lote parte-se em dois. */
export class AiTimeout extends SubtitleError {}

/** A IA pode levar mais de 25 s por lote: espera até 90 s e depois desiste desse pedido. */
export function slowFetcher(ms = 90_000): Fetcher {
  return async (url, init) => {
    const ctl = typeof AbortController !== 'undefined' ? new AbortController() : null;
    let timedOut = false;
    const timer = setTimeout(() => {
      timedOut = true;
      ctl?.abort();
    }, ms);
    try {
      const r = await fetch(url, { method: init?.method ?? 'GET', headers: init?.headers, body: init?.body, signal: ctl?.signal });
      const buf = new Uint8Array(await r.arrayBuffer());
      return { status: r.status, bytes: async () => buf };
    } catch (e) {
      if (timedOut) throw new AiTimeout(tr('O serviço demorou a responder.'));
      throw e;
    } finally {
      clearTimeout(timer);
    }
  };
}

/** error.message das APIs compatíveis com OpenAI, curto. */
function errorText(bytes: Uint8Array): string {
  try {
    const d = JSON.parse(new TextDecoder().decode(bytes)) as { error?: { message?: string } } | { error?: { message?: string } }[];
    const e = Array.isArray(d) ? d[0]?.error : d.error;
    return String(e?.message ?? '').replace(/\s+/g, ' ').trim().slice(0, 160);
  } catch {
    return '';
  }
}

/**
 * Traduz em lotes, mantendo os tempos. Lotes que a IA devolva mal são
 * divididos ao meio; se mesmo assim falharem, ficam no original.
 */
export class SubtitleTranslator {
  private cancelled = false;
  /** Cada lote pronto: posição da 1.ª fala e os textos traduzidos (entram logo no vídeo). */
  onBatch?: (from: number, texts: string[]) => void;
  /** À espera do limite grátis: segundos até tentar outra vez. */
  onWait?: (seconds: number) => void;
  private readonly models: string[];
  private modelIndex = 0;
  /** Lotes ao mesmo tempo agora (desce para 1 ao primeiro limite grátis). */
  private lanes: number;
  // O Gemini "pensa" muito por omissão e passava o tempo limite: pede-se pouco.
  private thinkLess: boolean;
  constructor(
    private readonly engine: AiEngine,
    private readonly key: string,
    private readonly http: Fetcher = slowFetcher(),
    private readonly batchSize = 20,
    private readonly retryWait = 20_000,
    private readonly parallel = 3,
  ) {
    this.models = [engine.model, ...engine.fallbackModels];
    this.lanes = parallel;
    this.thinkLess = engine.id === 'gemini';
  }

  cancel(): void {
    this.cancelled = true;
  }

  async translate(cues: Cue[], target = 'português de Portugal', onProgress?: (done: number, total: number) => void): Promise<Cue[]> {
    // Até [parallel] lotes ao mesmo tempo (como a app PC/Android): cada um
    // entra no vídeo mal fica pronto, pela sua posição.
    const out: string[] = cues.map((c) => c.text);
    const starts: number[] = [];
    for (let i = 0; i < cues.length; i += this.batchSize) starts.push(i);
    let next = 0;
    let done = 0;
    // Um lote falhou: não começa outros, mas os que já vão a caminho
    // terminam e entram (ficam guardados para a próxima tentativa).
    let failure: unknown = null;
    const run = async (lane: number) => {
      while (next < starts.length && !this.cancelled && failure === null && lane < this.lanes) {
        const i = starts[next++];
        let texts: string[];
        try {
          texts = await this.batch(cues.slice(i, i + this.batchSize).map((c) => c.text), target);
        } catch (e) {
          if (failure === null) failure = e;
          return;
        }
        if (this.cancelled) return;
        texts.forEach((t, k) => (out[i + k] = t));
        this.onBatch?.(i, texts);
        done += texts.length;
        onProgress?.(done, cues.length);
      }
    };
    await Promise.all(Array.from({ length: Math.min(this.parallel, starts.length) }, (_, lane) => run(lane)));
    if (failure !== null) throw failure;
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

  /**
   * O modelo [used] foi recusado: passa ao seguinte, ou ao que o próprio
   * serviço sugere ("use models/x"). Com vários lotes ao mesmo tempo, só o
   * primeiro a falhar com o modelo em uso avança a lista.
   */
  private nextModel(used: string, detail: string): boolean {
    if (used !== this.models[this.modelIndex]) return true;
    const hint = /use models\/([A-Za-z0-9.-]+)/.exec(detail)?.[1]?.replace(/\.$/, '');
    if (hint && !this.models.includes(hint)) this.models.splice(this.modelIndex + 1, 0, hint);
    if (this.modelIndex >= this.models.length - 1) return false;
    this.modelIndex++;
    return true;
  }

  /** Modelo em uso (para testes e para o ecrã). */
  get model(): string {
    return this.models[this.modelIndex];
  }

  private async ask(lines: string[], target: string): Promise<string[] | null> {
    const system =
      `És um tradutor profissional de legendas. Traduz cada elemento do array JSON para ${target}, natural e curto como uma legenda. ` +
      `Mantém quebras de linha (\\n) e etiquetas como <i>. Não juntes nem separes elementos. ` +
      `Responde só com um array JSON com ${lines.length} textos, pela mesma ordem.`;
    for (let attempt = 0; attempt < 5; attempt++) {
      if (this.cancelled) return lines;
      const used = this.models[this.modelIndex];
      const body = JSON.stringify({
        model: used,
        temperature: 0.2,
        messages: [
          { role: 'system', content: system },
          { role: 'user', content: JSON.stringify(lines) },
        ],
        ...(this.thinkLess ? { reasoning_effort: 'low' } : {}),
      });
      let r: Awaited<ReturnType<Fetcher>>;
      try {
        r = await this.http(this.engine.endpoint, {
          method: 'POST',
          headers: { Authorization: `Bearer ${this.key.trim()}`, 'Content-Type': 'application/json' },
          body,
        });
      } catch (e) {
        if (!(e instanceof AiTimeout)) throw e;
        // Lote grande demais para o tempo: parte em dois; com uma linha, outro modelo.
        if (lines.length > 1) return null;
        if (this.nextModel(used, '')) continue;
        throw e;
      }
      if (r.status === 401 || r.status === 403) throw new SubtitleError(tr('{0} recusou a chave. Confirme-a em Definições.', this.engine.name));
      if (r.status === 429 || r.status >= 500) {
        // Limite grátis por minuto: um lote de cada vez e esperas maiores.
        if (r.status === 429) this.lanes = 1;
        const wait = this.retryWait * (attempt + 1);
        this.onWait?.(Math.round(wait / 1000));
        await sleep(wait);
        continue;
      }
      const bytes = await r.bytes();
      if (r.status !== 200) {
        const detail = errorText(bytes);
        // O Gemini responde 400 (não 401) a uma chave inválida.
        if (r.status === 400 && /api[ _]?key/i.test(detail)) throw new SubtitleError(tr('{0} recusou a chave. Confirme-a em Definições.', this.engine.name));
        // Modelo que não aceita reasoning_effort: repete sem ele.
        if (r.status === 400 && this.thinkLess) {
          this.thinkLess = false;
          attempt--;
          continue;
        }
        if ((r.status === 404 || (r.status === 400 && /model/i.test(detail))) && this.nextModel(used, detail)) {
          attempt--;
          continue;
        }
        throw new SubtitleError(detail ? tr('{0} respondeu {1}: {2}', this.engine.name, r.status, detail) : tr('{0} respondeu {1}.', this.engine.name, r.status));
      }
      let content = '';
      try {
        const data = JSON.parse(new TextDecoder().decode(bytes)) as { choices?: { message?: { content?: string } }[] };
        content = data.choices?.[0]?.message?.content ?? '';
      } catch {
        return null;
      }
      return parseTranslatedBatch(content, lines.length);
    }
    throw new SubtitleError(tr('{0} está ocupado (limite grátis). Tente daqui a pouco.', this.engine.name));
  }
}
