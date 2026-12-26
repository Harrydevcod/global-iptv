// Resumo "até onde viu" com IA (ideia do X-Ray Recaps da Prime Video): usa a
// chave Gemini/Groq das legendas. Só conta o que já aconteceu nos episódios
// vistos, para não estragar surpresas. Guarda cada resumo nesta TV.
import { defaultFetcher, loadSubtitleSettings, type Fetcher } from '../subtitles/online';
import { engines } from '../subtitles/translate';
import { episodeTitle } from './episodeTitle';
import type { VodItem } from './xtream';

export interface RecapRequest {
  series: Pick<VodItem, 'id' | 'name' | 'year'> & { plot?: string };
  /** Episódios já vistos, por ordem (o último é onde parou). */
  watched: readonly Pick<VodItem, 'name' | 'episode' | 'plot'>[];
  /** Rótulo do ponto onde parou, ex. "T2 E3". */
  upTo: string;
  language: string;
}

const MAX_EPISODES = 30;

export function recapMessages(r: RecapRequest): { role: 'system' | 'user'; content: string }[] {
  const eps = r.watched.slice(-MAX_EPISODES).map((e, i) => {
    const t = episodeTitle(e.name, r.series.name, e.episode || i + 1);
    const p = (e.plot ?? '').replace(/\s+/g, ' ').trim().slice(0, 300);
    return `- ${t}${p ? `: ${p}` : ''}`;
  });
  return [
    {
      role: 'system',
      content:
        `És o assistente de uma app de TV. Escreve em ${r.language} um resumo do que aconteceu na série até ao ponto indicado, ` +
        'para quem volta a ver depois de uma pausa. Máximo 120 palavras, 2 parágrafos curtos, sem listas nem títulos. ' +
        'NUNCA contes nada que aconteça depois desse ponto. Usa as sinopses dadas; se conheceres a série podes completar, ' +
        'mas se não tiveres a certeza não inventes nomes nem acontecimentos.',
    },
    {
      role: 'user',
      content: [
        `Série: ${r.series.name}${r.series.year ? ` (${r.series.year})` : ''}`,
        r.series.plot ? `Sinopse: ${r.series.plot.slice(0, 500)}` : '',
        `Parou em: ${r.upTo}`,
        eps.length ? `Episódios vistos:\n${eps.join('\n')}` : '',
      ]
        .filter(Boolean)
        .join('\n'),
    },
  ];
}

const cacheKey = (r: RecapRequest) => `giptv.recap.${r.series.id}.${r.upTo}.${r.language}`;

export const hasAiKey = (): boolean => !!loadSubtitleSettings().aiKey.trim();

export function cachedRecap(r: RecapRequest): string | null {
  try {
    return localStorage.getItem(cacheKey(r));
  } catch {
    return null;
  }
}

/** Pede o resumo à IA. Lança Error com texto para mostrar se falhar. */
export async function fetchRecap(r: RecapRequest, http: Fetcher = defaultFetcher): Promise<string> {
  const hit = cachedRecap(r);
  if (hit) return hit;
  const s = loadSubtitleSettings();
  if (!s.aiKey.trim()) throw new Error('sem-chave');
  const engine = engines[s.aiEngine];
  const res = await http(engine.endpoint, {
    method: 'POST',
    headers: { Authorization: `Bearer ${s.aiKey.trim()}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ model: engine.model, temperature: 0.3, messages: recapMessages(r) }),
  });
  if (res.status !== 200) throw new Error(`IA ${res.status}`);
  const data = JSON.parse(new TextDecoder().decode(await res.bytes())) as { choices?: { message?: { content?: string } }[] };
  const text = (data.choices?.[0]?.message?.content ?? '').replace(/<think>[\s\S]*?<\/think>/g, '').trim();
  if (!text) throw new Error('IA sem resposta');
  try {
    localStorage.setItem(cacheKey(r), text);
  } catch {
    // sem espaço
  }
  return text;
}
