// O que a app aprende por série (como as plataformas de streaming):
// onde está o genérico de abertura (aprende quando o utilizador salta para a
// frente no início de um episódio) e a língua do áudio e das legendas.
import { storeId } from './accountStore';
export interface SeriesMemory {
  /** Genérico em ms desde o início do episódio. */
  intro?: { from: number; to: number; n: number };
  audio?: string;
  /** Língua das legendas; 'off' = desligadas. */
  text?: string;
}

const INTRO_WINDOW = 6 * 60000;
const MIN_SKIP = 20000;
const MAX_SKIP = 180000;

/** Junta um salto do utilizador ao que já se sabia. null = não parece um genérico. */
export function learnIntro(prev: SeriesMemory['intro'], from: number, to: number): SeriesMemory['intro'] | null {
  const len = to - from;
  if (from < 0 || from > INTRO_WINDOW || len < MIN_SKIP || len > MAX_SKIP) return null;
  if (!prev) return { from, to, n: 1 };
  // Salto muito diferente do conhecido: recomeça (episódios com outra abertura).
  if (Math.abs(prev.to - to) > 45000) return { from, to, n: 1 };
  const n = Math.min(prev.n + 1, 5);
  const mix = (a: number, b: number) => Math.round((a * (n - 1) + b) / n);
  return { from: Math.min(prev.from, from), to: mix(prev.to, to), n };
}

/** Mostra "Saltar genérico" entre o início aprendido e 5 s antes do fim. */
export function offerSkip(intro: SeriesMemory['intro'], position: number): boolean {
  // Abertura no primeiro minuto: mostra logo desde o início (como as plataformas).
  if (!intro) return false;
  const start = intro.from <= 60000 ? 0 : intro.from - 3000;
  return position >= start && position < intro.to - 5000;
}

export class SeriesMemoryStore {
  constructor(private readonly scope: string, private readonly store: Pick<Storage, 'getItem' | 'setItem'> = localStorage) {}

  // O nome antigo levava a conta à vista (servidor, utilizador ou o endereço M3U).
  private oldKey(id: string) {
    return `giptv.series.${this.scope}.${id}`;
  }

  private key(id: string) {
    return `giptv.series.${storeId(this.scope)}.${id}`;
  }

  get(id: string): SeriesMemory {
    try {
      let raw = this.store.getItem(this.key(id));
      if (raw === null) {
        raw = this.store.getItem(this.oldKey(id));
        if (raw !== null) {
          this.store.setItem(this.key(id), raw);
          (this.store as Partial<Storage>).removeItem?.(this.oldKey(id));
        }
      }
      return JSON.parse(raw ?? '{}') as SeriesMemory;
    } catch {
      return {};
    }
  }

  update(id: string, change: Partial<SeriesMemory>): SeriesMemory {
    const next = { ...this.get(id), ...change };
    try {
      this.store.setItem(this.key(id), JSON.stringify(next));
    } catch {
      // sem espaço
    }
    return next;
  }
}

/** Faixa cuja língua corresponde a [lang] (pt = por = pt-BR). */
export function sameLang(a: string | undefined, b: string | undefined): boolean {
  if (!a || !b) return false;
  const n = (s: string) => {
    const l = s.toLowerCase().split(/[-_]/)[0];
    return ({ por: 'pt', eng: 'en', spa: 'es', fra: 'fr', fre: 'fr', ger: 'de', deu: 'de', ita: 'it' } as Record<string, string>)[l] ?? l;
  };
  return n(a) === n(b);
}
